package customproxy

import (
	"encoding/base64"
	"strings"
	"testing"
)

var sampleLinks = []string{
	"vless://b831381d-6324-4d53-ad4f-8cda48b30811@example.com:443?encryption=none&security=reality&sni=www.microsoft.com&fp=chrome&pbk=SbVKOEMjK0sIlbwg4akyBg5mL5KZwwB-ed4eEE7YnRc&sid=6ba85179e30d4fc2&type=tcp&flow=xtls-rprx-vision#Reality%20One",
	"vless://b831381d-6324-4d53-ad4f-8cda48b30811@1.2.3.4:8443?security=tls&sni=a.example.com&type=ws&path=%2Fws%3Fed%3D2048&host=a.example.com#WS",
	"vless://b831381d-6324-4d53-ad4f-8cda48b30811@1.2.3.4:443?security=tls&type=grpc&serviceName=grpc#gRPC",
	"trojan://secret@example.org:443?security=tls&sni=example.org&type=ws&path=/t#Trojan",
	"ss://" + base64.RawURLEncoding.EncodeToString([]byte("chacha20-ietf-poly1305:pass")) + "@5.6.7.8:8388#SS",
	"ss://" + base64.StdEncoding.EncodeToString([]byte("aes-256-gcm:pw@9.9.9.9:443")) + "#Old%20SS",
	"hysteria2://letmein@hy.example.com:443?sni=hy.example.com&obfs=salamander&obfs-password=x&insecure=1#HY2",
	"hy2://pw@1.1.1.1:8443/?insecure=1#short",
	"tuic://b831381d-6324-4d53-ad4f-8cda48b30811:pw@tuic.example.com:443?congestion_control=bbr&alpn=h3&udp_relay_mode=native#TUIC",
	"wireguard://" + "yAnz5TF%2BlXXJte14tji3zlMNq%2BhdmP3V6ezEOD2ZaWA%3D" + "@162.159.192.1:2408?address=172.16.0.2%2F32%2C2606%3A4700%3A110%3A8f81%3A%3A1%2F128&publickey=bmXOC%2BF1FxEMF9dyiK2H5%2F1SUtzH0JuVo51h2wPfgyo%3D&reserved=1%2C2%2C3&mtu=1280#WG",
	"socks://dXNlcjpwYXNz@10.0.0.1:1080#Socks",
}

func vmessLink() string {
	j := `{"v":"2","ps":"VMess WS","add":"vm.example.com","port":"443","id":"b831381d-6324-4d53-ad4f-8cda48b30811","aid":"0","scy":"auto","net":"ws","type":"none","host":"vm.example.com","path":"/v","tls":"tls","sni":"","alpn":"h2,http/1.1","fp":"chrome"}`
	return "vmess://" + base64.StdEncoding.EncodeToString([]byte(j))
}

func TestParseAndValidate(t *testing.T) {
	links := append([]string{vmessLink()}, sampleLinks...)
	for _, link := range links {
		out, err := ParseLink(link)
		if err != nil {
			t.Errorf("%s: %v", link, err)
			continue
		}
		if err := Validate(link); err != nil {
			t.Errorf("%s (%s): sing-box refused: %v", out.Name, out.Type, err)
		}
	}
}

func TestSubscription(t *testing.T) {
	body := base64.StdEncoding.EncodeToString([]byte(strings.Join(append(sampleLinks, "garbage", vmessLink()), "\n")))
	profiles, failed := ParseText(body)
	if len(profiles) != len(sampleLinks)+1 || failed != 1 {
		t.Fatalf("got %d profiles, %d failed", len(profiles), failed)
	}
	if profiles[0].Name != "Reality One" {
		t.Fatalf("name %q", profiles[0].Name)
	}
}
