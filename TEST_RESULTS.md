# LUTANGAI — Test Results

## Finish separation verification (December 5, 2026)

| Check | Result |
| --- | --- |
| finish_lifecycle_test (rival-first, player-first, 8-racer, cup/tutorial, lives, RaceController onOver) | **PASS** |
| 8-racer finish perf (µs/step) | before **126.9** / during **31.6** / after **0.1** |
| lives + finish engine test | PASS |
| flutter analyze (lib) | clean; test unused-import warnings cleaned |
| flutter build apk --release | PASS → `build\app\outputs\flutter-apk\app-release.apk` (58.1 MB) |
| flutter build web --release | PASS → `build\web\` |

Confirmed: individual finish ≠ race.over; physics/AI stop per finished racer only; Final Standings only after race.over.

Not re-run: physical-device UI soak, two-device RF LAN, full 200+ suite this pass.

---

## Lives / finish lifecycle hotfix (December 5, 2026)

| Check | Result |
| --- | --- |
| flutter analyze --no-fatal-infos | PASS (No issues found!) |
| race_engine 3-life + protect/fall + finish | PASS |
| physics invulnerable blocks spikes **and** falls | PASS |
| ai stuck recovery (protect cleared in test) | PASS |
| Targeted suite (race_engine + physics + ai) | **26 / 26** |
| 8-racer Expert bench | **0.0493 ms/frame** (1790 ticks) |
| flutter build apk --release | PASS → `build\app\outputs\flutter-apk\app-release.apk` (58.1 MB) |
| flutter build web --release | PASS → `build\web\` |

Not re-run this pass: full 200+ suite, physical-device FPS, Windows E2E, two-device LAN.

---

## Spectator Mode + mobile↔web menu parity (December 5, 2026)

| Check | Result |
| --- | --- |
| flutter analyze --no-fatal-infos | PASS (infos only on first pass; null-aware lint fixed) |
| Full Title → Menu → Solo (desktop menu path) | PASS |
| Spectator: Results gated on `race.over`; auto-watch after KO | Implemented — `_reportIfDone` returns unless `race.over`; celebrate→Results only when finished && !eliminated |
| Spectator PREV/NEXT + lives/place/character meta | Implemented on `_SpectatorControls` / `HudRacer.lives`/`place` |
| Mobile menu: selected-only yellow, Points Cup, ListView, MenuRaceDemo | Implemented (web/desktop menu unchanged) |
| flutter test (full suite) | **199 / 203** — 4 FAIL (intentional TS golden divergence; see below) |
| 8-racer Expert sim | mean **0.259 ms**, p95 **0.527**, p99 **2.733** (≪ 16.67 ms) |
| AI 8-racer Expert 1700 ticks | **0.1023 ms/frame** |
| TrackPictureCache | uncached **32.030** → cached **3.976** ms; full frame mean **3.838** (p95 7.635) |
| Endless endurance | totalGenerated **1006**, worldChunkOffset **981**, originEpoch **20**, picCache **24** |
| 2P / 8P LAN bandwidth | **28.2** / **742.2** KB/s host out |
| flutter build apk --release | PASS → `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk` (**58.1 MB**) |
| flutter build web --release | PASS → `C:\Users\Admin\System Apps\lutangai_flutter\build\web\` |

### Intentional TS parity failures (4)
Flutter competitive lives eliminate on `deaths >= 3` (third death KO). TypeScript goldens still use `deaths > LIVES` / pre–3-life stuck recovery. Affected:
- `classicPure` multi-racer sim
- `knockout` multi-racer sim
- 8-racer easy AI position match
- 8-racer normal AI death-count match

Other parity suites (hard/expert 8-racer, movers, cross-language protocol) still PASS.

Not executed: physical-device FPS soak, two-device RF LAN, Windows E2E this pass.

---

## Post–Phase 11 polish (finish cull, 3-life KO, sprites, mobile menu — December 5, 2026)

| Check | Result |
| --- | --- |
| flutter analyze --no-fatal-infos | PASS |
| race_engine 3-life KO + mobile_controls | PASS |
| AI stuck recovery (updated for 3-life) | PASS |
| Full Title → Menu → Solo flow | PASS (desktop menu path) |
| TS parity classicPure / knockout sims | **FAIL (intentional)** — Flutter now eliminates on 3rd death (`deaths >= 3`); TS goldens still use `deaths > LIVES` (4th death). Other parity suites still PASS. |
| flutter build apk --release | See APK path below |

**APK:** `C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk`

Not re-run: physical-device FPS soak, two-device RF LAN, Windows E2E this pass.

---

## Phase 11 (Final UI/UX, finish/results, December 5, 2026)

| Check | Result |
| --- | --- |
| flutter analyze --no-fatal-infos | PASS (No issues found!) |
| flutter test | PASS, **203 / 203** |
| mobile_controls_widget_test.dart | PASS (re-run after HUD anti-jitter fix) |
| ts_parity 8-racer suite | PASS (engine waitLimit retained at 20s offline for golden vectors; Results UX via controller celebrate) |
| flutter build apk --release | See PHASE_STATUS.md APK path |
| flutter build appbundle --release | `build/app/outputs/bundle/release/app-release.aab` |
| flutter build web --release | `build/web/` |
| flutter build windows --release | `build/windows/x64/runner/Release/lutangai.exe` |

Not re-run: Android emulator cleartext probe, physical-device FPS soak, two-device RF LAN, Windows E2E this pass (Phase 10 was 2/2).

---

## Phase 10 (Final UI/UX and performance, December 5, 2026)

| Check | Result |
| --- | --- |
| flutter analyze | PASS |
| flutter test | PASS, 203 / 203 |
| integration_test/app_e2e_test.dart -d windows | PASS, 2 / 2 |
| flutter build apk --release | PASS → C:\\Users\\Admin\\System Apps\\lutangai_flutter\\build\\app\\outputs\\flutter-apk\\app-release.apk (58.1 MB) |
| flutter build web --release | PASS |
| flutter build windows --release | PASS |

Not re-run: Android emulator cleartext probe, physical-device FPS soak, two-device RF LAN.

---


## Phase 9 (Completion and performance validation, December 5, 2026)

| Check | Command / method | Result |
| --- | --- | --- |
| Analyzer | flutter analyze --no-fatal-infos | PASS (No issues found!) |
| Full suite | flutter test | PASS, **202 / 202**, exit 0 (adds test/performance/phase9_stability_and_parity_test.dart) |
| Windows E2E | flutter test integration_test/app_e2e_test.dart -d windows | PASS, **2 / 2** |
| Android cleartext probe | integration_test/lan_cleartext_probe_test.dart | **Not re-run** (no emulator attached this session; prior Phase 6/7 PASS) |
| Android release APK | flutter build apk --release | PASS → C:\Users\Admin\System Apps\lutangai_flutter\build\app\outputs\flutter-apk\app-release.apk (58.1 MB) |
| Web release | flutter build web --release | PASS (build\web) |
| Windows release | flutter build windows --release | PASS (build\windows\x64\runner\Release\lutangai.exe) |

### Phase 9 regression fixes during validation
- Wakelock reference-count leak from pause-aware sync → fixed with _holdingWake guard.
- Endless endurance assertions updated for origin compaction (worldChunkOffset + originEpoch).
- Release APK compile failure from integration_test registrant → release-only stub plugin.

### Not executed this session
Physical devices, emulator gfx soak, lan_cleartext_probe_test, iOS, two-device RF LAN.

---

## Phase 7 (Quality assurance and performance, December 4, 2026)

Plan: `TEST_PLAN.md`. Defects: `BUG_REPORT.md`. Metrics: `PERFORMANCE_REPORT.md`. Devices: `DEVICE_COMPATIBILITY.md`. Release: `RELEASE_CHECKLIST.md`.

### Executed and passed (final code, after all fixes)

See earlier Phase 7 sections retained in git history / prior docs.
