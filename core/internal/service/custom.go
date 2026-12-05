package service

// "My configs" on the desktop: the user's own share links and
// subscriptions, run by sing-box (internal/customproxy) in place of the
// Mozilla upstream. The core's proxy engine stays what clients use (the
// SOCKS5/HTTP listener, which the system proxy points at, and the TUN
// listener), and its routed opener dials through sing-box's outbound
// instead of Mozilla's proxy. On Android the VPN service runs sing-box
// itself (core/mobile/custom.go); its daemon never has a selection here.

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/armanlife/arman-vpn-client/core/internal/config"
	"github.com/armanlife/arman-vpn-client/core/internal/customproxy"
	"github.com/armanlife/arman-vpn-client/core/internal/logx"
	"github.com/armanlife/arman-vpn-client/core/internal/proxy"
	"github.com/armanlife/arman-vpn-client/core/internal/securefile"
)

// Engines: Mozilla's servers, or the user's own config.
const (
	EngineMozilla = "mozilla"
	EngineCustom  = "custom"
)

// customFile keeps the desktop's choice in the data folder.
const customFile = "custom-engine.json"

// customSelection is what carries the traffic on the desktop.
type customSelection struct {
	Engine string `json:"engine"`
	Link   string `json:"link"`
	Name   string `json:"name"`
}

func (s customSelection) active() bool {
	return s.Engine == EngineCustom && strings.TrimSpace(s.Link) != ""
}

// customState is the daemon's My configs state.
type customState struct {
	mu      sync.Mutex
	loaded  bool
	sel     customSelection
	lastErr string
	onSince time.Time
}

var customStates sync.Map // *Daemon -> *customState

func (d *Daemon) customState() *customState {
	v, _ := customStates.LoadOrStore(d, &customState{})
	return v.(*customState)
}

func (d *Daemon) customPath() string { return filepath.Join(d.paths.Dir, customFile) }

// customSelection reads the choice (once from the data folder).
func (d *Daemon) customSelection() customSelection {
	st := d.customState()
	st.mu.Lock()
	defer st.mu.Unlock()
	if !st.loaded {
		st.loaded = true
		st.sel = customSelection{Engine: EngineMozilla}
		if d.paths.Dir != "" {
			if data, err := os.ReadFile(d.customPath()); err == nil {
				var sel customSelection
				if json.Unmarshal(data, &sel) == nil {
					if sel.Engine != EngineCustom {
						sel.Engine = EngineMozilla
					}
					st.sel = sel
				}
			}
		}
	}
	return st.sel
}

func (d *Daemon) saveCustomSelection(sel customSelection) error {
	st := d.customState()
	st.mu.Lock()
	st.loaded, st.sel = true, sel
	st.mu.Unlock()
	data, err := json.MarshalIndent(sel, "", "  ")
	if err != nil {
		return err
	}
	return securefile.WritePrivate(d.customPath(), data)
}

func (d *Daemon) setCustomError(err error) {
	st := d.customState()
	st.mu.Lock()
	defer st.mu.Unlock()
	if err == nil {
		st.lastErr = ""
		st.onSince = time.Now()
		return
	}
	st.lastErr = err.Error()
	st.onSince = time.Time{}
}

// customUpstream opens the engine's tunnels through sing-box.
type customUpstream struct{ r *customproxy.Runner }

func (u *customUpstream) OpenTunnel(authority string) (net.Conn, error) {
	ctx, cancel := context.WithTimeout(context.Background(), connectTimeout)
	defer cancel()
	conn, err := u.r.Dial(ctx, authority)
	if err != nil {
		return nil, proxy.NotConnected(fmt.Errorf("my config: %w", err))
	}
	return conn, nil
}

// errCustomEngine: what needs Mozilla's upstream (its connection test, a
// location's ping) has none while My configs carry the traffic.
var errCustomEngine = errors.New("not available while My configs carry the traffic")

// startCustomEngine is startEngine for My configs: the same listeners, with
// sing-box as the upstream. No Mozilla account is needed.
func (d *Daemon) startCustomEngine(cfg config.Config, ln net.Listener, sel customSelection) (*proxyEngine, error) {
	customproxy.SetDataDir(d.paths.Dir)
	r, err := customproxy.Start(sel.Link, "", func(level, message string) {
		switch level {
		case "error", "fatal", "panic":
			logx.Error("sing-box: %s", message)
		default:
			logx.Warn("sing-box: %s", message)
		}
	})
	if err != nil {
		_ = ln.Close()
		d.setCustomError(err)
		return nil, fmt.Errorf("my config %q did not start: %w", sel.Name, err)
	}
	d.setCustomError(nil)
	now := time.Now()
	engine := &proxyEngine{
		cfg:        cfg,
		statusFile: d.paths.Status,
		listener:   ln,
		transport:  "sing-box",
		startedAt:  now,
		connected:  true,
		custom:     r,
	}
	engine.selectionSource = "my_config"
	engine.idle.lastUsed = now
	routed := proxy.NewRoutedOpener(&customUpstream{r: r})
	routed.SetRouter(d.currentRouter())
	engine.routed = routed
	socks := proxy.NewSOCKSServer(routed, config.HandshakeTimeout, config.IdleTimeout, cfg.Proxy.MaxConnections)
	socks.Auth = proxy.SOCKSCredentials(cfg.Proxy.Username, cfg.Proxy.Password)
	socks.Notices = d.notices
	socks.Conns, socks.Transport = d.conns, engine.currentTransport
	go proxy.ServeSOCKS(ln, socks)
	tunUser, tunPassword := d.tunCredentials()
	tunSOCKS := proxy.NewSOCKSServer(routed, config.HandshakeTimeout, config.IdleTimeout, tunMaxConnections)
	tunSOCKS.Auth = proxy.SOCKSCredentials(tunUser, tunPassword)
	tunSOCKS.Notices = d.notices
	tunSOCKS.Conns, tunSOCKS.Inbound, tunSOCKS.Transport = d.conns, "tun", engine.currentTransport
	tunSOCKS.Allow, tunSOCKS.AllowUDP = d.TunnelAllows, d.TunnelAllowsUDP
	engine.tunSOCKS = tunSOCKS
	logx.Info("My configs: SOCKS5 proxy started listen=%s through %s", ln.Addr().String(), r.Describe())
	return engine, nil
}

// customEngineRunning reports whether the current engine runs My configs.
func (d *Daemon) customEngineRunning() bool {
	e := d.currentEngine()
	return e != nil && e.custom != nil
}

// customView is GET /api/custom: the desktop app's VpnStatus
// (app/lib/core/android_core.dart) and the choice.
type customView struct {
	On             bool   `json:"on"`
	Connected      bool   `json:"connected"`
	OnSince        int64  `json:"onSince,omitempty"`
	ConnectedSince int64  `json:"connectedSince,omitempty"`
	Engine         string `json:"engine"`
	Link           string `json:"link"`
	Name           string `json:"name"`
	CustomRunning  bool   `json:"customRunning"`
	CustomName     string `json:"customName"`
	CustomError    string `json:"customError"`
	CustomProxy    string `json:"customProxy"`
	Speed          string `json:"speed"`
	Total          string `json:"total"`
}

func (d *Daemon) customView() customView {
	sel := d.customSelection()
	st := d.customState()
	st.mu.Lock()
	lastErr, onSince := st.lastErr, st.onSince
	st.mu.Unlock()
	d.mu.Lock()
	on := !d.off
	d.mu.Unlock()
	v := customView{On: on, Engine: sel.Engine, Link: sel.Link, Name: sel.Name, Speed: "0,0", Total: "0,0"}
	e := d.currentEngine()
	if e != nil && e.routed != nil && on {
		// What the clients sent and got through the upstream: the home
		// page's speed, in either engine.
		t := e.routed.Traffic()
		v.Speed = fmt.Sprintf("%d,%d", t.DownRate, t.UpRate)
		v.Total = fmt.Sprintf("%d,%d", t.Down, t.Up)
	}
	if e != nil && e.custom != nil {
		v.Connected, v.CustomRunning, v.CustomName = true, true, sel.Name
		v.CustomProxy = localAddress(e.listener.Addr().String())
		if !onSince.IsZero() {
			v.OnSince, v.ConnectedSince = onSince.UnixMilli(), onSince.UnixMilli()
		}
	} else if on && sel.active() {
		v.CustomError = lastErr
	}
	return v
}

// localAddress is listen as clients on this computer reach it.
func localAddress(listen string) string {
	host, port, err := net.SplitHostPort(listen)
	if err != nil {
		return listen
	}
	if host == "" || host == "0.0.0.0" || host == "::" {
		host = "127.0.0.1"
	}
	return net.JoinHostPort(host, port)
}

func (s *dashboardServer) handleCustomGet(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, s.d.customView())
}

// handleCustomPut changes the engine and the chosen config; fields left
// out stay. A running proxy restarts with the change.
func (s *dashboardServer) handleCustomPut(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Engine *string `json:"engine"`
		Link   *string `json:"link"`
		Name   *string `json:"name"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	prev := s.d.customSelection()
	next := prev
	if in.Engine != nil {
		switch *in.Engine {
		case EngineCustom, EngineMozilla:
			next.Engine = *in.Engine
		default:
			writeError(w, http.StatusBadRequest, "engine must be mozilla or custom")
			return
		}
	}
	if in.Link != nil {
		link := strings.TrimSpace(*in.Link)
		if link != "" {
			if err := customproxy.Validate(link); err != nil {
				writeError(w, http.StatusBadRequest, err.Error())
				return
			}
		}
		next.Link = link
	}
	if in.Name != nil {
		next.Name = *in.Name
	}
	if err := s.d.saveCustomSelection(next); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if next != prev && (prev.active() || next.active()) {
		logx.Info("My configs: engine=%s name=%q; restarting the proxy", next.Engine, next.Name)
		s.d.RequestRestart()
	}
	writeJSON(w, http.StatusOK, s.d.customView())
}

func (s *dashboardServer) handleCustomParse(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Text string `json:"text"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	profiles, failed := customproxy.ParseText(in.Text)
	ok := []customproxy.Profile{}
	for _, p := range profiles {
		if err := customproxy.Validate(p.Link); err != nil {
			failed++
			continue
		}
		ok = append(ok, p)
	}
	writeJSON(w, http.StatusOK, map[string]any{"profiles": ok, "failed": failed})
}

func (s *dashboardServer) handleCustomTest(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Links     []string `json:"links"`
		Mode      string   `json:"mode"`
		TimeoutMs int      `json:"timeout_ms"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	if in.TimeoutMs <= 0 || in.TimeoutMs > 30000 {
		in.TimeoutMs = 6000
	}
	results := customproxy.Test(in.Links, in.Mode, time.Duration(in.TimeoutMs)*time.Millisecond)
	if results == nil {
		results = []customproxy.TestResult{}
	}
	writeJSON(w, http.StatusOK, map[string]any{"results": results})
}

func (s *dashboardServer) handleCustomCheck(w http.ResponseWriter, _ *http.Request) {
	ms := -1
	if e := s.d.currentEngine(); e != nil && e.custom != nil {
		if got, err := e.custom.Check(8 * time.Second); err == nil {
			ms = got
		}
	}
	writeJSON(w, http.StatusOK, map[string]int{"ms": ms})
}
