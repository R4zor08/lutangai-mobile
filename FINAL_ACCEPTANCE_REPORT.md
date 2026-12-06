# LUTANGAI — Final Acceptance Report (Phase 11)

**Date:** December 5, 2026  
**Version:** LUTANGAI v1.0.0 (`1.0.0+1`)  
**Scope:** Final UI/UX, finish-line visibility, race completion → Results, HUD stability, tutorial strip, main-menu polish, web fullscreen, validation builds.

## Acceptance verdict

**Conditional release approval for workstation-verified deliverables.** Core Phase 11 gameplay/UI defects identified from screenshots are fixed and automated validation on this Windows host is green. Physical-device FPS/thermals and two-device RF LAN were **not** re-measured this session and remain open for field QA.

## Mandatory checks (executed)

| Requirement | Status |
| --- | --- |
| Enhanced main menu (primary Race / Online, larger animated runner, fullscreen chip on web) | Implemented |
| HUD order: map/mode top-center → Race Status; lives TL; leaderboard under lives; pause TR; progress bottom; controls BR | Implemented |
| Race Status Panel horizontally centered; fixed slots + tabular numerals (anti-jitter) | Implemented |
| Immersive landscape + fill-screen Flame viewport (prior Phase 10 retained) | Preserved |
| Browser fullscreen toggle (web menu + settings) | Implemented |
| Tutorial compact top strip (12 lessons preserved); does not cover corridor | Implemented |
| Visible checkered finish + FINISH sign on racing maps; not Endless | Implemented |
| Auto Results after short finish celebration (~1.8–2.2s); provisional online standings | Implemented |
| Race Results / Final Standings screen with mode-aware actions | Preserved + Racing status |
| LAN host-authoritative MP preserved | Preserved |
| Cross-platform non-menu visual consistency | Preserved (menu may differ) |
| flutter analyze | PASS |
| flutter test | **203 / 203 PASS** |
| Android release APK / AAB | See PHASE_STATUS.md (build paths) |
| Web + Windows release | See PHASE_STATUS.md |

## Not claimed / not executed this session

- Physical mid-range 60 FPS / low-end 30 FPS device profiling
- Two-device Wi-Fi or mobile-hotspot LAN RF soak
- Android emulator cleartext probe
- iOS builds
- Years of uninterrupted uptime

## Bugs resolved (Phase 11)

1. Finish line culled with fixed `viewW` on fill-screen cameras → cull uses dynamic `viewW`; larger checkered gate + FINISH sign.
2. Stuck on “1st PLACE” banner waiting ~20s for AI → short celebrate then `end()` / `onOver` → Results; online provisional report path.
3. Race Status / Pause jitter from live digit width changes → fixed-width slots, tabular figures, stable pause `SizedBox`.
4. Tutorial card covering player → top instructional strip with expand/Info.
5. Main menu empty runner stage → larger animated `RunnerPose.run` preview; primary CTA styling; web fullscreen entry.
