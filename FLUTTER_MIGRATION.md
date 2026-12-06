# LUTANGAI — Flutter & Flame Migration Guide

**Reference React/TypeScript Backup:** `c:\Users\Admin\System Apps\lutangai` (Git tag `phase-5a-pre-flutter-checkpoint`, preserved untouched; `git status --short` clean)  
**Flutter & Flame Project:** `c:\Users\Admin\System Apps\lutangai_flutter`  
**Current Phase:** Phase 6 — Native Android Application and APK Compilation (Complete on Windows Host and Android emulator; Physical Device / iOS / 2-Device Network Checks Pending Hardware). Phase 5B.8 validation details below remain accurate.

---

## 1. Migration Principles

1. **Genuine Flutter + Flame Implementation:** Zero WebView wrappers or embedded browser views. UI screens use native Flutter widgets + Riverpod state management; gameplay uses Flame (`FlameGame`, `SpriteAnimationComponent`, camera, particles, custom `Canvas` painting) and `flame_audio`.
2. **Preserve Original Reference & Server:** The React/TypeScript codebase in `c:\Users\Admin\System Apps\lutangai` remains untouched as the authoritative behavioral reference, regression baseline, and self-hosted `/ws` relay server (`server/index.mjs`, `server/rooms.mjs`).
3. **Bit-for-Bit Asset & Determinism Fidelity:** All official character atlases (`1152×128`), portraits (`128×128`), map backdrops (`1584×672`), menu backdrop (`1376×768`), sprite pivots/animations, color tokens, and 32-bit FNV-1a / Mulberry32 PRNG arithmetic match the React specification, validated directly against live TypeScript module execution in `test/parity/cross_language_parity_test.dart`.

---

## 2. Phase 5B Roadmap

| Sub-phase | Scope | Status |
| --- | --- | --- |
| **5B.1** | Environment setup, separate Flutter project (`android`, `windows`, `web`, `ios`), dependencies, complete asset migration & `pubspec.yaml`, modular architecture folders, documentation, static analysis, tests, and startup checks | **Completed** |
| **5B.2** | Full Flutter UI/UX & navigation conversion: all 27 screens, custom painters, Riverpod state & `SharedPreferences` persistence | **Completed** |
| **5B.3** | Pure Dart deterministic engine + live Flame simulation: `physics.dart`, `level.dart`, `race_engine.dart`, `race_controller.dart`, and full 60 Hz Flame renderer (`LutangaiRaceGame`, `RunnerWorldComponent`, `TrackRenderer`, `ParticlePool`) | **Completed** |
| **5B.4 (AI)** | Artificial Intelligence Migration: 10-state `AIState` FSM, `rollout()` look-ahead & moving obstacle avoidance, reaction delays & difficulty mistakes (`Easy`–`Expert`), 1–7 fair opponents, checkpoint stuck recovery, zero-allocation 8-racer optimization + TS parity verification | **Completed** |
| **5B.5 (Maps & Tracker)** | Procedural Maps & Race Progress Tracker: unsigned `>>>` PRNG & `generateMatchSeed`, all 6 maps + cross-language TS parity golden tests, `AuthoritativeLevelGeometry` JSON fallback, 60 Hz `LiveTick` stream (no simulated progress), interpolated `RaceProgressBar`, and animated `LiveRaceTracker` | **Completed** |
| **5B.6 (LAN & Online Net)** | Native `dart:io` WebSocket LAN host (`:8080` + alt port fallback), reachable IPv4 detection, optional UDP room discovery (`:41234`), Protocol v3 + `InputGuard` + clock sync, `RoomController` (2–8 racers, 20s grace, token reconnection, rematch), authoritative simulation + prediction/reconciliation/interpolation + `GeometryMsg` fallback, secure `wss://` reuse of Node.js `/ws` backend, platform security configs, and automated/Node interop tests | **Completed** |
| **5B.7 (Offline & Mobile)** | Verified fully offline Solo/Practice/Endless/Tutorial/Cup + LAN play (no network dependency, all assets bundled), mobile controls (pointer-down tap-to-flip, responsive thumb-sized FLIP/SPRINT/SKILL + pause buttons, left-handed layout, collapsible emotes), `InputGate` dedupe + flip buffering, Android back-button registry, immersive landscape + safe-area + display-cutout, wakelock during races, lifecycle policy, hardened local persistence + 13 achievements | **Completed** |
| **5B.8 (Validation & Parity)** | Full React/TS vs. Flutter/Flame audit across all 30 features, live Node/TS cross-language parity tests (`level.ts`, `physics.ts`, `protocol.ts`, live `/ws` relay), Windows Flame end-to-end integration test, Web/Windows/APK builds & startup checks, defect fixes (Section 3), and formal classification matrix | **Completed** |

---

## 3. Defects Discovered & Fixed During Phase 5B.8 Validation

1. **Practice Setup Missing `Spikes` Toggle & Speed Options (`lib/screens/race_setup_screen.dart`):**
   - Added `Spikes` (`Deadly` / `Harmless`) `SegmentedBar<bool>` wired to `cfg.copyWith(invincible: v)`.
   - Aligned `Practice speed` options with React 1:1 (`60%` / `80%` / `Full`) and refined `_startRace` `useGhost` to `hasGhost && _ghostOn`.
2. **Results Routing, Tutorial Lessons Summary & First-Run Welcome Notice (`lib/providers/app_providers.dart`, `lib/screens/results_screen.dart`, `lib/screens/main_menu_screen.dart`):**
   - Added `lessons` (`done`, `total`, `missed`) and `showWelcomeOnMenu` to `RaceSessionState`, preserved in `recordRaceSummary` and cleared on new race start.
   - `ResultsScreen` now displays `"X of Y lesson goals done"` and `"Worth another go: ..."` for Tutorial finishes, and `"Change setup"` routes accurately by mode (`Practice` -> `practiceSetup`, `Endless` -> `endlessSetup`, else `soloSetup`).
   - Updated `MainMenuScreen._startLast` to assign `RuleSet.elimination` for `GameMode.endless` and updated `_WelcomeNotice` copy when `tutorialDone` is set.
3. **Race HUD Hints, Online Spectator, Ticker Assertion & Tutorial Quit (`lib/screens/race_screen.dart`):**
   - Rendered `hud.hintTitle` / `hud.hintText` banner during `RacePhase.racing`.
   - Made `_SpectatorControls.onResults` nullable and hid `SEE RESULTS` during online matches.
   - Marked `'first-run'` seen when quitting first-run Tutorial via Pause or Spectator Quit.
   - Replaced `SingleTickerProviderStateMixin` with `TickerProviderStateMixin` on `_RaceScreenState` to eliminate a multi-ticker assertion when `_initController` restarts in headless mode.
4. **Multiplayer Lobby Host Settings Parity (`lib/screens/multiplayer_lobby_screen.dart`):**
   - Added `Skills` (`Orbs on` / `Clean racing` when `style == RaceStyle.arcade`) and `AI Skill` (`Easy`..`Expert` when `bots > 0`) to both Host setup and live Lobby host controls, hid `Length` when `mode == GameMode.endless`, and updated the Lobby subtitle summary.
5. **Flame Build-Phase Crash, Navigation Key Guard & Headless Audio Disposal (`lib/game/lutangai_race_game.dart`, `lib/widgets/race_progress_bar.dart`, `lib/services/audio_service.dart`, `lib/providers/app_providers.dart`, `lib/core/app.dart`):**
   - Guarded `LutangaiRaceGame.update` against advancing `controller.update(dt)` during `SchedulerPhase.persistentCallbacks` (when Flame `GameWidget` invokes `update(0)` synchronously inside `LayoutBuilder`), preventing `setState() or markNeedsBuild() called during build`, and added post-frame deferral in `RaceProgressBar._handleLiveTick`.
   - Added transition-scoped `ValueKey`s (`'${screen.name}-$_transitionSerial'`) in `LutangaiShell` so rapid `A -> B -> A` navigation within 220 ms cannot collide inside `AnimatedSwitcher`.
   - Added `AudioService.dispose()`, registered `ref.onDispose(service.dispose)`, tracked `_bgmTouched` so untouched BGM never lazily initializes `audioplayers`, and attached async `.catchError` handlers via `_ignoreAsync(...)` so missing native audio plugins in headless VM tests never leak unhandled `MissingPluginException`s.

---

## 4. Modular Folder Mapping

Note: Per Dart and `flutter test` conventions, unit/widget/parity suites reside under `test/` and end-to-end integration tests reside under `integration_test/`.

| Flutter Directory | Responsibility | React/TS Reference Source |
| --- | --- | --- |
| `lib/core/` | Material theme tokens, typography, route constants, `BackNavigation`, root `LutangaiApp` | `index.css`, `248Qb35YXFVnUtBMXK6ZF5.prototype/index.tsx` |
| `lib/config/` | `GameConstants` (`640×360`, `1/60` dt, hitbox `12×18`) and `LutangaiAssets` manifest | `src/shared/game/constants.ts`, `src/shared/assets/*` |
| `lib/models/` | Immutable domain models and enums (`GameMode`, `CharacterDef`, `MapDef`, `RaceConfig`, `PlayerProfile`) | Type definitions across `data.ts`, `race.ts`, `protocol.ts`, `profile.ts` |
| `lib/characters/` | 8-runner `CharacterCatalog`, `CharacterAtlasMeta` (`1152×128`, pivot `(70,125)`, `ANIMS`) | `src/shared/assets/characters/index.ts`, `data.ts` |
| `lib/maps/` | All 6 official maps, `TrackTuning` tiers (`Easy`..`Insane`), procedural `level.dart` & validator | `src/shared/game/data.ts`, `src/shared/game/level.ts` |
| `lib/physics/` | Fixed 60 Hz physics (`stepBody`, `doSwitch`, movers, pop-up spikes, flip zones) | `src/shared/game/physics.ts` |
| `lib/ai/` | 4 predictive AI difficulty profiles (`easy`..`expert`), `rollout()`, 10-state FSM, `ThinkBudget` | `src/shared/game/data.ts`, `src/shared/game/ai.ts` |
| `lib/game/` | `RaceEngine`, `RaceController`, `InputGate`, `ParticlePool`, Flame `LutangaiRaceGame` | `src/shared/game/race.ts`, `RaceView.tsx`, `render.ts`, `sprites.ts` |
| `lib/screens/` | All 27 native Flutter screens (`Splash`..`Credits`, Race & Multiplayer shells, `Phase5B1ShellScreen` debug route) | `src/*.frame/index.tsx` |
| `lib/widgets/` | Reusable Flutter widgets & custom painters (`LutangaiLogo`, `RunnerSprite`, `MapThumb`, `DifficultyGraph`, `StartSequenceOverlay`, `RaceProgressBar`, `LiveRaceTracker`, `FinalStandingsWidget`, `LandscapeGuard`, drawers) | `src/shared/ui/*`, frame components |
| `lib/networking/` | `NetworkDefaults` (`:8080` native / `:9000` Node `/ws`), `NativeLanHostServer` (`dart:io`), `LanNetworkInfo`, `udp_discovery` (`:41234`), `protocol.dart` (v3 + `InputGuard`), `RoomTransport`, `RoomController` | `src/shared/net/*`, `server/rooms.mjs` |
| `lib/services/` | `AudioService` (`flame_audio`), `StorageService` (`shared_preferences`), `SpriteAssetCache` | `src/shared/game/audio.ts`, `profile.ts`, `settings.ts` |
| `lib/providers/` | Riverpod `Provider` / `Notifier` bindings (`navigation`, `profile`, `settings`, `raceSession`, `lobby`, `selectedMapId`) | React state / `useSyncExternalStore` hooks |
| `lib/utilities/` | Cross-runtime 32-bit `DeterministicRng`, formatters, `ColorFilter` outfit matrices, `buildDifficultyCurve`, `TutorialLessons` | `src/shared/game/rng.ts`, `src/shared/ui/format.ts`, `sprites.ts`, `tutorial.ts` |
| `test/` | Modular automated test suite (`ai/`, `assets/`, `characters/`, `controls/`, `game/`, `maps/`, `networking/`, `offline/`, `parity/`, `persistence/`, `physics/`, `screens/`, `utilities/`, `widgets/`) | `tests/*` |
| `integration_test/` | End-to-end Windows/device `LutangaiApp` integration tests (`app_e2e_test.dart`) | End-to-end browser verification |

---

## 5. Installed Dependencies (`pubspec.yaml`)

- `flame: ^1.38.2`
- `flame_audio: ^2.12.2`
- `flutter_riverpod: ^3.5.0`
- `shared_preferences: ^2.5.6`
- `wakelock_plus: ^1.8.2`
- `web_socket_channel: ^3.0.3`
- `cupertino_icons: ^1.0.8`
- Dev: `flutter_test`, `integration_test`, `flutter_lints: ^6.0.0`

No unnecessary packages or WebView plugins are installed.

---

## 6. Target Platform Configuration & Network Limitations

- **Android (`android/`):** Package / application ID `com.lutangai.game` (changed from `com.lutangai.lutangai` in Phase 6; see `ANDROID_BUILD.md`), label `LUTANGAI`, `sensorLandscape` orientation lock, `INTERNET` / `ACCESS_NETWORK_STATE` / `ACCESS_WIFI_STATE` / `CHANGE_WIFI_MULTICAST_STATE` / `VIBRATE` permissions, `usesCleartextTraffic="false"` with `res/xml/network_security_config.xml`, `#11151B` launch screen, `shortEdges` display cutout, `enableOnBackInvokedCallback="true"`, custom `ic_launcher.png` mipmaps.
- **Windows (`windows/`):** Window title `LUTANGAI`, custom `app_icon.ico`, `Runner.rc` metadata. Hosting LAN games requires allowing inbound Windows Defender Firewall rules for TCP port `8080` (or configured fallback port) and optional UDP port `41234`.
- **Web (`web/`):** Dark `#11151B` viewport, `manifest.json` (`display: fullscreen`, `orientation: landscape`). Web clients connect via `WebSocketChannel` (`ws://` LAN guest / `wss://` online); browser builds cannot host a native `dart:io` LAN server.
- **iOS (`ios/`):** Prepared Xcode Runner scaffold with `CFBundleDisplayName` = `LUTANGAI`, landscape orientations, `UIStatusBarHidden` = `true`, `NSAllowsLocalNetworking` = `true`, `NSLocalNetworkUsageDescription`, `#11151B` launch storyboard, and AppIcon PNGs. *(Compiling/signing iOS binaries requires macOS + Xcode.)*
- **Hotspot & Wi-Fi Limitations:** Mobile hotspots or enterprise Wi-Fi routers with **client/AP isolation** or UDP broadcast filtering can prevent automatic UDP room discovery (`255.255.255.255`). Manual Host IP & Port entry remains active whenever discovery is blocked; if client isolation prevents direct LAN packets between guests, host on the hotspot-sharing device or use an Online `wss://` Node.js `/ws` relay.
- **Online Protocol Note:** Browser PeerJS (WebRTC) signaling from the legacy TypeScript app is **not** compatible with native Flutter WebSocket clients; online Flutter matches reuse the existing Node.js `/ws` relay (`lutangai/server/index.mjs`) over enforced `wss://`.
