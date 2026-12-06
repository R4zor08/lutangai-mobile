# LUTANGAI v1.0.0 — Troubleshooting Guide

Solutions for common installation, gameplay, LAN/hotspot networking, and online server issues.

---

## 1. LAN, Wi-Fi & Hotspot Multiplayer

### Joining device shows "CANNOT REACH ROOM" or times out
1. **Confirm the same network:** All players must be connected to the exact same Wi-Fi SSID or mobile hotspot (not guest Wi-Fi, VPNs, or cellular fallback).
2. **Verify IP & Port manually:** Ignore UDP auto-scan if it shows nothing and enter the exact **Host IP** + **Port** shown in the Host lobby (`Join IP: ...:8080`). Note that standalone Node.js servers default to port `9000`, whereas in-app Native LAN Hosting defaults to port `8080` (or `8081–8083` if busy).
3. **Windows Defender Firewall blocking incoming LAN connections:**
   - When Windows hosts a room for the first time, allow `lutangai.exe` (or `node.exe`) on **Private** (and **Public** if using a phone hotspot) networks.
   - If dismissed earlier, open **Windows Security -> Firewall & network protection -> Allow an app through firewall** and check both **Private** and **Public** boxes for **LUTANGAI**.
4. **Router AP / Client Isolation:** Many public, café, hotel, campus, or guest Wi-Fi networks block device-to-device traffic (`Client Isolation` / `AP Isolation`). Switch to a home router or a **mobile hotspot**.
5. **Android "Switch to mobile data" hijack:** When a phone joins a hotspot that has no internet access, Android/iOS may silently route socket traffic over LTE/5G instead of Wi-Fi. Accept the *"Keep Wi-Fi connection without internet?"* prompt or temporarily turn off Mobile Data on joining phones.

### UDP Room Discovery shows no nearby rooms
- Some mobile hotspots and corporate routers drop UDP broadcast packets on port `41234`.
- **Workaround:** Use **Manual Host IP Address + Port + 5-character Room Code** in `Join Game`. TCP/WebSocket connections (`8080` / `9000`) succeed even when UDP broadcast is filtered.

### Browser (Web) player cannot click "Open LAN Room"
- Web browsers cannot open raw listening TCP sockets inside a tab for security reasons.
- **Solutions:**
  - Host the room from the **Android** or **Windows** native app, **or**
  - Run `node server/index.mjs` on a PC on the LAN and select **Use external relay** / configure the server under **Server settings**.

### "RECONNECTING…" appears or guest disconnects mid-race
- Both `NativeLanHostServer` and `server/index.mjs` keep a **25-second** grace window during live races and ping every 15s (Node) / 10s (Dart).
- Stay within Wi-Fi/hotspot range; if signal returns within 25s, your runner resumes automatically using the session token.

---

## 2. Online Multiplayer & Server Issues

### "Online public servers must use https:// / wss:// (TLS)" or "Check Server" fails
- Non-private online servers **require TLS (`https://` and `wss://`)**—insecure `ws://` / `http://` URLs are rejected for public hostnames.
- Verify your reverse proxy (Caddy/Nginx/Fly/Render) terminates TLS and forwards `Upgrade: websocket` and `Connection: upgrade` on `/ws`.
- Verify `/health` returns HTTP `200` with `{"ok": true, ...}` from a browser or `curl https://your-domain/health`.

### Web app loads on HTTPS, but multiplayer fails to connect to `/ws`
- Confirm `/ws` is routed to the Node server (`server/index.mjs`), not rewritten to `/index.html` by a static CDN.
- If the Web frontend is hosted on static hosting (e.g. Firebase Hosting / Vercel) while the `/ws` server is hosted elsewhere (e.g. Render / Fly.io), enter the relay hostname in **Server settings** or build the Web app with `--dart-define=LUTANGAI_ONLINE_URL=wss://relay.example.com`.

### Server fails to start with `EADDRINUSE`
- Another process is already listening on port `9000` (or the specified `--port`).
- Start on another port (`node server/index.mjs --port 9001` or `PORT=9001 npm start`) or stop the conflicting process.

---

## 3. Android Installation & Runtime

### "App not installed" or signature conflict when updating APK
- Debug APKs and release APKs use different signing certificates. Uninstall any prior debug build first (`adb uninstall com.lutangai.game` or long-press uninstall on the phone), then install the signed release APK.

### Wrong CPU architecture APK
- `app-arm64-v8a-release.apk` targets modern 64-bit Android phones. Older 32-bit devices need `app-armeabi-v7a-release.apk`. If unsure, install the universal **`app-release.apk`**.

### No audio or haptic feedback on Android
- Check in-game **Settings -> Sound** (and **Music** / **Effects** sliders) as well as device media volume and Do Not Disturb / silent mode.
- Vibration requires device vibrator hardware and **Settings -> Controls -> Vibration** enabled.

---

## 4. Windows Installation & Runtime

### Windows Defender SmartScreen ("Windows protected your PC")
- Because the release binary is unsigned by a commercial EV Authenticode certificate, SmartScreen may warn on first download. Click **More info -> Run anyway** after verifying the archive's SHA-256 checksum.

### Missing `VCRUNTIME140.dll` or `MSVCP140.dll`
- Install the official **Microsoft Visual C++ 2015–2022 Redistributable (x64)** from Microsoft, then relaunch `lutangai.exe`.

### Missing assets / blank launch window
- Always extract the **entire** portable ZIP archive so `lutangai.exe`, all `.dll` files, and the `data\` folder remain together in the same directory. Do not move `lutangai.exe` out of its folder alone.

---

## 5. Flutter Web & Browser Issues

### Blank screen or stale cached version after deploying an update
- Ensure your static server / reverse proxy serves `index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`, `manifest.json`, and `version.json` with `Cache-Control: no-cache, no-store, must-revalidate` (pre-configured in `server/index.mjs`, `deploy/firebase.json`, and `deploy/vercel.json`).
- Clear site cache / hard refresh (`Ctrl+Shift+R`) if upgrading from an older cached service worker.

### Deep link path like `/multiplayer/join?room=ABCDE` returns 404 from server
- Static hosts must rewrite unknown extensionless paths to `/index.html` (pre-configured in `server/index.mjs`, `deploy/firebase.json`, `deploy/vercel.json`). Inside the app, `LutangaiApp` handles normalized paths, trailing slashes, and `?room=` invite parameters automatically.

### Browser audio doesn't play until first click/tap
- Modern browsers block Web Audio autoplay until user gesture. Press `Space` or click/tap on the Title screen to unlock audio playback immediately.
