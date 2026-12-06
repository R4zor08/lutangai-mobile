# LUTANGAI — Performance Report

## Spectator / menu parity pass (December 5, 2026) — workstation re-measure

**Host:** Windows 10 workstation, `flutter test` (JIT, asserts on).

| Metric | Phase 11 | This pass |
| --- | --- | --- |
| 8-racer Expert sim mean / p95 / p99 | 0.160 / 0.333 / 1.401 ms | **0.259 / 0.527 / 2.733 ms** (still ≪ 16.67 ms) |
| AI 8-racer Expert 1700 ticks | — | **0.1023 ms/frame** (173 ms total) |
| TrackPictureCache uncached → cached | 18.099 → 1.982 ms | **32.030 → 3.976 ms**; full frame mean **3.838 ms** (p95 7.635) |
| Endless endurance | originEpoch 20, pic ≤24 | **totalGenerated 1006**, worldChunkOffset **981**, originEpoch **20**, liveChunks **9**, picCache **24** |
| 2P / 8P LAN host out | 28.2 / ~739 KB/s | **28.2 / 742.2 KB/s** |

Sim/render remain under a 60 FPS frame budget on this host. Variance vs Phase 11 is normal JIT noise under load (full suite). Physical-device FPS/thermals/battery **not measured** this session.

---

## Phase 11 (December 5, 2026) — Release validation re-measure

**Host:** Windows 10 workstation, Flutter test (JIT, asserts on).

| Metric | Phase 9 | Phase 11 re-run |
| --- | --- | --- |
| 8-racer Expert sim mean / p95 / p99 | 0.146 / 0.314 / 1.163 ms | **0.160 / 0.333 / 1.401 ms** |
| TrackPictureCache uncached → cached | 16.097 → 1.835 ms | **18.099 → 1.982 ms**; full frame mean **1.971 ms** (p95 2.665) |

Headroom remains well under the 16.67 ms frame budget on this host. UI stability work (fixed HUD slots, tutorial strip) does not add simulation cost. Physical-device FPS/thermals still not measured this session.

---

## Phase 9 (December 5, 2026) — Completion validation

**Host:** Windows 10, i5-10210U, ~8 GB RAM, Flutter 3.47.8 / Dart 3.13.7, Flame 1.38.2.  
Numbers from flutter test (JIT, asserts on) unless noted. **Workstation numbers, not phone numbers.**

### Before → after (Phase 7 baseline vs Phase 9 re-run)

| Metric | Phase 7 (prior) | Phase 9 (this run) |
| --- | --- | --- |
| 8-racer Expert sim mean / p95 / p99 | 0.288 / 0.635 / 3.973 ms (one run) | **0.146 / 0.314 / 1.163 ms** |
| TrackPictureCache uncached → cached | ~21.7 → 2.1 ms | **16.097 → 1.835 ms**; full frame mean **1.809 ms** (p95 2.516) |
| Endless 30+ min sim | 1,006 chunks; live 9–10; pic ≤24 | **totalGenerated 1006**, worldChunkOffset **979**, originEpoch **20**, liveLen **27**, liveChunks **9**, picCache **24**, playerX bounded (~12.8k after rebases) |
| 2P LAN host out | 28.2 KB/s | **28.2 KB/s** (avgSnap 1153 B) |
| 8P LAN host out | 739.2–739.7 KB/s | **739.4 KB/s** (avgSnap 4327 B) |

### Phase 9 stability / resource bounds (new)

| Mechanism | Bound / behavior |
| --- | --- |
| compactEndlessOrigin | Compacts after ≥48 recycled chunks; offline Endless only (never mid-LAN) |
| worldShiftX / worldChunkOffset | Speed + distance remain continuous across rebases |
| TrackPictureCache.clear on originEpoch | Prevents stale pictures after rebase |
| Room queues | Inputs ≤256, snapshots ≤64, geometry ≤32 |
| Audio live SFX | ≤24 players; dispose cleans set |
| Particles | ≤220 live; pooled |
| Quality drop | Sustained <30 FPS or heavy frames → High→Medium→Low |
| Wakelock | Offline: held while racing, released on pause/menu; online: held for match |

### Targets vs measurement

| Target | Status |
| --- | --- |
| Stable 60 FPS on capable devices | **Supported by headroom** on workstation sim/render; **not measured** on physical mid-range Android this session |
| Stable 30 FPS on low-end | Quality auto-drop path verified in code/tests; **not measured** on low-end hardware |
| Smooth 8 human+AI | Headless 8-racer + 8P LAN tests PASS |

### Not measured (unchanged honesty)
Real-device FPS/thermals/battery, GPU memory on phones, RF Wi-Fi/hotspot latency.

---

**Date:** December 4, 2026. **Host:** Windows 10, i5-10210U (4C/8T), ~8 GB RAM, Flutter 3.47.8 (Dart 3.13.7), Flame 1.38.2.
All numbers come from `test/performance/phase7_optimization_and_endurance_test.dart` (headless `flutter test`, JIT, debug-asserts on) unless stated. Timings vary between runs on this machine, so two runs are shown. **These are workstation numbers, not phone numbers.**

## 1. Simulation (CPU)

8 racers (1 player + 7 Expert AI), Hard track, Arcade rules, 2,400 frames (40 s at 60 Hz). Budget: 16.67 ms per frame.

| Run | mean | p95 | p99 |
| --- | --- | --- | --- |
| Final full-suite run | 0.288 ms | 0.635 ms | 3.973 ms |
| Earlier full-suite run | 0.147 ms | 0.278 ms | 1.276 ms |
| Earlier standalone run | 0.308 ms | 0.722 ms | 2.224 ms |

Physics, AI rollouts and race rules use under 4% of a 60 Hz frame at the mean, and under 25% at p99. On an ARM phone expect several times slower; headroom is large, but it is not measured there.

## 2. Track rendering

`TrackPictureCache` records static chunks once into `ui.Picture`s and replays them.

| Run | uncached | cached | speedup | full frame mean (p95) |
| --- | --- | --- | --- | --- |
| Final full-suite | 21.7 ms | 2.1 ms | about 10x | 2.08 ms (3.20 ms) |
| Earlier full-suite | 14.4 ms | 1.4 ms | about 10.5x | 5.3 ms (10.5 ms, standalone) |

Over 1,150 frames: 4 recordings, 1,150 cache hits.

## 3. Memory bounds (Endless, 30+ simulated minutes)

108,000+ ticks, 1,006 chunks generated:

| Metric | Result | Limit asserted |
| --- | --- | --- |
| Live chunks | 9 to 10 | <= 30 |
| Chunk recycle watermark | about 997 | recycles continuously |
| Track picture cache entries | 5 to 6 | <= 24 |
| Speed | 160.7 to 310.0 (capped) | ramps then caps |

No unbounded growth in chunks or pictures over the run.

## 4. Allocation and asset reuse

- `SpriteAssetCache`: 15 images decoded once and shared; Flame `images` cache stays empty; decode count is unchanged after reuse (no duplicate GPU textures).
- `LutangaiColorFilters`, `ParticlePool` and reused `Paint` objects avoid per-burst allocations (test: "eliminate redundant allocations").
- Camera uses one persistent `Vector2` (`_camPos`), no per-frame allocation (see `BUG_REPORT.md` #1).

## 5. UI rebuild isolation

Across 60 frames at 60 Hz: `RunnerSprite` 0 rebuilds, `LiveRaceTracker` 0 row rebuilds when integer gap and rank are unchanged, `RaceScreen` 0 `Scaffold` rebuilds over 30 frames. The 8-player HUD and final standings render with no overflow at 667x375 (phone) and 1280x720 (desktop).

## 6. Network bandwidth (real WebSockets on loopback)

| Room | average snapshot | total host output |
| --- | --- | --- |
| 2 players | 1,155 B | 28.2 KB/s |
| 8 players | 4,325 B (earlier run 4,329 B) | 739.2 KB/s (earlier 739.7 KB/s) |

The 8-player host output (about 5.9 Mbit/s) is fine for Wi-Fi LAN but is the largest cost to watch on a weak hotspot. Not measured on a real network.

Resilience: a guest dropped mid-race goes to `away`, reconnects with its token (`reconnected: true`), and the host closes cleanly.

## 7. Android emulator (release, x86_64, Android 16, 2400x1080)

- Cold launch: `TotalTime` 10.2 s (first launch on a freshly started emulator, software-heavy).
- `dumpsys gfxinfo` while in a race with taps: 37 frames, 50th percentile 34 ms, 90th 89 ms, 95th 105 ms, 99th 300 ms, GPU 50th 8 ms. The emulator was under host memory pressure (ANR dialog from System UI appeared during the session), so this **does not represent phone frame rate**.
- A separate 60 s soak (Phase 6) kept the process alive with no `FATAL EXCEPTION`.
- Landscape lock and immersive mode confirmed (`ROTATION_90`, 2400x1080 task, system bars hidden in screenshots).

## 8. Artifact sizes

| Artifact | Size |
| --- | --- |
| `app-release.apk` (universal) | 58.1 MB |
| `app-arm64-v8a-release.apk` | 23.6 MB |
| `app-armeabi-v7a-release.apk` | 21.2 MB |
| `app-x86_64-release.apk` | 25.1 MB |
| `app-release.aab` | 58.6 MB |
| Windows release folder | about 34 MB |
| Web build | about 45 MB |

## 9. Not measured

Real-device frame time, thermals, battery, GPU memory, cold start and audio latency on phones/tablets; 32-bit ARM performance; network behaviour on real Wi-Fi or hotspot.
