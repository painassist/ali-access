package mobile

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"time"

	"github.com/armanlife/arman-vpn-client/core/internal/config"
	"github.com/armanlife/arman-vpn-client/core/internal/customproxy"
	"github.com/armanlife/arman-vpn-client/core/internal/logx"
	"github.com/armanlife/arman-vpn-client/core/internal/securefile"
)

// "My configs": the user's own share links and subscriptions, run by
// sing-box (internal/customproxy) instead of the Mozilla proxy. The VPN's
// tunnel (hev-socks5-tunnel) then reaches sing-box's SOCKS5 inbound, and the
// daemon keeps running with its proxy off, for the app's API.

var (
	customMu      sync.Mutex
	custom        *customproxy.Runner
	customLastErr string
)

// CustomParse reads pasted text or a subscription's body: share links one
// per line, or base64 of them. It returns JSON: {"profiles": [{"link",
// "name", "type", "server", "port"}...], "failed": n}.
func CustomParse(text string) string {
	profiles, failed := customproxy.ParseText(text)
	var ok []customproxy.Profile
	for _, p := range profiles {
		if err := customproxy.Validate(p.Link); err != nil {
			failed++
			continue
		}
		ok = append(ok, p)
	}
	if ok == nil {
		ok = []customproxy.Profile{}
	}
	b, _ := json.Marshal(map[string]any{"profiles": ok, "failed": failed})
	return string(b)
}

// CustomValidate is why sing-box would refuse the link, or "".
func CustomValidate(link string) string {
	if err := customproxy.Validate(link); err != nil {
		return err.Error()
	}
	return ""
}

// CustomTest measures the links of linksJSON (a JSON array of strings):
// mode "tcp" the time to connect to each server, otherwise the time to fetch
// a page through each one. It returns a JSON array of {"ms", "error"}, ms -1
// for a failure. It blocks until all are measured.
func CustomTest(linksJSON string, mode string, timeoutMs int32) string {
	var links []string
	if err := json.Unmarshal([]byte(linksJSON), &links); err != nil {
		return "[]"
	}
	if timeoutMs <= 0 {
		timeoutMs = 5000
	}
	results := customproxy.Test(links, mode, time.Duration(timeoutMs)*time.Millisecond)
	b, _ := json.Marshal(results)
	return string(b)
}

// customDir is where sing-box keeps its cache and the tunnel's config.
func customDir() string {
	mu.Lock()
	dir := runDir
	mu.Unlock()
	if dir == "" {
		dir = os.TempDir()
	}
	return dir
}

// customProxyListen is the local proxy's address of the core's settings,
// which the Mozilla proxy uses otherwise (it is off meanwhile).
func customProxyListen() string {
	dir := customDir()
	if cfg, _, err := config.Load(filepath.Join(dir, "config.json")); err == nil && cfg.Proxy.Listen != "" {
		return cfg.Proxy.Listen
	}
	return config.DefaultProxyListen
}

// CustomStart runs the share link [link] (stopping the one running). With
// [withProxy], apps may also use it as a SOCKS5 and HTTP proxy on the core's
// proxy address (proxy mode); the VPN reaches it through CustomTunConfig.
func CustomStart(link string, withProxy bool) error {
	CustomStop()
	customproxy.SetDataDir(customDir())
	listen := ""
	if withProxy {
		listen = customProxyListen()
	}
	r, err := customproxy.Start(link, listen, func(level, message string) {
		switch level {
		case "error", "fatal", "panic":
			logx.Error("sing-box: %s", message)
		default:
			logx.Warn("sing-box: %s", message)
		}
	})
	customMu.Lock()
	defer customMu.Unlock()
	if err != nil {
		customLastErr = err.Error()
		logx.Error("my configs: start failed err=%s", logx.Err(err))
		return err
	}
	custom, customLastErr = r, ""
	logx.Info("my configs: started %s", r.Describe())
	return nil
}

// CustomStop stops the running link, if any.
func CustomStop() {
	customMu.Lock()
	r := custom
	custom = nil
	customMu.Unlock()
	if r != nil {
		r.Close()
		logx.Info("my configs: stopped")
	}
	if file := customTunFile(); file != "" {
		_ = os.Remove(file)
	}
}

// CustomRunning reports whether a link runs.
func CustomRunning() bool {
	customMu.Lock()
	defer customMu.Unlock()
	return custom != nil
}

// CustomLastError is why the last start failed, or "".
func CustomLastError() string {
	customMu.Lock()
	defer customMu.Unlock()
	return customLastErr
}

// CustomName is the running profile's name, or "".
func CustomName() string {
	customMu.Lock()
	defer customMu.Unlock()
	if custom == nil {
		return ""
	}
	return custom.Profile.Name
}

// CustomProxyAddress is where apps reach the running link as a proxy, or "".
func CustomProxyAddress() string {
	customMu.Lock()
	defer customMu.Unlock()
	if custom == nil {
		return ""
	}
	return custom.ProxyAddress
}

// CustomCheck fetches a page through the running link: its delay in
// milliseconds, or -1 when it carries nothing.
func CustomCheck(timeoutMs int32) int32 {
	customMu.Lock()
	r := custom
	customMu.Unlock()
	if r == nil {
		return -1
	}
	if timeoutMs <= 0 {
		timeoutMs = 8000
	}
	ms, err := r.Check(time.Duration(timeoutMs) * time.Millisecond)
	if err != nil {
		return -1
	}
	return int32(ms)
}

// CustomSpeed is the running link's speed in bytes per second, "down,up".
func CustomSpeed() string {
	customMu.Lock()
	r := custom
	customMu.Unlock()
	if r == nil {
		return "0,0"
	}
	down, up := r.Speed()
	return strconv.FormatInt(down, 10) + "," + strconv.FormatInt(up, 10)
}

// CustomTotal is what the running link carried since it started, in bytes,
// "down,up".
func CustomTotal() string {
	customMu.Lock()
	r := custom
	customMu.Unlock()
	if r == nil {
		return "0,0"
	}
	up, down := r.Total()
	return strconv.FormatInt(down, 10) + "," + strconv.FormatInt(up, 10)
}

func customTunFile() string {
	return filepath.Join(customDir(), "tun2socks-custom.yml")
}

// CustomTunConfig writes hev-socks5-tunnel's configuration for the running
// link (as TunConfig does for the Mozilla proxy) and returns its path.
func CustomTunConfig(mtu int32) (string, error) {
	if m := TunMTU(); m > 0 {
		mtu = m
	}
	customMu.Lock()
	r := custom
	customMu.Unlock()
	if r == nil {
		return "", errors.New("no config runs")
	}
	text, err := tun2socksConfig(mtu, r.TunAddress, r.TunUser, r.TunPassword)
	if err != nil {
		return "", err
	}
	file := customTunFile()
	if err := securefile.WritePrivate(file, []byte(text)); err != nil {
		return "", err
	}
	return file, nil
}
