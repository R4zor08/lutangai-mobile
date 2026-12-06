# LUTANGAI — Feature Parity Matrix (React/TS vs. Flutter/Flame)

**Reference Implementation:** `c:\Users\Admin\System Apps\lutangai` (`v0.9.2`, Git tag `phase-5a-pre-flutter-checkpoint`, preserved untouched)  
**Flutter Migration Target:** `c:\Users\Admin\System Apps\lutangai_flutter`  
**Validation Milestone:** Phase 5B.8 — Flutter Migration Validation (December 4, 2026)

## Allowed Classification Taxonomy

Every feature below is classified strictly as one of:
- `verified` — Implemented and verified by automated unit/widget/integration tests, live cross-language TS↔Dart parity checks, and/or platform build & startup checks on this workstation.
- `implemented but untested` — Fully implemented in code, not yet verified on real target networks or environments.
- `partially implemented` — Implemented with intentional scope divergence or non-1:1 protocol replacement vs. the React/TS baseline.
- `missing` — Not present in the Flutter codebase.
- `failed validation` — Validation ran and failed.
- `blocked` — Cannot be built or executed in this single Windows workstation environment (e.g. requires a second device, physical phone/tablet, or macOS + Xcode).

---

## 1. Core Feature Parity Checklist (All 30 Required Features)

| # | Feature | Classification | Flutter/Flame Implementation & Validation Evidence |
| --- | --- | --- | --- |
| 1 | Eight original characters | `verified` | `CharacterCatalog.all` (`ember`, `wave`, `bolt`, `shade`, `dash`, `spark`, `leaf`, `alloy`), colors, taunts, FX, identical base physics (`12×18` hitbox). Verified by `asset_migration_test.dart`, `character_atlas_test.dart`, `race_engine_and_flame_test.dart`, `all_screens_test.dart`, and Web/Windows runtime boots. |
| 2 | Character animations | `verified` | 8 byte-identical `1152×128` 9-frame RGBA atlases + `128×128` portraits, pivot `(70, 125)`, and all 10 `RunnerPose` states (`ready`, `idle`, `run`, `flip`, `fall`, `land`, `hit`, `dead`, `respawn`, `victory`). Verified by `asset_migration_test.dart`, `character_atlas_test.dart`, `race_engine_and_flame_test.dart`, and live Flame `RunnerWorldComponent`. |
| 3 | Six maps | `verified` | All 6 maps (`first-run`, `the-crossing`, `split-passage`, `broken-grounds`, `final-stretch`, `endless-run`), `1584×672` map backdrops + `menu.jpg`, and 4 track tiers (`Easy`, `Normal`, `Hard`, `Insane`). Verified by `map_catalog_test.dart`, `level_test.dart`, `ts_parity_test.dart`, and 22 live Node/TS parity runs in `cross_language_parity_test.dart`. |
| 4 | Automatic running | `verified` | Fixed 60 Hz horizontal progression (`speedBase`, `speedGain`, `speedMax`) verified in `physics_test.dart`, `race_engine_and_flame_test.dart`, live TS parity (`cross_language_parity_test.dart`), and Windows E2E Flame race (`integration_test/app_e2e_test.dart`). |
| 5 | Gravity switching | `verified` | `doSwitch`, floor/ceiling toggle, single mid-air flip (`canSwitch`), pointer-down touch, `FLIP` button, keyboard bindings, and `InputGate` buffering/dedupe verified in `physics_test.dart`, `cross_language_parity_test.dart`, `input_gate_test.dart`, `mobile_controls_widget_test.dart`, and Windows E2E. |
| 6 | Floor and ceiling collisions | `verified` | `stepBody`, floor/ceiling clamping, solid/floater/mover platforms, `moverY`, `spikeCycle`, wall trap kill (`trapped`), void fall, static/pop-up spikes, and flip zones verified bit-for-bit against live TS in `cross_language_parity_test.dart`. |
| 7 | Four AI difficulty levels | `verified` | `Easy`, `Normal`, `Hard`, `Expert` predictive profiles (`AiProfiles`) verified in `ai_test.dart`, `ts_parity_test.dart` (1800 ticks × 4 difficulties), and `all_screens_test.dart` (Solo & Multiplayer AI Skill UI). |
| 8 | One to seven AI opponents | `verified` | `1–7` AI bots (`capped at 7`, 8 total racers) across Solo, Cup, and Multiplayer verified in `ai_test.dart`, `ts_parity_test.dart` (8-racer parity), and `multiplayer_lobby_screen.dart` step counters (`0–6` bots in MP, `1–7` in Solo). |
| 9 | Classic Gravity Race | `verified` | `RaceStyle.gravity` (`Classic` rules, zero orbs/boost pads/sprint/skills/slipstream, 3 lives) verified in `race_engine_and_flame_test.dart`, `ts_parity_test.dart`, and `all_screens_test.dart`. |
| 10 | Arcade Race | `verified` | `RaceStyle.arcade` (`Sprint` 1.25×, `Overdrive` 1.40×, boost pads, orbs, `Uppercut`, `Quake`, `Shield`, slipstream, bumps, plus `Orbs on`/`Clean racing` toggle fixed in 5B.8 for MP lobby) verified in `race_engine_and_flame_test.dart` and `all_screens_test.dart`. |
| 11 | Practice | `verified` | No bots, infinite respawns, speed (`60%`/`80%`/`Full`), and `Spikes` (`Deadly`/`Harmless` -> `invincible`) verified in `race_engine_and_flame_test.dart`, `all_screens_test.dart`, and Windows E2E (`app_e2e_test.dart`). |
| 12 | Solo | `verified` | Solo race flow, rule presets (`Classic`/`Elimination`/`Knockout`/`Chase`), map/length/tier/bot selection, and ghost toggle verified in `all_screens_test.dart` and `race_engine_and_flame_test.dart`. |
| 13 | Endless | `verified` | `endless-run`, infinite procedural generation + `recycleChunks`/`liveChunks`, single-life `Elimination` rules, and `bestEndless` persistence verified in `level_test.dart`, `cross_language_parity_test.dart`, `offline_operation_test.dart`, and `all_screens_test.dart`. |
| 14 | Tournament | `verified` | 4-race shuffled Points Cup (`CupState`), `[10,8,6,5,4,3,2,1]` scoring + clean-run +1 bonus, Cup standings table, and Cup victory/champion tracking verified in `race_engine_and_flame_test.dart`, `offline_operation_test.dart`, and `all_screens_test.dart`. |
| 15 | Ghost Racing | `verified` | 15 Hz ghost recording (`0.1 px` rounding, `<260 KB`), best-time replacement, cold-restart reload, playback interpolation (`ghostAt`), HUD `GHOST` gap, and `Race your ghost` flow verified in `local_persistence_test.dart`, `race_engine_and_flame_test.dart`, and `all_screens_test.dart`. |
| 16 | Daily Challenges | `verified` | Deterministic FNV-1a `dailySeed`/`dailyMap`/`dailyChallenge`, 5 challenge goals, daily countdown, streak & best time persistence verified in `local_persistence_test.dart`, `offline_operation_test.dart`, and `all_screens_test.dart`. |
| 17 | Tutorial | `verified` | 12 interactive forced-chunk lessons (`TutorialLessons.all`), 1 rival bot, HUD hints, first-run routing, pause-quit `first-run` seen persistence (fixed in 5B.8), and Results lesson summary verified in `race_engine_and_flame_test.dart`, `all_screens_test.dart`, and `app_e2e_test.dart`. |
| 18 | Race countdown | `verified` | Lineup camera + 3-light `StartSequenceOverlay` + `GO!` + synced multiplayer start verified in `shared_ui_widgets_test.dart`, `race_engine_and_flame_test.dart`, `authoritative_sync_and_node_interop_test.dart`, and `app_e2e_test.dart`. |
| 19 | Race Progress Tracker | `verified` | 60 Hz `LiveTick` stream (`RaceController`), interpolated `RaceProgressBar`, animated `LiveRaceTracker`, and 5B.8 `GameWidget` build-phase update fix verified in `race_progress_bar_and_tracker_test.dart`, `shared_ui_widgets_test.dart`, and live Flame Windows E2E. |
| 20 | Live rankings | `verified` | Real-time `RaceEngine.ranking()`, HUD rank/gap meters, `LiveRaceTracker`, `FinalStandingsWidget`, and authoritative remote snapshot rankings verified in `race_engine_and_flame_test.dart`, `race_progress_bar_and_tracker_test.dart`, and `authoritative_sync_and_node_interop_test.dart`. |
| 21 | Checkpoints | `verified` | Exact section checkpoint generation (parity-matched against TS in `cross_language_parity_test.dart`), checkpoint tracking (`lastCheckpoint`), and setup toggle verified in `level_test.dart` and `race_engine_and_flame_test.dart`. |
| 22 | Respawning | `verified` | Respawn timer, rewind to `lastCheckpoint`, temporary `protect` shield, 3-life limit in Classic vs. infinite in Practice vs. single-life Elimination verified in `race_engine_and_flame_test.dart` and `authoritative_sync_and_node_interop_test.dart`. |
| 23 | LAN multiplayer | `verified` | Embedded `dart:io` `NativeLanHostServer` (`:8080` + alt fallback), Protocol v3 + `InputGuard`, 2–8 player lobby/bots/AI Skill/Orbs controls, disconnect grace/reconnection, prediction/reconciliation, Node `/ws` interop, and Windows E2E loopback verified. *(Physical multi-device LAN & Web-browser native hosting limitations noted in Section 2.)* |
| 24 | IP address joining | `verified` | `NetworkDefaults.splitHostAndPort` / `withNativeLanPort`, manual IP:port inputs in `MultiplayerLobbyScreen`, and loopback `127.0.0.1:<port>` host/guest join verified in `protocol_v3_test.dart`, `native_lan_host_and_room_test.dart`, and `app_e2e_test.dart`. |
| 25 | Wi-Fi multiplayer | `implemented but untested` | `LanNetworkInfo` detects `wlan`/`wi-fi` interfaces, `AndroidManifest.xml` grants `CHANGE_WIFI_MULTICAST_STATE` / `ACCESS_WIFI_STATE`, and `udp_discovery_io.dart` + `NativeLanHostServer` handle local Wi-Fi sockets; live two-device Wi-Fi router play could not be run on this single Windows host. |
| 26 | Mobile hotspot multiplayer | `implemented but untested` | `LanNetworkInfo` classifies hotspot subnets (`192.168.43.*`, `192.168.137.*`, `172.20.10.*`), sorts hotspot adapters first, and falls back to manual IP:port when AP isolation blocks UDP broadcast; real phone-hosted hotspot multi-device play has not been tested on physical hardware. |
| 27 | Online multiplayer | `partially implemented` | Intentionally replaces legacy browser-only **PeerJS (WebRTC)** with enforced TLS `wss://` WebSocket relay (`WsRelayRoomTransport`) compatible with `lutangai/server/index.mjs` `/ws`. Verified locally against live Node.js `/ws` in `authoritative_sync_and_node_interop_test.dart` & `cross_language_parity_test.dart`; PeerJS-only P2P guests are incompatible and live internet `wss://` deployment is untested. |
| 28 | Offline support | `verified` | All character atlases, portraits, maps, UI images, 27 `.wav` audio files, and 11 `.ttf` fonts are bundled in `assets/`; zero HTTP/analytics/auth dependencies. Verified in `offline_operation_test.dart` with `IOOverrides` blocking all sockets and Windows offline Flame E2E. |
| 29 | Mobile controls | `verified` | Pointer-down tap-to-flip, scaled thumb-sized `FLIP` / `SPRINT` / `SKILL` / `PAUSE` / collapsible `EMOTE` controls, left-handed mirror, `InputGate` (50 ms dedupe, 110 ms flip buffer), `BackNavigation`, `LandscapeGuard`, `SystemUi`, and `wakelock_plus` verified in 41 automated tests + Windows E2E. *(Physical phone touch ergonomics, haptics, notch cutout, and Android back gesture are `blocked` on Windows; see Section 2.)* |
| 30 | Local data persistence | `verified` | `StorageService` (`shared_preferences`) persists nickname, character, outfits, settings, keybinds, records, local leaderboards, ghosts, daily streak/best, tutorial status, and 13 achievements with corrupt JSON fallback and lifecycle flush; verified across cold restarts in `local_persistence_test.dart` and Windows disk reload in `app_e2e_test.dart`. |

---

## 2. Platform Builds, Startup Checks & Hardware Validation Matrix

| Target / Environment Check | Classification | Details & Evidence |
| --- | --- | --- |
| Windows Desktop (`windows-x64`) | `verified` | `flutter build windows --debug --no-pub` builds cleanly; `build\windows\x64\runner\Debug\lutangai.exe` stays alive on launch (`WINDOWS_STARTUP_ALIVE=True`); `integration_test/app_e2e_test.dart -d windows` passes `2/2` end-to-end tests with live Flame canvas. |
| Flutter Web (`web-javascript` / Chromium) | `verified` | `flutter build web --no-pub` passes (`Wasm dry run succeeded`); served `build\web` over HTTP and booted `http://127.0.0.1:49191/` in headless Chromium (`flutter-view` + shadow canvas `1104×743`), rendering Splash -> Loading -> Title with all 8 runners. *(Note: Web builds join LAN/Online via `WebSocketChannel` and cannot host a native `dart:io` LAN server.)* |
| Android Debug APK (`assembleDebug`) | `verified` | `flutter build apk --debug --no-pub` compiles Kotlin `MainActivity`, AndroidManifest permissions, `network_security_config.xml`, and `wakelock_plus` into `build\app\outputs\flutter-apk\app-debug.apk`. |
| Android Emulator / Physical Android Hardware | `blocked` | No physical Android phone/tablet connected in this environment (physical touchscreen latency, multi-touch, vibration haptics, `shortEdges` notch cutout, hardware/gesture back, and real OS sleep/resume are untested; emulator `Medium_Phone_API_36.0` / `Pixel_7` not launched during 5B.8). |
| iOS Build & iPhone/iPad Device | `blocked` | `ios/` Runner, `Info.plist` local-network keys, LaunchScreen, and AppIcons are configured, but compiling, signing, and running iOS requires macOS + Xcode. |
| Physical Multi-Device LAN / Wi-Fi / Hotspot | `blocked` | Only one Windows machine is available; real cross-device Wi-Fi router multicast, mobile hotspot AP isolation, and Windows/Android firewall prompts across two physical devices require a second device. |
| Live Public `wss://` Production Relay | `implemented but untested` | Local Node.js `/ws` relay interop is `verified`, while connecting to a public TLS-terminated internet `wss://` endpoint has not been exercised against an external server. |

---

## 3. Detailed Subsystem Parity Reference

### Visual Assets, Audio & Typography
- **8 Character Sprite Atlases & Portraits:** `verified` (`assets/images/characters/*/atlas.webp`, `portrait.webp`).
- **Sprite Animation & Pivot Metadata:** `verified` (`CharacterAtlasMeta`, `frameSize=128`, `pivot=(70,125)`, 10 `ANIMS`).
- **6 Map Backdrops & Menu Backdrop:** `verified` (`assets/images/maps/*.jpg`).
- **Logo, UI Icons & Launchers:** `verified` (`LutangaiLogo`, `assets/images/ui/*`, platform icons).
- **Offline Fonts (`Barlow Condensed`, `Inter`, `JetBrains Mono`):** `verified` (11 `.ttf` assets bundled).
- **24 SFX Cues & 3 BPM Music Loops:** `verified` (`assets/audio/{sfx,music}/*.wav` + `AudioService` hardened against uninitialized plugin disposal).
- **Cosmetic Outfits (`Classic`..`Champion`):** `verified` (`LutangaiColorFilters`).

### UI Screens, Engine, AI & Protocol
- **All 27 Native Flutter Screens & Drawers:** `verified` (`Splash`..`Credits`, `Phase5B1ShellScreen` debug shell, responsive layout tests at smartphone/tablet/desktop).
- **Deterministic 32-bit FNV-1a & Mulberry32 PRNG + Seed Deduplication:** `verified` (`rng.dart` cross-verified with live TS).
- **Fixed 60 Hz Physics, Procedural Builder, BFS Validator & `AuthoritativeLevelGeometry`:** `verified` (live TS parity across 22 level runs + 4 physics courses).
- **Predictive AI (`rollout`, `ThinkBudget`, 10-state FSM, stuck recovery):** `verified` (live TS parity across 4 difficulties × 8 racers).
- **Protocol v3, `InputGuard`, Clock Sync & `RoomController` (2–8 racers, 20s grace, token reconnect, rematch):** `verified` (live TS `parseMsg` parity + live Node `/ws` relay test).
