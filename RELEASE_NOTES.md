# LUTANGAI v1.0.0 — Official Release Notes

**Release:** `LUTANGAI v1.0.0` (`1.0.0+1`)  
**Date:** December 4, 2026  
**Tagline:** *Flip. Run. Survive. Win.*

---

## Overview

**LUTANGAI v1.0.0** marks the official release of the Flutter + Flame Edition across **Android**, **Windows (x64)**, **Web**, and the compatible **Node.js `/ws` Multiplayer Relay Server**, preserving all gameplay, original artwork, AI opponents, maps, offline support, and multiplayer modes.

---

## Highlights & Release Deliverables

### Gameplay, Art & Audio
- **8 Original Chibi Runners** (`EMBER`, `DASH`, `LEAF`, `SPARK`, `MIST`, `RUSH`, `PIXIE`, `WAVE`), each with 9-pose sprite atlases (`1152×128`), outfits, and custom particle effects.
- **6 Procedural Maps** (`01 FIRST RUN`, `02 THE CROSSING`, `03 SPLIT PASSAGE`, `04 BROKEN GROUNDS`, `05 FINAL STRETCH`, `06 ENDLESS RUN`) validated for deterministic parity, plus 4 track intensity tiers (`Easy`, `Normal`, `Hard`, `Insane`).
- **4 AI Difficulty Levels** (`Easy`, `Normal`, `Hard`, `Expert`) supporting 1–7 fair AI rivals governed by identical physics and a shared per-frame `ThinkBudget`.
- **Full Offline Suite:** Solo Race (Classic / Knockout / Chase; Arcade vs Classic Gravity), Practice (60%/80%/Full speed, Deadly/Harmless spikes, checkpoints), Endless Run (3 lives, rising pace), 4-Race Tournament Cup, Daily Run, Personal Ghost Racing, 12-Lesson Interactive Tutorial, Leaderboards, and local persistence.
- **Original Audio & Responsive UI:** Race BGM & SFX cues, adaptive quality scaling, colour-assist spike markers, reduced-motion respect, left-handed touch layout, and custom key rebinding.

### Android Release (`com.lutangai.game`)
- Signed universal APK (`58.08 MB`), split-ABI APKs (`arm64-v8a` `22.50 MB`, `armeabi-v7a` `20.18 MB`, `x86_64` `23.98 MB`), and Google Play App Bundle (`55.88 MB`).
- Verified APK Signature Scheme v2 (`CN=LUTANGAI` RSA-2048).
- Adaptive launcher icon, Android 12+ SplashScreen API + legacy splash drawable (`#11151B`), `sensorLandscape` lock, immersive fullscreen, and strict TLS `network_security_config.xml` (while permitting LAN `ws://` via `dart:io`).

### Windows x64 Release
- Native AOT release executable (`lutangai.exe`) with all runtime DLLs, ICU data, Flutter assets, and documentation packaged in `release/windows/LUTANGAI-v1.0.0-windows-x64-portable.zip`.
- Verified extraction and standalone execution of the portable ZIP in an isolated temporary directory (`MainWindowTitle = LUTANGAI`).
- Inno Setup 6 installer script prepared at `deploy/windows/lutangai.iss`.

### Web Release & Production Hosting
- Release Web bundle compiled to `build/web/` (`44.93 MB`, 109 files, Wasm dry-run clean, icon fonts tree-shaken).
- Added SPA route normalization (`onGenerateRoute` / `onUnknownRoute`), query invite link parsing (`?room=CODE&net=online&server=...`), **Copy invite link** button in multiplayer lobbies, and automatic same-origin `wss://` discovery on HTTPS deployments.
- Verified live rendering, Flame gameplay, WebSocket `/ws` room creation, and SPA deep-link routes (`/multiplayer/join?room=...`) in Chromium.

### Multiplayer Infrastructure
- **Native IP-based LAN Hosting preserved:** Android & Windows host rooms directly on port `8080` (with fallback ports `8081–8083`, `9000`), optional UDP room discovery (`41234`), and manual IPv4 + port joining over Wi-Fi or mobile hotspots with **zero internet dependency**.
- **Production Node.js Relay (`server/`):** Zero-bloat `node:http`/`node:https` + `ws` server (`v1.0.0`) with:
  - Protocol v3 `/ws` room relay, 25s token-authenticated mid-race grace reconnect, 15s ping/pong heartbeats, 15m idle cleanup, rate limiting, and 64 KB payload caps.
  - `GET /health` & `GET /healthz` JSON health endpoints + `GET /metrics` Prometheus metrics.
  - Structured text/JSON logging (`--log-format`, `--log-file`) and global error handlers.
  - Production reverse-proxy & hosting configs under `deploy/` (`Dockerfile`, `Dockerfile.relay`, `Caddyfile`, `nginx.conf`, `firebase.json`, `vercel.json`, `fly.toml`, `render.yaml`, `lutangai-server.service`).

### Documentation
- `USER_MANUAL.md`, `INSTALLATION_GUIDE.md`, `DEPLOYMENT_GUIDE.md`, `RELEASE_NOTES.md`, and `TROUBLESHOOTING.md`.

---

## Verification Summary (`LUTANGAI v1.0.0`)

- `dart analyze`: **PASS** (`No issues found!`)
- `npm --prefix server test`: **PASS** (`3 / 3`, covering HTTP/health/metrics/SPA, WS v3 relay/grace reconnect, and real HTTPS + WSS TLS)
- `flutter test --no-pub -j 1`: **PASS** (`197 / 197` across all unit, widget, parity, networking, performance, offline, and screen suites)
- `flutter test --no-pub integration_test/app_e2e_test.dart -d windows`: **PASS** (`2 / 2` live Windows Flame E2E & loopback LAN tests)
- Android Release APKs + AAB build & `apksigner` / `jarsigner` signature check: **PASS**
- Windows Portable ZIP extract & standalone launch: **PASS**
- Web Release HTTPS + WSS TLS check & live Chromium render + `/ws` verification: **PASS**

---

## Known Limitations & Unsupported Targets

- **iOS / iPadOS:** Not built or tested (requires macOS + Xcode; see `IOS_BUILD.md`).
- **macOS / Linux desktop binaries:** Not built or verified.
- **Windows `.exe` Installer:** Inno Setup (`iscc`) is not installed on this Windows host, so `LUTANGAI-v1.0.0-windows-x64-setup.exe` was not compiled (portable `.zip` + `.iss` script provided).
- **Public Cloud Deployment:** Verified locally on `https://127.0.0.1` + `wss://`; public internet URLs must be provisioned by deploying `deploy/` + `server/` + `build/web/` to your domain/cloud provider.
- **Physical Device Hardware Matrix:** Real multi-device Wi-Fi/hotspot RF play, physical phone touch ergonomics/haptics/audio, and Android 7–11 hardware remain to be verified on physical mobile hardware.
