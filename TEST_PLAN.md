# LUTANGAI — Phase 7 Test Plan (Quality Assurance & Performance)

**Project:** `c:\Users\Admin\System Apps\lutangai_flutter` (Flutter 3.47.8 / Dart 3.13.7 / Flame 1.38.2)
**Reference repo (must stay untouched):** `c:\Users\Admin\System Apps\lutangai`
**Host:** Windows 10, i5-10210U, ~8 GB RAM. Heavy jobs (builds, emulator, full test suite) are run sequentially, Gradle daemons are stopped afterwards, and the emulator is shut down when done.

Every item is tagged **AUTOMATED**, **MANUAL-VISUAL** (executed by me on a real build, with screenshots) or **BLOCKED** (cannot be executed on this host). Blocked items are never reported as passed. Results are in `TEST_RESULTS.md`.

## 1. Static quality

| ID | Check | Command | Type |
| --- | --- | --- | --- |
| S1 | Static analysis (lib, test, integration_test, tool) | `dart analyze` | AUTOMATED |
| S2 | Reference TS repo unmodified | `git -C ..\lutangai status --short` (expect empty) | AUTOMATED |

## 2. Functional regression (`test/`, 23 files)

| ID | Scope | Files |
| --- | --- | --- |
| F1 | Live TypeScript to Dart parity (levels, physics, AI, protocol v3) | `test/parity/*` |
| F2 | Game engine, physics, maps, AI, characters, assets, RNG | `test/game`, `physics`, `maps`, `ai`, `characters`, `assets`, `utilities` |
| F3 | Networking: protocol v3, native LAN host, Node `/ws` interop, authoritative sync | `test/networking/*` |
| F4 | Offline operation, persistence, controls | `test/offline`, `persistence`, `controls` |
| F5 | All 27 screens at phone / tablet / desktop sizes, widgets, shell | `test/screens`, `widgets` |

Command: `flutter test --no-pub -j 1` (sequential; the Node-spawning tests are timing sensitive on this host).

## 3. Performance and endurance (`test/performance/phase7_optimization_and_endurance_test.dart`)

| ID | Check | Pass criterion |
| --- | --- | --- |
| P1 | 8-racer Expert Hard Arcade simulation, 2,400 frames | mean and p95 frame cost under the 16.67 ms budget |
| P2 | `TrackPictureCache` cached vs uncached track render | cached render faster; picture cache bounded |
| P3 | Extended Endless endurance, 30+ simulated minutes (108,000+ ticks, 1,000+ chunks) | live chunks <= 30, picture cache <= 24, speed ramps and caps |
| P4 | `SpriteAssetCache`: no duplicate decodes, Flame `images` cache unused | decode count unchanged after reuse |
| P5 | Widget rebuild isolation (`RunnerSprite`, `LiveRaceTracker`, `RaceScreen`) | 0 unnecessary rebuilds across 30 to 60 frames |
| P6 | Camera tracking regression (`viewfinder.position.x` follows `controller.camX`) | within 1e-3 |
| P7 | 2P and 8P LAN snapshot bandwidth over real loopback WebSockets | measured and reported |
| P8 | Mid-race guest disconnect, token reconnect, host close | `away` then `reconnected: true`, clean close |

## 4. Platform builds and runtime

| ID | Check | Command / method | Type |
| --- | --- | --- | --- |
| B1 | Windows release build + launch smoke | `flutter build windows --release --no-pub` | AUTOMATED |
| B2 | Windows desktop end-to-end | `flutter test --no-pub integration_test/app_e2e_test.dart -d windows` | AUTOMATED |
| B3 | Web release build (+ Wasm dry run) | `flutter build web --release --no-pub` | AUTOMATED |
| B4 | Web live gameplay in a browser (title, setup, countdown, race, flip, scroll) | serve `build\web`, drive in Chromium | MANUAL-VISUAL |
| B5 | Android per-ABI release APKs + AAB, signature | `flutter build apk --release --split-per-abi`, `flutter build appbundle --release` (no `--no-pub`, see `BUG_REPORT.md` #6), `apksigner verify` | AUTOMATED |
| B6 | Android 16 emulator: install, cold launch, landscape, immersive, tutorial race, taps | `adb` + screenshots | MANUAL-VISUAL |
| B7 | Android cleartext `ws://` to a non-localhost host | `integration_test/lan_cleartext_probe_test.dart` + `tool/ws_echo_server.dart` via `10.0.2.2` | AUTOMATED |

## 5. Blocked (not executable here)

| ID | Check | Why blocked |
| --- | --- | --- |
| X1 | Physical Android phone/tablet: touch latency, multi-touch, haptics, audio, cutout, gesture back, wakelock, thermal, real frame rate | No device attached |
| X2 | Android 7 to 11 (legacy splash path), 32-bit ARM | Only an Android 16 x86_64 emulator |
| X3 | iOS build and device tests | Needs macOS and Xcode |
| X4 | Two-device Wi-Fi / hotspot LAN, UDP discovery on a real network, AP isolation, firewall prompts | One machine only |
| X5 | Public TLS `wss://` relay | No public server deployed |
| X6 | Play Store upload / Play App Signing | Not attempted |

## 6. Exit criteria

1. `dart analyze` reports no issues.
2. The full automated suite passes with exit code 0.
3. All build artifacts produce and the signature verifies.
4. Every defect found is fixed with a regression test where feasible, or listed as open in `BUG_REPORT.md`.
5. Blocked items are listed explicitly in `DEVICE_COMPATIBILITY.md`.
