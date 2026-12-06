# LUTANGAI v1.0.0 — Production Deployment & Infrastructure Guide

Guide for hosting the **LUTANGAI Flutter Web** application and the **LUTANGAI Node.js `/ws` Multiplayer Relay Server** (`server/`).

> **Important scope note:** On this development workstation, the production server, TLS (`https://` / `wss://`), `/health`, `/metrics`, SPA fallback routing, and Web static bundle were deployed and verified locally (`127.0.0.1`). No public internet cloud environment was pushed from this workstation—use the verified configurations under `deploy/` below when deploying to your own VPS, container host, or static CDN.

---

## 1. Architecture Overview

| Component | Source | Default Port | Purpose |
| --- | --- | --- | --- |
| **Native LAN Host** *(in-app)* | `lib/networking/native_lan_host_io.dart` | `8080` *(alt `8081–8083`, `9000`)* + UDP `41234` | Zero-internet Wi-Fi & Hotspot LAN room host on Android and Windows. **Completely independent of online services.** |
| **Node.js Web & `/ws` Relay** | `server/index.mjs` + `server/rooms.mjs` | `9000` | Production Protocol v3 WebSocket relay (`/ws`), Flutter Web static + SPA host, `/health` JSON health check, and `/metrics` Prometheus scrape endpoint. |
| **Flutter Web Release** | `build/web/` | Served via Node / CDN / Proxy | Browser build of LUTANGAI with SPA routing, invite URL support (`?room=CODE&net=online`), and automatic same-origin `wss://` discovery over HTTPS. |

---

## 2. Server Features (Online Multiplayer & Monitoring)

`server/index.mjs` (`lutangai-server` v1.0.0) provides:
- **Protocol v3 `/ws` Relay (`rooms.mjs`):**
  - `create`, `join`, `relay`, `room-state`, `host-close`, `ws-ping` / `ws-pong`.
  - **25-second mid-race reconnection grace window** keyed by guest token (`reconnected: true` / `peer-open`), so transient Wi-Fi/LTE drops re-sync seamlessly.
  - **15-second WebSocket ping/pong heartbeat** and **15-minute idle room reaper** (`ROOM_IDLE_MS`).
  - Anti-spoofing (`from` stamped by server), 64 KB max payload limit (`1009`), and per-connection rate limiting (`240 msg/s`, `1008`).
- **Health Checks (`GET /health`, `GET /healthz`):**
  - Compatible with `LanNetworkInfo.checkServerHealth` in the Android/Windows/Web clients.
  - Returns HTTP `200` with `ok`, `name`, `version`, `wsPath`, `wsClients`, `rooms`, `counters`, `httpErrors`, `memoryMb`, `lanAddresses`, `built`, `signallingOnly`, `https`, `proxied`, and `uptime`.
- **Prometheus Monitoring (`GET /metrics`):**
  - Exposes `lutangai_up`, `lutangai_rooms_active`, `lutangai_ws_clients_active`, `lutangai_connections_total`, `lutangai_rooms_created_total`, `lutangai_reconnects_total`, `lutangai_messages_relayed_total`, `lutangai_errors_total`, `lutangai_rejected_payloads_total`, `lutangai_rate_limited_total`, `lutangai_process_resident_memory_bytes`, and `lutangai_uptime_seconds`.
  - Optionally protect `/metrics` with `METRICS_TOKEN=<secret>` (`Authorization: Bearer <secret>`) or restrict access at Caddy/Nginx.
- **Structured Error & Operational Logging:**
  - `--log-format json` (or `LOG_FORMAT=json`) for Docker/journald/log collectors.
  - `--log-file <path>` (or `LOG_FILE=<path>`) for persistent log append output.
  - Captures `uncaughtException`, `unhandledRejection`, HTTP `clientError`, static read errors, WS socket/server errors, heartbeat timeouts, malformed JSON, oversized payloads, and rate limits.
- **Flutter Web Hosting & SPA Routing:**
  - Serves `build/web/` with accurate MIME types (`.wasm`, `.js`, `.mjs`, `.webp`, `.wav`, `.ttf`), immutable 1-year cache headers for `assets/` & `canvaskit/`, `no-cache` for `index.html` & `flutter_bootstrap.js` & `manifest.json`, security headers (`X-Content-Type-Options`, `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy`, `Strict-Transport-Security` over HTTPS), and SPA fallback to `index.html` for extensionless application routes (while missing `.js`/`.wasm`/image assets return `404`).

---

## 3. Running Locally (Development, LAN Relay, or Local HTTPS/WSS Verification)

```powershell
cd "c:\Users\Admin\System Apps\lutangai_flutter\server"
npm ci --omit=dev
node index.mjs
```

### Common CLI Flags & Environment Variables
| Flag | Env Var | Default | Description |
| --- | --- | --- | --- |
| `--port` | `PORT` | `9000` | HTTP/HTTPS + WS listen port |
| `--host` | `HOST` | `0.0.0.0` | Bind interface |
| `--ws-path` | `WS_PATH` | `/ws` | WebSocket endpoint path |
| `--web-dir` | `WEB_DIR` | `../build/web` | Flutter Web bundle directory |
| `--ssl-key`, `--ssl-cert` | `SSL_KEY`, `SSL_CERT` | *(empty)* | Enable native Node HTTPS + WSS TLS |
| `--proxied` | `PROXIED` | `false` | Trust `X-Forwarded-Proto: https` behind Caddy/Nginx/Cloud |
| `--signalling-only` | `SIGNALLING_ONLY` | `false` | Run `/ws`, `/health`, `/metrics` without static Web files |
| `--log-format` | `LOG_FORMAT` | `text` | `text` or `json` |
| `--log-file` | `LOG_FILE` | *(empty)* | Append operational/error logs to disk |
| *(env only)* | `ALLOWED_ORIGINS` | *(empty)* | Comma-separated allowed `Origin` headers for `/ws` |
| *(env only)* | `METRICS_TOKEN` | *(empty)* | Bearer token required on `GET /metrics` |

---

## 4. Production Deployment Options

### Option A: Single VPS with Automatic Let's Encrypt HTTPS + WSS (Recommended)
Files: `deploy/Caddyfile` (or `deploy/nginx.conf`) + `deploy/lutangai-server.service`

1. Build Flutter Web locally or on the build host:
   ```bash
   flutter build web --release
   ```
   *(Optional: bake a custom online relay URL into mobile/Web clients with `--dart-define=LUTANGAI_ONLINE_URL=wss://play.example.com`. When served directly from `https://play.example.com`, the Web client auto-defaults to `wss://play.example.com/ws` automatically.)*
2. Upload `server/` and `build/web/` to `/opt/lutangai/` and run `npm ci --omit=dev` inside `/opt/lutangai/server`.
3. Install the systemd unit (`deploy/lutangai-server.service`) and enable it:
   ```bash
   sudo cp deploy/lutangai-server.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now lutangai-server
   ```
4. Configure DNS `A` / `AAAA` for `play.example.com`, update `deploy/Caddyfile` with your domain, and reload Caddy (`caddy reload --config /etc/caddy/Caddyfile`). Caddy automatically provisions TLS certificates, upgrades `/ws` to `wss://`, enables `Strict-Transport-Security`, and blocks public `/metrics` scraping.

### Option B: Docker / Container Hosting (Combined Web + `/ws` or Relay-Only)
Files: `.dockerignore`, `deploy/Dockerfile`, `deploy/Dockerfile.relay`

```bash
# Combined Web + /ws Relay (after `flutter build web --release`)
docker build -f deploy/Dockerfile -t lutangai:1.0.0 .
docker run -d -p 9000:9000 --name lutangai lutangai:1.0.0

# Standalone /ws Relay only (when Web is hosted on CDN)
docker build -f deploy/Dockerfile.relay -t lutangai-relay:1.0.0 .
docker run -d -p 9000:9000 --name lutangai-relay lutangai-relay:1.0.0
```

### Option C: Fly.io or Render (Managed TLS `https://` + `wss://`)
- **Fly.io (`deploy/fly.toml`):** Build `flutter build web --release`, verify `app = "..."` in `deploy/fly.toml`, and deploy:
  ```bash
  fly launch --config deploy/fly.toml --copy-config --no-deploy
  fly deploy --config deploy/fly.toml --dockerfile deploy/Dockerfile
  ```
- **Render (`deploy/render.yaml`):** Connect repository as a Blueprint (`deploy/render.yaml`) to run the `/ws` relay with `healthCheckPath: /health` and automatic TLS.

### Option D: Split Static Hosting (Firebase Hosting / Vercel) + Dedicated `/ws` Relay
- **Firebase Hosting (`deploy/firebase.json`):** Contains SPA rewrite (`** -> /index.html`), cache rules (`assets/**`, `canvaskit/**` immutable vs `no-cache` bootstrap/manifest), and security headers. Deploy `build/web` to your dedicated Firebase Hosting site (`firebase deploy --config deploy/firebase.json --only hosting`), and bake your relay URL into the Web build:
  ```bash
  flutter build web --release --dart-define=LUTANGAI_ONLINE_URL=wss://relay.example.com
  ```
- **Vercel (`deploy/vercel.json`):** Copy `deploy/vercel.json` into `build/web/vercel.json` and deploy `build/web` (`vercel --prod build/web`).

---

## 5. Offline LAN Independence Guarantee

- Removing or shutting down any online server **does not** break solo races, tutorials, daily runs, ghost races, leaderboards, or native IPv4 LAN hosting on Android or Windows.
- Offline native apps ship with `LUTANGAI_ONLINE_URL` unset by default (`NetworkDefaults.compileTimeOnlineServer == ""`), never block on DNS/HTTP calls at launch, and bind `0.0.0.0:8080` locally via `dart:io` whenever a user starts a LAN room.

---

## 6. Current Deployment Status & Limitations

- **Verified locally:**
  - `server/server.test.mjs` (`3 / 3` pass): `/health`, `/healthz`, `/metrics`, static serving, SPA fallback, WebSocket v3 relay, 25s grace reconnect, malformed JSON handling, JSON file logging, and real TLS `https://` + `wss://` with HSTS.
  - Dart `LanNetworkInfo.checkServerHealth` & `RoomController` live interop against `server/index.mjs` (`/ws`).
  - Live Flutter Web `build/web/` served over `https://127.0.0.1` + `wss://` in Chromium.
- **Not executed on this workstation (requires user's cloud/domain credentials):**
  - No public domain, DNS record, or cloud project (`Fly.io`, `Render`, `Firebase`, `Vercel`, or VPS) was provisioned or pushed. Verify `https://<your-domain>/health` and a two-client `wss://` race after your own cloud deployment.
