// Package customproxy runs the user's own proxy configurations ("My
// configs"): share links such as vless://, vmess://, trojan://, ss://,
// hysteria2://, tuic:// and wireguard://, alone or from a subscription,
// through sing-box. The Android VPN reaches it through a local SOCKS5
// inbound, as it reaches the Mozilla proxy otherwise.
package customproxy

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/url"
	"strconv"
	"strings"
)

// Profile is one share link, as the app lists it.
type Profile struct {
	Link   string `json:"link"`
	Name   string `json:"name"`
	Type   string `json:"type"`
	Server string `json:"server"`
	Port   int    `json:"port"`
}

// Outbound is a link's sing-box configuration: an outbound, or for
// WireGuard an endpoint.
type Outbound struct {
	Profile
	// Endpoint is set for WireGuard, which sing-box runs as an endpoint.
	Endpoint bool
	Options  map[string]any
}

var errUnsupported = errors.New("unsupported link")

// ParseText takes what the user pasted or a subscription returned: share
// links one per line, or all of them base64-encoded. It returns the links it
// understood and how many lines it could not use.
func ParseText(text string) (profiles []Profile, failed int) {
	text = strings.TrimSpace(strings.TrimPrefix(text, "\ufeff"))
	if !strings.Contains(text, "://") {
		if decoded, ok := decodeBase64(text); ok {
			text = decoded
		}
	}
	for _, line := range strings.FieldsFunc(text, func(r rune) bool {
		return r == '\n' || r == '\r' || r == ' ' || r == '\t'
	}) {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, "//") {
			continue
		}
		if !strings.Contains(line, "://") {
			// A base64 block inside the text (a subscription inside a paste).
			if decoded, ok := decodeBase64(line); ok && strings.Contains(decoded, "://") {
				more, bad := ParseText(decoded)
				profiles = append(profiles, more...)
				failed += bad
				continue
			}
			failed++
			continue
		}
		out, err := ParseLink(line)
		if err != nil {
			failed++
			continue
		}
		profiles = append(profiles, out.Profile)
	}
	return profiles, failed
}

// decodeBase64 decodes standard or URL-safe base64, padded or not.
func decodeBase64(s string) (string, bool) {
	s = strings.Map(func(r rune) rune {
		if r == '\n' || r == '\r' || r == ' ' || r == '\t' {
			return -1
		}
		return r
	}, s)
	if s == "" {
		return "", false
	}
	for _, enc := range []*base64.Encoding{base64.StdEncoding, base64.RawStdEncoding, base64.URLEncoding, base64.RawURLEncoding} {
		if b, err := enc.DecodeString(s); err == nil {
			return string(b), true
		}
	}
	trimmed := strings.TrimRight(s, "=")
	for _, enc := range []*base64.Encoding{base64.RawStdEncoding, base64.RawURLEncoding} {
		if b, err := enc.DecodeString(trimmed); err == nil {
			return string(b), true
		}
	}
	return "", false
}

// ParseLink turns one share link into its sing-box configuration.
func ParseLink(link string) (*Outbound, error) {
	link = strings.TrimSpace(link)
	scheme, _, ok := strings.Cut(link, "://")
	if !ok {
		return nil, errUnsupported
	}
	var (
		out *Outbound
		err error
	)
	switch strings.ToLower(scheme) {
	case "vless":
		out, err = parseVless(link)
	case "vmess":
		out, err = parseVmess(link)
	case "trojan":
		out, err = parseTrojan(link)
	case "ss":
		out, err = parseShadowsocks(link)
	case "hysteria2", "hy2":
		out, err = parseHysteria2(link)
	case "hysteria":
		out, err = parseHysteria(link)
	case "tuic":
		out, err = parseTUIC(link)
	case "wireguard", "wg":
		out, err = parseWireGuard(link)
	case "socks", "socks5":
		out, err = parseSocks(link)
	default:
		return nil, fmt.Errorf("%w: %s", errUnsupported, scheme)
	}
	if err != nil {
		return nil, err
	}
	out.Link = link
	if out.Name == "" {
		out.Name = net.JoinHostPort(out.Server, strconv.Itoa(out.Port))
	}
	if out.Server == "" || out.Port <= 0 || out.Port > 65535 {
		return nil, errors.New("the link has no server or port")
	}
	return out, nil
}

// parsed is a URL-style link: scheme://user@host:port?query#name.
type parsed struct {
	user, password string
	host           string
	port           int
	query          url.Values
	name           string
}

func parseURL(link string) (*parsed, error) {
	u, err := url.Parse(link)
	if err != nil {
		// Some links carry characters url.Parse refuses in the name.
		if i := strings.IndexByte(link, '#'); i >= 0 {
			u, err = url.Parse(link[:i])
			if err == nil {
				u.Fragment, _ = url.PathUnescape(link[i+1:])
			}
		}
		if err != nil {
			return nil, err
		}
	}
	p := &parsed{query: u.Query(), name: strings.TrimSpace(u.Fragment), host: u.Hostname()}
	if u.User != nil {
		p.user = u.User.Username()
		p.password, _ = u.User.Password()
	}
	if port := u.Port(); port != "" {
		// A port range (hysteria2's port hopping) keeps its first port here.
		first, _, _ := strings.Cut(port, "-")
		first, _, _ = strings.Cut(first, ",")
		p.port, _ = strconv.Atoi(first)
	}
	return p, nil
}

func (p *parsed) get(keys ...string) string {
	for _, k := range keys {
		if v := strings.TrimSpace(p.query.Get(k)); v != "" {
			return v
		}
	}
	return ""
}

func truthy(s string) bool {
	switch strings.ToLower(s) {
	case "1", "true", "yes", "on":
		return true
	}
	return false
}

func splitList(s string) []string {
	var out []string
	for _, v := range strings.Split(s, ",") {
		if v = strings.TrimSpace(v); v != "" {
			out = append(out, v)
		}
	}
	return out
}

// tlsOptions is sing-box's outbound TLS for a v2ray-style link.
func tlsOptions(security, sni, host, alpn, fp, insecure, pbk, sid string) map[string]any {
	switch strings.ToLower(security) {
	case "tls", "xtls":
		t := map[string]any{"enabled": true}
		if sni == "" {
			sni = host
		}
		if sni != "" {
			t["server_name"] = sni
		}
		if truthy(insecure) {
			t["insecure"] = true
		}
		if a := splitList(alpn); len(a) > 0 {
			t["alpn"] = a
		}
		if fp != "" && !strings.EqualFold(fp, "none") {
			t["utls"] = map[string]any{"enabled": true, "fingerprint": utlsFingerprint(fp)}
		}
		return t
	case "reality":
		if fp == "" || strings.EqualFold(fp, "none") {
			fp = "chrome"
		}
		t := map[string]any{
			"enabled": true,
			"utls":    map[string]any{"enabled": true, "fingerprint": utlsFingerprint(fp)},
			"reality": map[string]any{"enabled": true, "public_key": pbk, "short_id": sid},
		}
		if sni == "" {
			sni = host
		}
		if sni != "" {
			t["server_name"] = sni
		}
		if a := splitList(alpn); len(a) > 0 {
			t["alpn"] = a
		}
		return t
	}
	return nil
}

func utlsFingerprint(fp string) string {
	switch fp = strings.ToLower(fp); fp {
	case "chrome", "firefox", "edge", "safari", "360", "qq", "ios", "android", "random", "randomized":
		return fp
	}
	return "chrome"
}

// transportOptions is sing-box's V2Ray transport for a network type; nil
// for plain TCP.
func transportOptions(network, host, path, serviceName, headerType string) (map[string]any, error) {
	switch strings.ToLower(network) {
	case "", "tcp", "raw":
		if strings.EqualFold(headerType, "http") {
			t := map[string]any{"type": "http", "method": "GET"}
			if host != "" {
				t["host"] = splitList(host)
			}
			if path != "" {
				t["path"] = path
			}
			return t, nil
		}
		return nil, nil
	case "ws", "websocket":
		t := map[string]any{"type": "ws"}
		if path != "" {
			// ?ed=2048 in the path: early data in Sec-WebSocket-Protocol.
			if p, q, ok := strings.Cut(path, "?"); ok {
				values, _ := url.ParseQuery(q)
				if ed, err := strconv.Atoi(values.Get("ed")); err == nil && ed > 0 {
					t["max_early_data"] = ed
					t["early_data_header_name"] = "Sec-WebSocket-Protocol"
					values.Del("ed")
					path = p
					if rest := values.Encode(); rest != "" {
						path += "?" + rest
					}
				}
			}
			t["path"] = path
		}
		if host != "" {
			t["headers"] = map[string]any{"Host": host}
		}
		return t, nil
	case "grpc", "gun":
		t := map[string]any{"type": "grpc"}
		if serviceName == "" {
			serviceName = strings.TrimPrefix(path, "/")
		}
		if serviceName != "" {
			t["service_name"] = serviceName
		}
		return t, nil
	case "h2", "http":
		t := map[string]any{"type": "http"}
		if host != "" {
			t["host"] = splitList(host)
		}
		if path != "" {
			t["path"] = path
		}
		return t, nil
	case "httpupgrade":
		t := map[string]any{"type": "httpupgrade"}
		if host != "" {
			t["host"] = host
		}
		if path != "" {
			t["path"] = path
		}
		return t, nil
	case "quic":
		return map[string]any{"type": "quic"}, nil
	}
	return nil, fmt.Errorf("the %s transport is not supported", network)
}

func base(typ string, p *parsed) map[string]any {
	return map[string]any{"type": typ, "server": p.host, "server_port": p.port}
}

func parseVless(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("vless", p)
	o["uuid"] = p.user
	if flow := p.get("flow"); flow != "" {
		o["flow"] = flow
	}
	o["packet_encoding"] = "xudp"
	host := p.get("host")
	if t := tlsOptions(p.get("security"), p.get("sni", "peer"), p.host, p.get("alpn"), p.get("fp"), p.get("allowInsecure", "insecure"), p.get("pbk"), p.get("sid")); t != nil {
		if t["server_name"] == p.host && host != "" && p.get("sni", "peer") == "" {
			t["server_name"] = host
		}
		o["tls"] = t
	}
	tr, err := transportOptions(p.get("type"), host, p.get("path"), p.get("serviceName"), p.get("headerType"))
	if err != nil {
		return nil, err
	}
	if tr != nil {
		o["transport"] = tr
	}
	return &Outbound{Profile: Profile{Name: p.name, Type: "vless", Server: p.host, Port: p.port}, Options: o}, nil
}

func parseTrojan(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("trojan", p)
	o["password"] = p.user
	security := p.get("security")
	if security == "" {
		security = "tls"
	}
	host := p.get("host")
	if t := tlsOptions(security, p.get("sni", "peer"), p.host, p.get("alpn"), p.get("fp"), p.get("allowInsecure", "insecure"), p.get("pbk"), p.get("sid")); t != nil {
		if t["server_name"] == p.host && host != "" && p.get("sni", "peer") == "" {
			t["server_name"] = host
		}
		o["tls"] = t
	}
	tr, err := transportOptions(p.get("type"), host, p.get("path"), p.get("serviceName"), p.get("headerType"))
	if err != nil {
		return nil, err
	}
	if tr != nil {
		o["transport"] = tr
	}
	return &Outbound{Profile: Profile{Name: p.name, Type: "trojan", Server: p.host, Port: p.port}, Options: o}, nil
}

// vmessJSON is the base64 JSON of a vmess:// link (v2rayN's format). Numbers
// come as strings or numbers.
type vmessJSON struct {
	PS   string          `json:"ps"`
	Add  string          `json:"add"`
	Port json.RawMessage `json:"port"`
	ID   string          `json:"id"`
	Aid  json.RawMessage `json:"aid"`
	Scy  string          `json:"scy"`
	Net  string          `json:"net"`
	Type string          `json:"type"`
	Host string          `json:"host"`
	Path string          `json:"path"`
	TLS  string          `json:"tls"`
	SNI  string          `json:"sni"`
	ALPN string          `json:"alpn"`
	FP   string          `json:"fp"`
	Insecure json.RawMessage `json:"allowInsecure"`
}

func rawInt(r json.RawMessage) int {
	s := strings.Trim(strings.TrimSpace(string(r)), `"`)
	n, _ := strconv.Atoi(s)
	return n
}

func parseVmess(link string) (*Outbound, error) {
	body := strings.TrimPrefix(link[strings.Index(link, "://")+3:], "//")
	if i := strings.IndexByte(body, '#'); i >= 0 {
		body = body[:i]
	}
	decoded, ok := decodeBase64(body)
	if !ok {
		// The URL form: vmess://uuid@host:port?...
		p, err := parseURL(link)
		if err != nil || p.user == "" {
			return nil, errors.New("not a vmess link")
		}
		o := base("vmess", p)
		o["uuid"] = p.user
		o["security"] = "auto"
		if s := p.get("encryption", "security"); s != "" && s != "tls" && s != "reality" && s != "none" {
			o["security"] = s
		}
		if t := tlsOptions(p.get("security"), p.get("sni"), p.host, p.get("alpn"), p.get("fp"), p.get("allowInsecure"), p.get("pbk"), p.get("sid")); t != nil {
			o["tls"] = t
		}
		tr, err := transportOptions(p.get("type"), p.get("host"), p.get("path"), p.get("serviceName"), p.get("headerType"))
		if err != nil {
			return nil, err
		}
		if tr != nil {
			o["transport"] = tr
		}
		return &Outbound{Profile: Profile{Name: p.name, Type: "vmess", Server: p.host, Port: p.port}, Options: o}, nil
	}
	var v vmessJSON
	if err := json.Unmarshal([]byte(decoded), &v); err != nil {
		return nil, fmt.Errorf("vmess: %w", err)
	}
	port := rawInt(v.Port)
	o := map[string]any{"type": "vmess", "server": v.Add, "server_port": port, "uuid": v.ID, "alter_id": rawInt(v.Aid)}
	security := v.Scy
	if security == "" {
		security = "auto"
	}
	o["security"] = security
	o["packet_encoding"] = "xudp"
	tlsMode := v.TLS
	if t := tlsOptions(tlsMode, v.SNI, func() string {
		if v.Host != "" {
			return v.Host
		}
		return v.Add
	}(), v.ALPN, v.FP, strings.Trim(string(v.Insecure), `"`), "", ""); t != nil {
		o["tls"] = t
	}
	tr, err := transportOptions(v.Net, v.Host, v.Path, v.Path, v.Type)
	if err != nil {
		return nil, err
	}
	if tr != nil {
		o["transport"] = tr
	}
	return &Outbound{Profile: Profile{Name: strings.TrimSpace(v.PS), Type: "vmess", Server: v.Add, Port: port}, Options: o}, nil
}

func parseShadowsocks(link string) (*Outbound, error) {
	rest := link[strings.Index(link, "://")+3:]
	name := ""
	if i := strings.IndexByte(rest, '#'); i >= 0 {
		name, _ = url.PathUnescape(rest[i+1:])
		rest = rest[:i]
	}
	query := ""
	if i := strings.IndexByte(rest, '?'); i >= 0 {
		query = rest[i+1:]
		rest = rest[:i]
	}
	rest = strings.TrimSuffix(rest, "/")
	var method, password, hostport string
	if at := strings.LastIndexByte(rest, '@'); at >= 0 {
		userinfo := rest[:at]
		hostport = rest[at+1:]
		if unescaped, err := url.PathUnescape(userinfo); err == nil {
			userinfo = unescaped
		}
		if decoded, ok := decodeBase64(userinfo); ok && strings.Contains(decoded, ":") {
			userinfo = decoded
		}
		method, password, _ = strings.Cut(userinfo, ":")
	} else {
		decoded, ok := decodeBase64(rest)
		if !ok {
			return nil, errors.New("not a shadowsocks link")
		}
		at := strings.LastIndexByte(decoded, '@')
		if at < 0 {
			return nil, errors.New("not a shadowsocks link")
		}
		method, password, _ = strings.Cut(decoded[:at], ":")
		hostport = decoded[at+1:]
	}
	host, portText, err := net.SplitHostPort(hostport)
	if err != nil {
		return nil, err
	}
	port, _ := strconv.Atoi(portText)
	o := map[string]any{"type": "shadowsocks", "server": host, "server_port": port, "method": method, "password": password}
	if query != "" {
		values, _ := url.ParseQuery(query)
		if plugin := values.Get("plugin"); plugin != "" {
			name, opts, _ := strings.Cut(plugin, ";")
			switch name {
			case "obfs-local", "simple-obfs":
				name = "obfs-local"
			case "v2ray-plugin":
			default:
				return nil, fmt.Errorf("the shadowsocks plugin %s is not supported", name)
			}
			o["plugin"] = name
			o["plugin_opts"] = opts
		}
	}
	return &Outbound{Profile: Profile{Name: strings.TrimSpace(name), Type: "shadowsocks", Server: host, Port: port}, Options: o}, nil
}

func parseHysteria2(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("hysteria2", p)
	password := p.user
	if p.password != "" {
		password += ":" + p.password
	}
	if password == "" {
		password = p.get("auth", "password")
	}
	o["password"] = password
	t := map[string]any{"enabled": true}
	sni := p.get("sni", "peer")
	if sni == "" {
		sni = p.host
	}
	t["server_name"] = sni
	if truthy(p.get("insecure", "allowInsecure")) {
		t["insecure"] = true
	}
	alpn := splitList(p.get("alpn"))
	if len(alpn) == 0 {
		alpn = []string{"h3"}
	}
	t["alpn"] = alpn
	o["tls"] = t
	if obfs := p.get("obfs"); obfs != "" && !strings.EqualFold(obfs, "none") {
		o["obfs"] = map[string]any{"type": obfs, "password": p.get("obfs-password", "obfs_password")}
	}
	if ports := p.get("mport"); ports != "" {
		var list []string
		for _, r := range splitList(ports) {
			list = append(list, strings.ReplaceAll(r, "-", ":"))
		}
		o["server_ports"] = list
	}
	if up, err := strconv.Atoi(p.get("upmbps", "up")); err == nil && up > 0 {
		o["up_mbps"] = up
	}
	if down, err := strconv.Atoi(p.get("downmbps", "down")); err == nil && down > 0 {
		o["down_mbps"] = down
	}
	return &Outbound{Profile: Profile{Name: p.name, Type: "hysteria2", Server: p.host, Port: p.port}, Options: o}, nil
}

func parseHysteria(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("hysteria", p)
	if auth := p.get("auth"); auth != "" {
		o["auth_str"] = auth
	}
	up, _ := strconv.Atoi(p.get("upmbps"))
	down, _ := strconv.Atoi(p.get("downmbps"))
	if up <= 0 {
		up = 50
	}
	if down <= 0 {
		down = 100
	}
	o["up_mbps"], o["down_mbps"] = up, down
	if obfs := p.get("obfsParam", "obfs"); obfs != "" && obfs != "none" && obfs != "xplus" {
		o["obfs"] = obfs
	} else if obfs := p.get("obfsParam"); obfs != "" {
		o["obfs"] = obfs
	}
	sni := p.get("peer", "sni")
	if sni == "" {
		sni = p.host
	}
	t := map[string]any{"enabled": true, "server_name": sni}
	if truthy(p.get("insecure")) {
		t["insecure"] = true
	}
	if a := splitList(p.get("alpn")); len(a) > 0 {
		t["alpn"] = a
	}
	o["tls"] = t
	return &Outbound{Profile: Profile{Name: p.name, Type: "hysteria", Server: p.host, Port: p.port}, Options: o}, nil
}

func parseTUIC(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("tuic", p)
	o["uuid"] = p.user
	password := p.password
	if password == "" {
		password = p.get("password")
	}
	o["password"] = password
	if cc := p.get("congestion_control", "congestion"); cc != "" {
		o["congestion_control"] = cc
	}
	if mode := p.get("udp_relay_mode"); mode != "" {
		o["udp_relay_mode"] = mode
	}
	sni := p.get("sni")
	if sni == "" {
		sni = p.host
	}
	t := map[string]any{"enabled": true, "server_name": sni}
	if truthy(p.get("allow_insecure", "insecure", "allowInsecure")) {
		t["insecure"] = true
	}
	alpn := splitList(p.get("alpn"))
	if len(alpn) == 0 {
		alpn = []string{"h3"}
	}
	t["alpn"] = alpn
	if truthy(p.get("disable_sni")) {
		t["disable_sni"] = true
	}
	o["tls"] = t
	return &Outbound{Profile: Profile{Name: p.name, Type: "tuic", Server: p.host, Port: p.port}, Options: o}, nil
}

func parseWireGuard(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	private := p.user
	if private == "" {
		private = p.get("privatekey", "secretKey", "private_key")
	}
	if unescaped, err := url.PathUnescape(private); err == nil {
		private = unescaped
	}
	public := p.get("publickey", "public_key", "peer_public_key")
	if private == "" || public == "" {
		return nil, errors.New("wireguard: missing keys")
	}
	addresses := splitList(p.get("address", "ip"))
	if len(addresses) == 0 {
		addresses = []string{"172.16.0.2/32"}
	}
	for i, a := range addresses {
		if !strings.Contains(a, "/") {
			if strings.Contains(a, ":") {
				addresses[i] = a + "/128"
			} else {
				addresses[i] = a + "/32"
			}
		}
	}
	peer := map[string]any{
		"address":     p.host,
		"port":        p.port,
		"public_key":  public,
		"allowed_ips": []string{"0.0.0.0/0", "::/0"},
	}
	if psk := p.get("presharedkey", "pre_shared_key", "psk"); psk != "" {
		peer["pre_shared_key"] = psk
	}
	if reserved := splitList(p.get("reserved")); len(reserved) == 3 {
		var r []int
		for _, v := range reserved {
			n, err := strconv.Atoi(v)
			if err != nil || n < 0 || n > 255 {
				r = nil
				break
			}
			r = append(r, n)
		}
		if r != nil {
			peer["reserved"] = r
		}
	}
	if keepalive, err := strconv.Atoi(p.get("keepalive")); err == nil && keepalive > 0 {
		peer["persistent_keepalive_interval"] = keepalive
	}
	o := map[string]any{
		"type":        "wireguard",
		"address":     addresses,
		"private_key": private,
		"peers":       []any{peer},
	}
	mtu, _ := strconv.Atoi(p.get("mtu"))
	if mtu <= 0 {
		mtu = 1280
	}
	o["mtu"] = mtu
	return &Outbound{Profile: Profile{Name: p.name, Type: "wireguard", Server: p.host, Port: p.port}, Endpoint: true, Options: o}, nil
}

func parseSocks(link string) (*Outbound, error) {
	p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	o := base("socks", p)
	user, password := p.user, p.password
	if password == "" && user != "" {
		if decoded, ok := decodeBase64(user); ok && strings.Contains(decoded, ":") {
			user, password, _ = strings.Cut(decoded, ":")
		}
	}
	if user != "" {
		o["username"] = user
		o["password"] = password
	}
	return &Outbound{Profile: Profile{Name: p.name, Type: "socks", Server: p.host, Port: p.port}, Options: o}, nil
}
