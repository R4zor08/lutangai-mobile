# LUTANGAI — Phase Status

# Finish-line freeze fix (2026-12-05)

**Root causes:** Photo-finish throttled sim to 0.28× near the line; BGM `setPlaybackRate` enqueued every frame; finished racers coasted past finish and pulled chunk generation.

**Fix:** Photo FX is visual-only (no sim slow); audio rate updates only on change; finishers pin at the line; leadX ignores finished; local finish → spectate remaining; Results only when race.over. TS RaceView/race.ts aligned.

**Verified:** analyze clean; lives/finish unit test PASS (rival-first then local 2nd).  
APK/web rebuilt under `build\app\outputs\flutter-apk\app-release.apk` and `build\web\`.

---

# Lives / finish lifecycle hotfix (2026-12-05)

**Status:** COMPLETE (workstation-verified).

### Root causes fixed
- Respawn protect ignored **falls** (and traps) → one wipeout could chain-kill lives while HUD lagged.
- Offline finish called `race.end()` after celebrate → rivals froze / stuttered when others finished first.
- Finished racers kept running physics; finish SFX could fire more than once.

### Fixes
- Protect = full invulnerability (spikes + falls + traps), 1.6s i-frames; KO only when lives hit 0; lives HUD shows 0 when eliminated.
- Brief KNOCKED OUT → Spectator; Results only when `race.over`.
- Finished racers coast ≤0.45s then freeze; no early `race.end()` on local finish.
- Mobile menu spacing tightened (web unchanged). TS `race.ts` / `physics.ts` aligned.

### Artifacts
- APK: `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk` (58.1 MB)
- Web: `C:\Users\Admin\System Apps\lutangai_flutter\build\web\`

---

# Spectator Mode + Mobile↔Web menu parity (2026-12-05)

**Status:** COMPLETE for workstation-verified deliverables.

### Implemented
- **Spectator after KO:** Eliminated locals no longer open Final Standings while rivals race. Stay in Spectator (PREV/NEXT, nickname/character/place/lives/status); Results only when `race.over`. Finish-line celebrate→Results retained for finishers only. Live Field panel (not Final Standings) while racing.
- **Mobile menu = web:** Single yellow selection highlight; Race submenu uses Points Cup + web copy; scrollable rail (no clip under Daily Run); live Flame `MenuRaceDemo` background (low quality, disposed on leave). Web/desktop menu unchanged.
- **Perf:** 8-racer Expert sim mean 0.259 ms (≪ 16.67); Endless endurance + LAN bandwidth benchmarks green. Physical-device FPS not measured.

### Artifacts
- APK: `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk` (58.1 MB)
- Web: `C:\Users\Admin\System Apps\lutangai_flutter\build\web\`

### Tests
`flutter test` **199/203** — 4 intentional TS golden fails (`deaths >= 3` vs TS `deaths > LIVES`). See `TEST_RESULTS.md`.

---

# Post–Phase 11 polish — Finish visibility, lives, sprites, mobile menu (2026-12-05)

**Status:** **COMPLETE for workstation-verified deliverables.**  
**Preserved:** Phases 1–11 features and assets.

### Implemented
- **Finish line:** Fixed Flame world-space culling bug (finish was never drawn on fill-screen camera). Image-1 style floor–ceiling checkered column + yellow FINISH + base flags. Not Endless.
- **RESPAWN:** Centered angular arcade banner (CHECKPOINT style), red, live countdown; removed top-right chip clash with Pause.
- **3 lives:** Third death permanently eliminates (`deaths >= 3`); auto spectator follow; tutorial/practice unlimited respawns preserved.
- **Sprites:** `FilterQuality.none` + no AA on Flame and UI runners for sharp mobile chibi atlases.
- **Mobile menu only:** Web-like left rail + preview stage (Race Again / Race / Multiplayer / Endless / Leaderboards / Credits / Daily / Settings / Change runner). Web/desktop menu unchanged.
- **Results:** Prior celebrate → Results flow retained.

### Validation
| Check | Result |
| --- | --- |
| flutter analyze | PASS |
| Targeted + full tests | See TEST_RESULTS.md |
| APK | `build/app/outputs/flutter-apk/app-release.apk` |

---

# Phase 11 — Final UI/UX, Finish Line, Results Flow, Release Validation

**Status:** **COMPLETE for deliverables executable on this Windows workstation.**  
**Date:** December 5, 2026  
**Version:** LUTANGAI v1.0.0 (`1.0.0+1`)  
**Preserved:** Phases 1–10 gameplay, modes, assets, LAN/online multiplayer.  
**Documents:** `FINAL_ACCEPTANCE_REPORT.md`, `TEST_RESULTS.md`, `PERFORMANCE_REPORT.md`, `CHANGELOG.md`.

### Implemented
- **Main menu:** Primary Race + Online/LAN CTAs; larger animated runner preview; accent Change Runner button; web Fullscreen chip + Settings toggle.
- **HUD:** Map/mode/difficulty above Race Status (centered); lives top-left; Live Race Leaderboard under lives; fixed-size Pause top-right; progress bottom; controls BR; tabular fixed slots kill jitter.
- **Tutorial:** Compact top strip (Info expand); 12 lessons preserved; no corridor obstruction.
- **Finish line:** Full floor–ceiling checkered gate + FINISH sign + flags; dynamic `viewW` cull; racing maps only (not Endless); runout chunks retained.
- **Results flow:** ~1.8s (offline) / ~2.2s (online) celebrate → Results; provisional standings while rivals race; unfinished show `Racing`.
- **Fullscreen:** Prior fill-screen Flame viewport retained; browser fullscreen wired for web.

### Validation (executed)
| Check | Result |
| --- | --- |
| flutter analyze | PASS |
| flutter test | 203 / 203 PASS |
| Android release APK | Built (58.1 MB) |
| Android App Bundle | Built (56.0 MB) |
| Web release | Built (`build/web`, ~45.0 MB) |
| Windows release | Built (`build/windows/x64/runner/Release/lutangai.exe`) |

### Verified build outputs
| Artifact | Path |
| --- | --- |
| Android universal release APK | `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk` |
| Android App Bundle | `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\bundle\release\app-release.aab` |
| Web release | `C:\Users\Admin\System Apps\lutangai_flutter\build\web\` |
| Windows release | `C:\Users\Admin\System Apps\lutangai_flutter\build\windows\x64\runner\Release\lutangai.exe` |

### Remaining limitations
- Physical-device FPS / thermals / battery not re-measured.
- Two-device RF Wi-Fi/hotspot LAN not re-run on hardware.
- iOS not built (needs macOS).
- No claim of years of uninterrupted operation.

---

# Phase 10 — Final UI/UX and Performance Enhancement

**Status:** **COMPLETE for deliverables executable on this Windows workstation.**  
**Date:** December 5, 2026  
**Preserved:** Phases 1–9 gameplay, modes, assets, LAN/online multiplayer.

### Implemented
- **UI/UX:** Race setup SegmentedBar (Cup visible on compact); 2-line map names; scrollable character preview; stacked leaderboard filters; full-height settings drawer; tappable LAN IP chips.
- **Fullscreen:** Flame camera fills device aspect (world height 360, width expands); handheld SafeArea trimmed; track draw uses dynamic view width.
- **Tutorial:** Compact anchored lesson card; tap-first lesson copy; stable control press feedback.
- **Controls:** Handheld FLIP shows TAP (not SPACE); title/start hide desktop keyboard hints on mobile.
- **LAN:** Prefer Wi-Fi/hotspot IPs; demote cellular; auto-fill preferred address.
- **Stability:** Phase 9 bounds retained (queues, SFX, particles, Endless origin compaction).

### Validation (executed)
| Check | Result |
| --- | --- |
| flutter analyze | PASS |
| flutter test | 203 / 203 PASS |
| integration_test/app_e2e_test.dart -d windows | 2 / 2 PASS |
| Android release APK | Built (58.1 MB) |
| Web + Windows release | Built |

### APK path
C:\\Users\\Admin\\System Apps\\lutangai_flutter\\build\\app\\outputs\\flutter-apk\\app-release.apk

### Remaining limitations
- Physical-device FPS/thermals/battery not re-measured this session.
- Two-device RF Wi-Fi/hotspot LAN not re-run on hardware.
- Ultra-wide fill shows slightly more track ahead (fullscreen tradeoff).
- No claim of years of uninterrupted operation.

---

# Phase 9 — Completion and Performance Validation

**Status:** **COMPLETE for all deliverables executable on this Windows workstation.**  
**Date:** December 5, 2026  
**Version:** LUTANGAI v1.0.0 (1.0.0+1)  
**Documents:** PERFORMANCE_REPORT.md, TEST_RESULTS.md, VISUAL_PARITY_REPORT.md, CHANGELOG.md.  
**Original React/TypeScript repo** was not modified.

### Done and verified
- **Visual consistency:** Non-menu screens share NonMenuLayout tokens with the web reference; main menu remains the only intentionally platform-different surface. Shared HUD, Race Progress Tracker, countdown, results, characters, maps, and Flame race presentation preserved; only responsive scaling + mobile input controls differ.
- **Performance:** Re-ran headless profiling (flutter test). 8-racer Expert sim mean **0.146 ms**, p95 **0.314 ms**, p99 **1.163 ms** (budget 16.67 ms). TrackPictureCache cached path mean **1.809 ms** (uncached **16.097 ms**). Solo + multiplayer LAN bandwidth re-measured (2P **28.2 KB/s**, 8P **739.4 KB/s**).
- **Long-term stability:** Offline Endless **world-origin compaction** (compactEndlessOrigin) after recycled prefixes; worldShiftX / worldChunkOffset keep speed & distance continuous; picture cache invalidates via originEpoch. Bounded network queues, audio SFX pool, particle pool, and chunk recycle retained. Pause-aware wakelock reduces battery heat offline. Quality auto-drop reacts to sustained <30 FPS / heavy frames (thermal pressure).
- **Multiplayer:** IP/LAN Wi-Fi & hotspot paths preserved (internet-free). Host-authoritative sync, interpolation/prediction/reconciliation unchanged. Queue caps prevent indefinite buffer growth; disconnect cleanup retained.
- **Validation executed:** flutter analyze PASS; flutter test **202 / 202** PASS; integration_test/app_e2e_test.dart -d windows **2 / 2** PASS. lan_cleartext_probe_test not re-run (no Android emulator attached this session).
- **Builds:** Android release APK, Flutter Web, Windows Release rebuilt and verified on disk.

### Verified build outputs
| Artifact | Path | Size |
| --- | --- | --- |
| Android universal release APK | C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk | 58.1 MB |
| Web release | build\web\ | ~45.0 MB |
| Windows release | build\windows\x64\runner\Release\lutangai.exe (+ runtime) | built |

### Design stance (stability)
Resource use is **bounded** (chunks, pictures, queues, SFX, particles). Numerical state is **rebased** in offline Endless so coordinates stay near the origin. Recovery paths exist for pause, reconnect, and quality drop. **No claim of years of uninterrupted operation** is made.

### Not verified / open
- Physical mid-range / low-end phone FPS (60 / 30 targets), real thermals, battery drain curves.
- Two-device Wi-Fi / hotspot LAN on hardware; Android emulator cleartext probe this session.
- iOS (needs macOS + Xcode).

---

# Phase 8 — Deployment and Official Release (`LUTANGAI v1.0.0`)

**Status:** **COMPLETE for all deliverables executable on this Windows workstation.**  
**Date:** December 4, 2026  
**Version:** `LUTANGAI v1.0.0` (`pubspec.yaml` `1.0.0+1`, `GameConstants.gameVersion = 'v1.0.0'`)  
**Documents:** `USER_MANUAL.md`, `INSTALLATION_GUIDE.md`, `DEPLOYMENT_GUIDE.md`, `RELEASE_NOTES.md`, `TROUBLESHOOTING.md`.  
**Original React/TypeScript repo** (`c:\Users\Admin\System Apps\lutangai`) was never modified (`git status --short` empty).

### Done and verified
- **Pre-release gate:** Verified `dart analyze` (`No issues found!`), `server/` Node tests (`3 / 3`), full Flutter suite (`197 / 197`), and Windows integration E2E (`2 / 2`) **before** incrementing `GameConstants.gameVersion` to `'v1.0.0'`.
- **Android release (`com.lutangai.game`):** Built signed universal APK (`58.08 MB`), split-ABI APKs (`arm64-v8a` `22.50 MB`, `armeabi-v7a` `20.18 MB`, `x86_64` `23.98 MB`), and Play Store AAB (`55.88 MB`). Verified APK v2 signatures (`CN=LUTANGAI`, RSA 2048) via `apksigner` and AAB signature via `jarsigner`. Signing keys remain protected and git-ignored (`android/.gitignore`).
- **Windows release:** Built Windows x64 Release (`lutangai.exe` + runtime DLLs + `data/`, `33.61 MB`), packaged `release/windows/LUTANGAI-v1.0.0-windows-x64-portable.zip`, extracted ZIP to isolated temp directory and verified live standalone launch (`LUTANGAI`), and added Inno Setup script `deploy/windows/lutangai.iss`.
- **Web release:** Compiled `build/web/` (`44.93 MB`, 109 files, Wasm dry-run clean), added SPA fallback routing, invite link sharing/parsing (`?room=CODE&net=online`), and HTTPS same-origin `wss://` auto-configuration; verified live Chromium launch, Flame canvas gameplay, WebSocket `/ws` connection, and SPA route loading.
- **Production Multiplayer & Web Server (`server/` + `deploy/`):** Implemented standalone `server/index.mjs` + `server/rooms.mjs` with Protocol v3 `/ws`, 25s grace reconnect, `GET /health` & `GET /healthz`, `GET /metrics` Prometheus counters, structured JSON/text logging & log file output, native TLS `--ssl-key`/`--ssl-cert` (`https://` + `wss://`), plus `deploy/` configs (`Dockerfile`, `Dockerfile.relay`, `Caddyfile`, `nginx.conf`, `firebase.json`, `vercel.json`, `fly.toml`, `render.yaml`, `lutangai-server.service`). Native IP-based LAN hosting (`8080`) remains 100% independent of online services.
- **Post-bump verification (`v1.0.0`):** Re-ran `dart analyze` (`0` issues), `npm --prefix server test` (`3 / 3` incl. HTTPS+WSS TLS), `flutter test --no-pub -j 1` (`197 / 197`), `integration_test/app_e2e_test.dart -d windows` (`2 / 2`), and staged verified outputs + checksums in `release/SHA256SUMS.txt`.

### Unsupported / Requires External Infrastructure or Hardware
- **iOS / iPadOS** (requires macOS + Xcode; see `IOS_BUILD.md`).
- **Windows `.exe` Installer compilation** (`iscc` / `makensis` not installed; portable `.zip` built & verified, `.iss` provided).
- **Public cloud URL** (verified locally on `127.0.0.1` over HTTP/HTTPS/WSS; requires user domain/cloud account via `deploy/`).
- **Physical mobile device & 2-device RF LAN verification** (requires real phones/tablets).

---

# Phase 7 — Quality Assurance and Performance Optimization

**Status:** **COMPLETE for everything executable on this Windows host + Android 16 emulator.** Physical-device, iOS, real-network and public-relay gates remain open.  
**Date:** December 4, 2026  
**Documents:** `TEST_PLAN.md`, `TEST_RESULTS.md`, `BUG_REPORT.md`, `PERFORMANCE_REPORT.md`, `DEVICE_COMPATIBILITY.md`, `RELEASE_CHECKLIST.md`.  
**Original React/TypeScript repo** was not modified (`git status --short` empty).

### Done and verified
- `dart analyze`: no issues. `flutter test --no-pub -j 1`: `194 / 194` pass. Windows E2E `2 / 2`.
- Fixed 6 defects (camera tracking, countdown tracker, audio race, Endless test, Node test timeouts, Android release registrant); the camera one is guarded by a new regression test.
- Windows release, Web release, Android universal/per-ABI APKs and AAB all built after the fixes; APK signature verified.
- Android emulator run and cleartext `ws://` probe pass.
- Performance measured and documented (8-racer sim mean 0.15 to 0.31 ms/frame; track cache about 10x; Endless 1,006 chunks with bounded memory; 8P LAN about 739 KB/s).

### Not verified / open
- Physical Android phones/tablets (touch, performance, audio, haptics, cutouts, thermals), Android 7 to 11, 32-bit ARM.
- iOS (needs macOS + Xcode).
- Two-device Wi-Fi / hotspot LAN and public `wss://` relay.
- Keystore backup and Play Store steps (owner actions).

---

# Phase 6 — Native Android Application and APK Compilation

**Status:** **COMPLETE on the Windows host + Android 16 emulator.** Physical-device, iOS and multi-device gates remain open (see below).  
**Date:** December 4, 2026  
**Details:** `ANDROID_BUILD.md` (config, artifacts, install steps, device-test checklist), `IOS_BUILD.md` (iOS requirements, not built).  
**Original React/TypeScript repo** `c:\Users\Admin\System Apps\lutangai` was not modified.

### Done and verified
- Environment (`flutter doctor -v`) clean: Flutter 3.47.8, Android SDK 36, JDK 23, Gradle 9.3.1, AGP 9.1.0.
- Application ID changed to `com.lutangai.game` (Gradle namespace, `MainActivity` package moved, iOS bundle id aligned). App name `LUTANGAI`, version `1.0.0+1`.
- Original icon as an Android adaptive icon; native splash for Android 12+ and legacy; landscape lock; immersive fullscreen; network permissions; optional `uses-feature` entries; assets bundled.
- `flutter pub get` PASS, `flutter analyze` PASS (`No issues found!`), `flutter test` PASS (`185 / 185`, clean run), `flutter build apk --debug` PASS.
- Debug APK installed and run on the Android 16 emulator: title screen, tutorial race, HUD, landscape, immersive; no Flutter exceptions.
- Release signing: new keystore + `key.properties`, wired into `build.gradle.kts` (falls back to the debug key with a warning if absent).
- `flutter build apk --release` (57.8 MB), `--split-per-abi` (arm64 22.4 MB, armv7 20.1 MB, x86_64 23.9 MB) and `flutter build appbundle --release` (55.8 MB) PASS; APK signature verified with `apksigner`; AAB signed with the LUTANGAI key.
- Release APK installed and run on the emulator: gameplay and touch input worked, 60 s soak with no crash.
- Cleartext LAN `ws://` from Android to a non-localhost host verified by `integration_test/lan_cleartext_probe_test.dart` against `tool/ws_echo_server.dart` (via `10.0.2.2`).
- `flutter build windows --release` PASS (release exe launches) and `flutter build web --release` PASS.

### Not verified / open
- **Physical Android device:** touch ergonomics, performance, audio, haptics, cutout and gesture back, wakelock, pause/resume, Android 7-11 splash path.
- **Real two-device Wi-Fi / hotspot LAN play** and UDP discovery on a real network.
- **Public `wss://` relay** end to end.
- **iOS:** not built (needs macOS + Xcode). See `IOS_BUILD.md`.
- **Play Store:** nothing uploaded. Keystore must be backed up.
- **Web build:** only compiled in Phase 6; its browser boot was verified in 5B.8.
- **Emulator caveat:** this host's emulator crashed several times (`system_server` / `qemu`); app logs showed no app crash. Test timing on the emulator is not representative.
- **Test flake under load:** `Node.js server/index.mjs /ws interoperability` test timed out once at 30 s while the CPU was saturated; passes alone (about 9 s) and in the clean full run.

Phase 7 has not been started.

---

# Phase 5B.8 Status Report (Flutter Migration Validation)

**Phase:** 5B.8 — Flutter Migration Validation  
**Status:** **COMPLETE** (superseded as the current phase by Phase 6 above; the gates in Section 4 still apply)  
**Date:** December 4, 2026  
**Original React/TypeScript Repo (Preserved Untouched):** `c:\Users\Admin\System Apps\lutangai` (`git status --short` is empty)  
**Flutter + Flame Project:** `c:\Users\Admin\System Apps\lutangai_flutter`

---

## 1. Validation Summary

Phase 5B.8 audited the complete Flutter and Flame implementation in `lutangai_flutter` against the original React/TypeScript game in `lutangai`, created live TypeScript↔Dart cross-language parity tests and Windows desktop integration tests, resolved all discovered migration and runtime lifecycle defects, verified platform builds (`web`, `windows`, `apk`) and desktop/browser startups, and classified all 30 features and platform targets in `FEATURE_PARITY.md`.

### Key Verified Outcomes
- `flutter pub get`: **PASS**
- `flutter analyze`: **PASS** (`No issues found!`)
- `flutter test --no-pub --reporter expanded`: **PASS** (`185 / 185` passing across all 22 test files, including live Node/TS parity for procedural generation across all 6 maps × 4 tiers, physics, AI across all 4 difficulties × 8 racers, and Protocol v3 + live `/ws` relay)
- `flutter test --no-pub integration_test/app_e2e_test.dart -d windows`: **PASS** (`2 / 2` end-to-end tests passing with live Flame canvas, mobile `FLIP` touch, disk persistence, and loopback LAN host/join)
- Platform Builds & Startup Checks:
  - `flutter build web --no-pub` + live Chromium HTTP boot of `build\web` (`FLUTTER-VIEW` `1104×743`, all 8 runners rendered): **PASS**
  - `flutter build windows --debug --no-pub` + `lutangai.exe` launch check (`WINDOWS_STARTUP_ALIVE=True`): **PASS**
  - `flutter build apk --debug --no-pub` (`app-debug.apk` built cleanly): **PASS**

---

## 2. Migration & Runtime Defects Resolved in Phase 5B.8

1. **Practice Setup:** Restored `Spikes` (`Deadly` / `Harmless`) and aligned `Practice speed` options (`60%` / `80%` / `Full`) with React (`lib/screens/race_setup_screen.dart`).
2. **Results & Tutorial Flow:** Added Tutorial lesson goals summary (`done`, `total`, `missed`) to `RaceSessionState` & `ResultsScreen`, fixed `"Change setup"` routing per mode, fixed Endless rules on Quick Re-race (`MainMenuScreen._startLast`), and ensured first-run Tutorial quit marks `'first-run'` seen (`lib/providers/app_providers.dart`, `lib/screens/results_screen.dart`, `lib/screens/main_menu_screen.dart`, `lib/screens/race_screen.dart`).
3. **Race HUD & Lifecycle Crashes:** Added live `hintTitle` / `hintText` HUD banner, hid `SEE RESULTS` for online spectators, switched `_RaceScreenState` to `TickerProviderStateMixin`, guarded `LutangaiRaceGame.update` + `RaceProgressBar._handleLiveTick` against Flame `LayoutBuilder` build-phase callbacks, added transition-scoped keys in `LutangaiShell`, and hardened `AudioService.dispose()` against uninitialized `flame_audio` channels in headless environments.
4. **Multiplayer Lobby Parity:** Restored `Skills` (`Orbs on` / `Clean racing`) and `AI Skill` (`Easy`..`Expert`) in Host and live Lobby controls, and hid `Length` in Endless (`lib/screens/multiplayer_lobby_screen.dart`).

---

## 3. Feature Parity Classification Summary (See `FEATURE_PARITY.md`)

- **`verified` (27 of 30):** Eight original characters, Character animations, Six maps, Automatic running, Gravity switching, Floor and ceiling collisions, Four AI difficulty levels, One to seven AI opponents, Classic Gravity Race, Arcade Race, Practice, Solo, Endless, Tournament, Ghost Racing, Daily Challenges, Tutorial, Race countdown, Race Progress Tracker, Live rankings, Checkpoints, Respawning, LAN multiplayer *(loopback + Node `/ws` interop)*, IP address joining *(loopback)*, Offline support, Mobile controls *(automated + Windows E2E)*, Local data persistence.
- **`implemented but untested` (2 of 30):** Wi-Fi multiplayer *(needs two physical devices on real Wi-Fi)*, Mobile hotspot multiplayer *(needs physical mobile hotspot + client device)*.
- **`partially implemented` (1 of 30):** Online multiplayer *(intentionally replaces legacy browser PeerJS/WebRTC with enforced TLS `wss://` Node `/ws` relay; verified against local `server/index.mjs` `/ws`, untested against public internet `wss://`)*.
- **`missing` (0 of 30):** None.
- **`failed validation` (0 of 30):** None.

---

## 4. Blocking / Unverified Gates Before Phase 6

Do **not** delete `c:\Users\Admin\System Apps\lutangai` or treat Phase 6 as cleared until physical-hardware verification covers:
1. **Physical Android / iOS Device Checks (`blocked` on Windows host):** Touch ergonomics, latency, multi-touch, vibration haptics, notch/cutout rendering, Android hardware/gesture back, wakelock on hardware, and OS pause/background recovery.
2. **iOS Compilation & Signing (`blocked`):** Requires macOS + Xcode.
3. **Real Multi-Device LAN / Wi-Fi / Hotspot Testing (`implemented but untested` / `blocked`):** Two physical devices testing UDP discovery (`:41234`), manual IP:port join (`:8080` / `:9000`), firewall rules, and hotspot AP isolation.
4. **Public `wss://` Relay End-to-End Test (`implemented but untested`):** Joining/racing over a live public TLS-terminated Node.js `/ws` host.
