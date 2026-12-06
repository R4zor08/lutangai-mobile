# LUTANGAI — Phase 7 Bug Report

All defects below were found during Phase 7 and are **fixed**, unless listed under "Open". Files are relative to `lutangai_flutter`.

## Fixed

### 1. Camera did not follow the world (critical, found by looking at the live Web build)
- **Symptom:** the backdrop scrolled but world platforms (`START` line), obstacles and runners stayed put and ran off screen. All automated tests passed because none checked the camera.
- **Root cause:** in Flame 1.38.2 `Viewfinder.position` is a getter returning a fresh `Vector2` (`-transform.offset`). `camera.viewfinder.position.setValues(...)` mutated a throwaway copy.
- **Fix:** `lib/game/lutangai_race_game.dart` keeps a persistent `_camPos` vector and assigns `camera.viewfinder.position = _camPos` (invokes the setter, no per-frame allocation).
- **Regression test:** `phase7_optimization_and_endurance_test.dart` asserts `game.camera.viewfinder.position.x` is within 1e-3 of `ctrl.camX`.
- **Verified:** Chromium on `build\web` (world, runners, obstacles, pads, flags and gravity flips scroll correctly).

### 2. Race tracker misplaced during the countdown (UI)
- **Symptom:** `LiveRaceTracker` appeared near top-centre while the start overlay was showing.
- **Root cause:** the `Stack` in `lib/screens/race_screen.dart` had no width, so `Positioned(left: 0)` hugged the ~220 px start overlay.
- **Fix:** wrapped it in `SizedBox.expand`. `race_progress_bar_and_tracker_test.dart` and `all_screens_test.dart` pass (12 / 12). Re-checked visually on Web and on the Android emulator (tracker pinned top-left).

### 3. Background music could outlive stop/pause (audio race, caught by Windows E2E)
- **Symptom:** `integration_test/app_e2e_test.dart -d windows` failed both tests with "An animation is still running even after the widget tree was disposed" (from `audioplayers` `FramePositionUpdater`).
- **Root cause:** `FlameAudio.bgm.play()` is async. `stopMusic()`, `pauseMusic()` or `onAppBackgrounded()` called while it awaited `setSource` let `resume()` run afterwards, leaving BGM playing. Short-lived SFX players were not tracked.
- **Fix:** `lib/services/audio_service.dart` now serialises BGM operations (`_bgmQueue`), uses an epoch (`_bgmEpoch`) so stale plays/resumes are dropped, tracks live and pending SFX, and exposes `stopAllAsync()`. The E2E test awaits it.
- **Verified:** Windows E2E `2 / 2`.

### 4. Endless endurance test double-flipped gravity (test bug)
- Endless has `respawns == false`; `updateBrain` already flips the body, and the test flipped it again, which eliminated the probe permanently. The harness now lets the brain drive, revives the probe on a safe floor, and runs 108,000+ ticks until more than 1,005 chunks exist. Also fixed a nullable `startAt` subtraction.

### 5. Node-based tests timed out in the full sequential run (test infrastructure)
- **Symptom:** `Node.js server/index.mjs /ws interoperability` hit 30 s and `Live Cross-Language Parity` hit 120 s in a 23-file `-j 1` run.
- **Root cause:** unread child `stdout`/`stderr` pipes, immediate `/health` polling hitting Windows loopback SYN retries (about 2 s) before Node bound its port, and memory pressure.
- **Fix:** drain both pipes, wait 300 ms before polling, raise timeouts (2 min for interop/relay, 4 min for live parity).

### 6. Android release build failed after running integration tests (build tooling)
- **Symptom:** `flutter build apk --release --no-pub` failed with `package dev.flutter.plugins.integration_test does not exist`.
- **Root cause:** `integration_test` is a dev dependency. A debug/test run writes it into `GeneratedPluginRegistrant.java`; `--no-pub` skips the step that regenerates it for release.
- **Fix / procedure:** build release artifacts **without** `--no-pub`. Documented in `ANDROID_BUILD.md` and `RELEASE_CHECKLIST.md`. After any debug or integration run, release builds must regenerate the registrant.

## Environment notes (not product defects)

- **Emulator ANR / slow attach:** after about 40 minutes of use the emulator showed "System UI isn't responding" and a debug build failed to attach (`Process ... failed to attach`, `start timeout`), so one `flutter test` run hung waiting for the VM Service. A cold boot (`-wipe-data`) fixed it and the probe then passed. This is host resource pressure, not an app fault.
- **Android frame stats:** `dumpsys gfxinfo` on the emulator showed jank (50th percentile 34 ms, 90th 89 ms, 37 frames while tapping). The emulator uses software-assisted rendering on a laptop CPU and is not representative of phones; see `PERFORMANCE_REPORT.md`.

## Open / not verified

1. **Physical-device behaviour:** touch latency, multi-touch, haptics, real audio, cutouts, gesture back, thermals, real frame rate. Not tested; no device.
2. **iOS:** never built.
3. **Real network multiplayer:** two-device Wi-Fi/hotspot LAN, UDP discovery, AP isolation. Not tested.
4. **Public `wss://` relay:** only a local Node relay was tested.
5. **Android 7 to 11 and 32-bit ARM:** release APKs built, never run.
6. **Universal APK:** was stale after the Phase 7 fixes; it has since been rebuilt (58.1 MB, signature verified), so all Android artifacts now include the fixes.
