package customproxy

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	box "github.com/sagernet/sing-box"
	"github.com/sagernet/sing-box/common/trafficcontrol"
	"github.com/sagernet/sing-box/common/urltest"
	"github.com/sagernet/sing-box/include"
	"github.com/sagernet/sing-box/log"
	"github.com/sagernet/sing-box/option"
	sjson "github.com/sagernet/sing/common/json"
	M "github.com/sagernet/sing/common/metadata"
	N "github.com/sagernet/sing/common/network"
	"github.com/sagernet/sing/service"
)

// TestURL is what a real-delay test fetches through a profile.
const TestURL = "https://www.gstatic.com/generate_204"

// Logger receives sing-box's log lines.
type Logger func(level string, message string)

type logWriter struct{ log Logger }

var ansi = regexp.MustCompile(`\x1b\[[0-9;]*m`)

func (w logWriter) WriteMessage(level log.Level, message string) {
	// sing-box hands every line over, whatever the configured level.
	if w.log == nil || level > log.LevelWarn {
		return
	}
	w.log(log.FormatLevel(level), ansi.ReplaceAllString(message, ""))
}

// dataDir holds sing-box's cache file; empty for the working directory.
var dataDir string

// SetDataDir sets where sing-box keeps its cache file (the app's private
// folder on Android, where the working directory is not writable).
func SetDataDir(dir string) { dataDir = dir }

// resolveServer looks the server's name up with the system's resolver (on
// Android the phone's own DNS): sing-box's own resolver reads
// /etc/resolv.conf, which Android does not have.
func resolveServer(ctx context.Context, host string) []string {
	if host == "" {
		return nil
	}
	if _, err := netip.ParseAddr(strings.Trim(host, "[]")); err == nil {
		return nil
	}
	ctx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()
	addrs, err := net.DefaultResolver.LookupHost(ctx, host)
	if err != nil {
		return nil
	}
	return addrs
}

// dnsOptions answers the servers' names from what the system resolved
// (hosts), and anything else through Cloudflare's DNS over HTTPS, reached
// directly.
func dnsOptions(hosts map[string][]string) map[string]any {
	servers := []any{
		map[string]any{"type": "https", "tag": "remote", "server": "1.1.1.1"},
	}
	final := "remote"
	if len(hosts) > 0 {
		predefined := map[string]any{}
		var names []string
		for name, addrs := range hosts {
			predefined[name] = addrs
			names = append(names, name)
		}
		servers = append(servers, map[string]any{"type": "hosts", "tag": "system", "predefined": predefined})
		return map[string]any{
			"servers":  servers,
			"rules":    []any{map[string]any{"domain": names, "action": "route", "server": "system"}},
			"final":    final,
			"strategy": "prefer_ipv4",
		}
	}
	return map[string]any{"servers": servers, "final": final, "strategy": "prefer_ipv4"}
}

// buildOptions is a whole sing-box configuration: the outbounds of
// [outs] tagged out0, out1…, the inbounds, and the route to out0.
func buildOptions(ctx context.Context, outs []*Outbound, inbounds []any, cacheFile string) (option.Options, error) {
	var outbounds, endpoints []any
	hosts := map[string][]string{}
	for i, o := range outs {
		opts := map[string]any{}
		for k, v := range o.Options {
			opts[k] = v
		}
		opts["tag"] = "out" + strconv.Itoa(i)
		if o.Endpoint {
			endpoints = append(endpoints, opts)
		} else {
			outbounds = append(outbounds, opts)
		}
		if _, seen := hosts[o.Server]; !seen {
			if addrs := resolveServer(ctx, o.Server); len(addrs) > 0 {
				hosts[o.Server] = addrs
			}
		}
	}
	outbounds = append(outbounds, map[string]any{"type": "direct", "tag": "direct"})
	config := map[string]any{
		"log":       map[string]any{"level": "warn"},
		"dns":       dnsOptions(hosts),
		"inbounds":  inbounds,
		"outbounds": outbounds,
		"route": map[string]any{
			"final":                   "out0",
			"default_domain_resolver": map[string]any{"server": "remote"},
			"rules": []any{
				map[string]any{"action": "sniff"},
				map[string]any{"protocol": "dns", "action": "hijack-dns"},
			},
		},
	}
	if len(hosts) > 0 {
		config["route"].(map[string]any)["default_domain_resolver"] = map[string]any{"server": "system"}
	}
	if len(endpoints) > 0 {
		config["endpoints"] = endpoints
	}
	if cacheFile != "" {
		config["experimental"] = map[string]any{"cache_file": map[string]any{"enabled": true, "path": cacheFile}}
	}
	content, err := json.Marshal(config)
	if err != nil {
		return option.Options{}, err
	}
	return sjson.UnmarshalExtendedContext[option.Options](ctx, content)
}

func newContext() (context.Context, context.CancelFunc) {
	ctx, cancel := context.WithCancel(context.Background())
	return include.Context(ctx), cancel
}

// Validate reports whether sing-box takes the link's configuration.
func Validate(link string) error {
	out, err := ParseLink(link)
	if err != nil {
		return err
	}
	ctx, cancel := newContext()
	defer cancel()
	opts := map[string]any{}
	for k, v := range out.Options {
		opts[k] = v
	}
	opts["tag"] = "out0"
	key := "outbounds"
	if out.Endpoint {
		key = "endpoints"
	}
	content, _ := json.Marshal(map[string]any{key: []any{opts}})
	_, err = sjson.UnmarshalExtendedContext[option.Options](ctx, content)
	return err
}

// randomHex is n random bytes in hex.
func randomHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

// freePort is a loopback TCP port nothing listens on now.
func freePort() (int, error) {
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	defer l.Close()
	return l.Addr().(*net.TCPAddr).Port, nil
}

// Runner is a running profile: sing-box with a SOCKS5 inbound for the VPN
// (with a random user and password) and a mixed (SOCKS5 and HTTP) inbound for
// apps set up to use a proxy.
type Runner struct {
	mu       sync.Mutex
	instance *box.Box
	cancel   context.CancelFunc
	traffic  *trafficcontrol.Manager

	// TunAddress, TunUser and TunPassword are the VPN's inbound.
	TunAddress, TunUser, TunPassword string
	// ProxyAddress is the inbound apps may use; "" for none.
	ProxyAddress string
	Profile      Profile

	lastUp, lastDown int64
	lastAt           time.Time
	speedUp          int64
	speedDown        int64
}

// Start runs [link], with the apps' inbound at [listen] (host:port, empty
// for none).
func Start(link, listen string, logger Logger) (*Runner, error) {
	out, err := ParseLink(link)
	if err != nil {
		return nil, err
	}
	port, err := freePort()
	if err != nil {
		return nil, err
	}
	r := &Runner{
		TunAddress:  net.JoinHostPort("127.0.0.1", strconv.Itoa(port)),
		TunUser:     "tun-" + randomHex(4),
		TunPassword: randomHex(16),
		Profile:     out.Profile,
	}
	inbounds := []any{map[string]any{
		"type": "socks", "tag": "tun-in", "listen": "127.0.0.1", "listen_port": port,
		"users": []any{map[string]any{"username": r.TunUser, "password": r.TunPassword}},
	}}
	if listen != "" {
		host, portText, err := net.SplitHostPort(listen)
		if err == nil {
			if p, err := strconv.Atoi(portText); err == nil && p > 0 {
				if host == "" {
					host = "127.0.0.1"
				}
				inbounds = append(inbounds, map[string]any{
					"type": "mixed", "tag": "proxy-in", "listen": host, "listen_port": p,
				})
				r.ProxyAddress = net.JoinHostPort(host, portText)
			}
		}
	}
	ctx, cancel := newContext()
	options, err := buildOptions(ctx, []*Outbound{out}, inbounds, filepath.Join(dataDir, "sing-box-cache.db"))
	if err != nil {
		cancel()
		return nil, err
	}
	instance, err := box.New(box.Options{Options: options, Context: ctx, PlatformLogWriter: logWriter{logger}})
	if err != nil {
		cancel()
		return nil, err
	}
	if err := instance.Start(); err != nil {
		_ = instance.Close()
		cancel()
		return nil, err
	}
	r.instance, r.cancel = instance, cancel
	r.traffic = service.PtrFromContext[trafficcontrol.Manager](ctx)
	r.lastAt = time.Now()
	return r, nil
}

// Close stops sing-box.
func (r *Runner) Close() {
	r.mu.Lock()
	instance, cancel := r.instance, r.cancel
	r.instance, r.cancel = nil, nil
	r.mu.Unlock()
	if instance != nil {
		done := make(chan struct{})
		go func() {
			_ = instance.Close()
			close(done)
		}()
		select {
		case <-done:
		case <-time.After(5 * time.Second):
		}
	}
	if cancel != nil {
		cancel()
	}
}

// Total is the bytes sent and received so far.
func (r *Runner) Total() (up, down int64) {
	if r.traffic == nil {
		return 0, 0
	}
	return r.traffic.Total()
}

// Speed is the current speed in bytes per second, measured between calls
// at least a second apart.
func (r *Runner) Speed() (down, up int64) {
	r.mu.Lock()
	defer r.mu.Unlock()
	totalUp, totalDown := r.Total()
	now := time.Now()
	elapsed := now.Sub(r.lastAt)
	if elapsed >= time.Second {
		secs := elapsed.Seconds()
		r.speedUp = int64(float64(totalUp-r.lastUp) / secs)
		r.speedDown = int64(float64(totalDown-r.lastDown) / secs)
		if r.speedUp < 0 {
			r.speedUp = 0
		}
		if r.speedDown < 0 {
			r.speedDown = 0
		}
		r.lastUp, r.lastDown, r.lastAt = totalUp, totalDown, now
	}
	return r.speedDown, r.speedUp
}

// Check fetches the test URL through the running profile: the real delay
// in milliseconds, or an error when the server does not carry traffic.
func (r *Runner) Check(timeout time.Duration) (int, error) {
	r.mu.Lock()
	instance := r.instance
	r.mu.Unlock()
	if instance == nil {
		return 0, errors.New("not running")
	}
	dialer, ok := lookupDialer(instance, "out0")
	if !ok {
		return 0, errors.New("no outbound")
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	ms, err := urltest.URLTest(ctx, TestURL, dialer)
	return int(ms), err
}

func lookupDialer(instance *box.Box, tag string) (N.Dialer, bool) {
	if out, ok := instance.Outbound().Outbound(tag); ok {
		return out, true
	}
	if ep, ok := instance.Endpoint().Get(tag); ok {
		return ep, true
	}
	return nil, false
}

// TestResult is one profile's test: its delay in milliseconds, or -1 and
// why.
type TestResult struct {
	Ms    int    `json:"ms"`
	Error string `json:"error,omitempty"`
}

// Test measures each link: "tcp" the time to open a TCP connection to its
// server, otherwise ("url") the time to fetch the test URL through it.
func Test(links []string, mode string, timeout time.Duration) []TestResult {
	results := make([]TestResult, len(links))
	if mode == "tcp" {
		var wg sync.WaitGroup
		sem := make(chan struct{}, 16)
		for i, link := range links {
			wg.Add(1)
			go func(i int, link string) {
				defer wg.Done()
				sem <- struct{}{}
				defer func() { <-sem }()
				results[i] = tcpPing(link, timeout)
			}(i, link)
		}
		wg.Wait()
		return results
	}
	// One sing-box with every valid link as its own outbound.
	var outs []*Outbound
	index := make([]int, len(links))
	for i, link := range links {
		out, err := ParseLink(link)
		if err != nil {
			results[i] = TestResult{Ms: -1, Error: err.Error()}
			index[i] = -1
			continue
		}
		if err := Validate(link); err != nil {
			results[i] = TestResult{Ms: -1, Error: err.Error()}
			index[i] = -1
			continue
		}
		index[i] = len(outs)
		outs = append(outs, out)
	}
	if len(outs) == 0 {
		return results
	}
	ctx, cancel := newContext()
	defer cancel()
	options, err := buildOptions(ctx, outs, nil, "")
	if err == nil {
		var instance *box.Box
		instance, err = box.New(box.Options{Options: options, Context: ctx})
		if err == nil {
			if err = instance.Start(); err == nil {
				defer func() {
					go instance.Close()
				}()
				var wg sync.WaitGroup
				sem := make(chan struct{}, 10)
				for i := range links {
					if index[i] < 0 {
						continue
					}
					wg.Add(1)
					go func(i int) {
						defer wg.Done()
						sem <- struct{}{}
						defer func() { <-sem }()
						dialer, ok := lookupDialer(instance, "out"+strconv.Itoa(index[i]))
						if !ok {
							results[i] = TestResult{Ms: -1, Error: "no outbound"}
							return
						}
						tctx, tcancel := context.WithTimeout(ctx, timeout)
						defer tcancel()
						ms, err := urltest.URLTest(tctx, TestURL, dialer)
						if err != nil {
							results[i] = TestResult{Ms: -1, Error: shortError(err)}
							return
						}
						results[i] = TestResult{Ms: int(ms)}
					}(i)
				}
				wg.Wait()
				return results
			}
			_ = instance.Close()
		}
	}
	for i := range links {
		if index[i] >= 0 {
			results[i] = TestResult{Ms: -1, Error: shortError(err)}
		}
	}
	return results
}

func tcpPing(link string, timeout time.Duration) TestResult {
	out, err := ParseLink(link)
	if err != nil {
		return TestResult{Ms: -1, Error: err.Error()}
	}
	start := time.Now()
	conn, err := net.DialTimeout("tcp", net.JoinHostPort(out.Server, strconv.Itoa(out.Port)), timeout)
	if err != nil {
		return TestResult{Ms: -1, Error: shortError(err)}
	}
	ms := int(time.Since(start).Milliseconds())
	_ = conn.Close()
	if ms < 1 {
		ms = 1
	}
	return TestResult{Ms: ms}
}

func shortError(err error) string {
	if err == nil {
		return ""
	}
	s := err.Error()
	if errors.Is(err, context.DeadlineExceeded) || strings.Contains(s, "deadline exceeded") || strings.Contains(s, "timeout") {
		return "timeout"
	}
	if len(s) > 120 {
		s = s[:120]
	}
	return s
}

// Describe is a one-line summary of a runner, for the log.
func (r *Runner) Describe() string {
	return fmt.Sprintf("%s %s:%d", r.Profile.Type, r.Profile.Server, r.Profile.Port)
}

// Dial opens a TCP connection to authority (host:port) through the running
// profile's outbound: the desktop core's proxy uses it as its upstream when
// My configs carry the traffic.
func (r *Runner) Dial(ctx context.Context, authority string) (net.Conn, error) {
	r.mu.Lock()
	instance := r.instance
	r.mu.Unlock()
	if instance == nil {
		return nil, errors.New("my config is not running")
	}
	dialer, ok := lookupDialer(instance, "out0")
	if !ok {
		return nil, errors.New("no outbound")
	}
	return dialer.DialContext(ctx, N.NetworkTCP, M.ParseSocksaddr(authority))
}
