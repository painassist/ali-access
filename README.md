<p align="center"><img src="docs/images/logo.png" width="160" alt="Ali Access"></p>

# Ali Access

Ali Access is a free VPN for Android with a black-and-gold look. It can carry your traffic two ways:

- **Mozilla servers**: with a Firefox (Mozilla) account, through Mozilla's VPN servers over HTTP/1.1, HTTP/2 and HTTP/3 tunnels, with smart routing, encrypted DNS and options for networks that block connections.
- **My configs**: through your own V2Ray / Xray / sing-box configs, like v2rayNG or Hiddify.

## Features

- **Configs page (My configs)**: import share links from the clipboard, by typing, by scanning a QR code with the camera, or from a QR code in an image. Supported: `vless://` (incl. REALITY and XTLS Vision), `vmess://`, `trojan://`, `ss://` (incl. obfs / v2ray-plugin), `hysteria2://` / `hy2://`, `hysteria://`, `tuic://`, `wireguard://` and `socks://`, over TCP, WebSocket, gRPC, HTTP/2, HTTPUpgrade and QUIC transports. The configs run in the app's Go core on [sing-box](https://github.com/SagerNet/sing-box); the VPN path (hev-socks5-tunnel) is the same as for Mozilla's servers.
- **Subscriptions**: add subscription URLs (base64 or plain lists), update them on demand or automatically every 6/12/24/72 hours while the app runs; traffic used / total and expiry are shown when the provider sends them. A subscription blocked on the direct path is fetched again through the running config.
- **Latency tests and Auto (fastest)**: real-delay (URL) test or TCP ping for every config, with the delay in ms on each; "Auto (fastest)" tests all before connecting and uses the fastest. The Mozilla server list has its own delay test and "Fastest" choice.
- **Favorites**: star configs and Mozilla locations; a Favorites filter at the top of both lists.
- **Quick Settings tile** and home-screen widget to connect or disconnect, with the shield icon; the notification shows the location or config, the speed and a Disconnect button.
- **Kill switch**: when the connection drops, the VPN stays up and holds the traffic while it reconnects, instead of turning off. For protection even when the app is not running, the Protection page opens Android's VPN settings for *Always-on VPN* and *Block connections without VPN*.
- **Split tunneling**: choose apps that bypass the VPN, or the only apps that use it; search, system apps, select all / clear, import and export. Works with both Mozilla servers and My configs.
- **Live speed, connection timer and session traffic** under the connect shield.
- English, Persian (right-to-left) and more languages.

## Download

Get the latest APK from the [Releases](https://github.com/painassist/ali-access/releases/latest) page:

- `Ali-Access-Android-arm64-v8a.apk` for most phones
- `Ali-Access-Android-universal.apk` if you are not sure

From version 1.1.0 every build is signed with the same Ali Access release key, so a new build installs over the previous one. Builds before 1.1.0 were signed with a temporary key: uninstall that version once before installing 1.1.0.

## Building

The workflow `.github/workflows/android.yml` builds the Go core with gomobile (tags `with_quic,with_utls,with_wireguard,with_gvisor`) and the Flutter app, and publishes the APKs as a release. The release key is kept in the repository (`app/android/release.jks` and `app/android/key.properties`) for this personal, sideloaded project; when the repository secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD` are set, they take its place.

## Credits and license

Ali Access is a modified version of [Arman VPN](https://github.com/armanlife/arman-vpn-client) by armanlife, and like it is released under the GNU General Public License v3.0 (see `LICENSE`). My configs use [sing-box](https://github.com/SagerNet/sing-box) (GPL-3.0 or later). It is not made, owned or endorsed by Mozilla.
