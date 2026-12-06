# LUTANGAI — Changelog

## 1.0.0+1 — Spectator Mode & mobile↔web menu parity (2026-12-05)

### Spectator Mode
- After the third competitive death, local players enter Spectator Mode instead of Final Standings while the race continues.
- PREV / NEXT switches among active human and AI racers; camera follows the spectated runner; HUD/leaderboard/progress stay live.
- Final Standings open only when the race is officially over (`race.over`). Host/AI simulation continues after local KO.
- Practice / Tutorial keep instructional unlimited respawns.

### Mobile menu consistency
- Handheld main menu and Race Mode Selection match web: single yellow selection, Points Cup copy, scrollable rail under Daily Run, live Flame menu demo background.
- Web/desktop menu layout unchanged.

### Validation
- analyze + screen/AI targeted tests green; full suite and release APK/web rebuilt this pass (see TEST_RESULTS.md).

## 1.0.0+1 — Phase 11 final UI/UX & release validation (2026-12-05)

### Main menu
- Race and Online/LAN promoted to primary arcade CTAs.
- Runner preview fills the stage with a larger animated run pose; Change Runner uses accent styling.
- Web: Fullscreen chip on the menu header; Settings graphics switch for browser fullscreen.

### Gameplay HUD & tutorial
- Map/mode/difficulty above a centered Race Status Panel; lives and leaderboard on the left; stable Pause on the right.
- Fixed metric slots + tabular numerals remove Race Status / Pause jitter.
- Tutorial lessons use a compact top strip with expandable Info (12 lessons preserved).

### Finish line & results
- Visible checkered finish gate + FINISH sign across the corridor on all racing maps (not Endless).
- Finish culling uses the fill-screen viewport width so the line is not clipped early.
- Short victory/placement celebrate then automatic Results; online provisional standings while rivals finish.

### Validation
- analyze clean; flutter test 203/203; release APK/AAB/web/Windows rebuilt.

## 1.0.0+1 — Phase 10 UI/UX & performance (2026-12-05)

### UI / UX
- Compact race-setup mode tabs (Cup always visible), map name wrapping, scrollable character preview, leaderboard filter stacking, full-height settings drawer.
- Compact tutorial lesson overlay with stable Next/Prev controls.

### Fullscreen & controls
- Flame viewport fills landscape aspect (height locked at 360).
- Mobile hides SPACE/keyboard hints; tap-first tutorial and title copy.

### Multiplayer
- LAN IP detection prefers Wi-Fi/hotspot; demotes cellular; tap chips to select; auto-fill preferred address.

### Validation
- analyze clean; flutter test 203/203; Windows E2E 2/2; APK/web/windows rebuilt.


## 1.0.0+1 — Phase 9 completion (2026-12-05)

### Visual consistency
- Shared `NonMenuLayout` tokens for non-menu screens so web and mobile stay aligned.
- Main menu remains the only intentionally different platform surface.
- Multiplayer lobby invite messaging is cross-platform (not web-only).

### Performance & stability
- Offline Endless **world-origin compaction** (`compactEndlessOrigin`) keeps long-session coordinates bounded while preserving speed ramp and distance via `worldShiftX` / `worldChunkOffset`.
- Track picture cache clears on `originEpoch` after rebases.
- Runtime `RuntimePerfSnapshot` telemetry retained for FPS / queues / particles / SFX.
- Adaptive quality drop responds to sustained low FPS and heavy frame times (thermal pressure).
- Pause-aware wakelock: offline pause/menu releases keep-screen-on; online matches stay awake.
- Bounded RoomController queues, audio live-SFX cap, particle pool, and chunk recycle retained.

### Multiplayer
- IP-based LAN (Wi-Fi / hotspot, internet-free) preserved.
- Host-authoritative simulation, guest interpolation / prediction / reconciliation unchanged.
- Network queues remain capped; disconnect cleanup retained.

### Build / tooling
- Android release APK rebuilt: `build/app/outputs/flutter-apk/app-release.apk`.
- Flutter Web and Windows Release rebuilt.
- Release-only stub for `IntegrationTestPlugin` so release APK compiles despite `integration_test` being a dev dependency.

### Validation
- `flutter analyze`: clean.
- `flutter test`: 202 / 202.
- Windows integration E2E: 2 / 2.

## Prior phases
Phases 1–8 delivered core Flutter/Flame port, LAN multiplayer, Android packaging, QA/perf baselines, and v1.0.0 deployment docs. See `PHASE_STATUS.md`.
