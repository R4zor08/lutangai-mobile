# LUTANGAI — Visual Parity Report (Phase 10 update)

**Date:** December 5, 2026

Phase 10 kept the web reference for non-menu gameplay while polishing compact layouts: Cup tabs always visible, 2-line map titles, scrollable character confirm panel, stacked leaderboard filters, compact tutorial card, and fill-screen Flame viewport (logical height 360). Main menu remains the only intentionally different platform surface. Mobile control chrome hides desktop SPACE hints.

---

# LUTANGAI — Visual Parity Report (Phase 9)

**Date:** December 5, 2026  
**Reference:** Original Flutter Web / React visual language already ported into `lutangai_flutter` (logical 640×360 race view, shared theme tokens, Flame track + runners).  
**Policy:** Web is the official visual reference for non-menu gameplay and shared UI. The **main menu** is the only intentionally different interface between web and mobile.

## 1. Shared (must match)

| Surface | Status | Notes |
| --- | --- | --- |
| Characters (atlases, colors, animations) | Preserved | Same asset pipelines and runner components |
| Maps / track art / mood | Preserved | Same map catalog + chunk drawing |
| Race HUD | Preserved | Shared `HudState` / overlay widgets |
| Race Progress Tracker | Preserved | Shared `LiveRaceTracker` / progress bar |
| Countdown / start lights | Preserved | Shared start sequence |
| Results / standings | Preserved | Shared results widgets + NonMenuLayout padding |
| Flame world camera (640×360) | Preserved | Fixed logical resolution; letterboxed on device |
| Typography / colors | Preserved | `LutangaiColors` / theme; NonMenuLayout spacing tokens |

## 2. Allowed differences

| Area | Allowed | Implementation |
| --- | --- | --- |
| Main menu | Intentional platform UX | Mobile-oriented menu chrome; not forced to web layout |
| Responsive scaling | Necessary | `NonMenuLayout.useCompact` for short/narrow landscapes; shared page/section pads |
| Input controls | Platform-specific | On-screen FLIP / skills on touch; keyboard/pointer on desktop/web |

## 3. Phase 9 layout work

- Introduced / enforced `NonMenuLayout` in `lib/widgets/arcade_widgets.dart` (`compactWidth` 980, `compactHeight` 620, compact vs comfortable pads).
- Race setup, character select, map select, results, race overlays, and multiplayer lobby non-menu panels use the shared tokens instead of ad-hoc mobile-only spacing.
- Multiplayer lobby invite copy is cross-platform (not web-only).

## 4. Verification

- Widget tests cover compact phone (667×375) vs desktop (1280×720) for NonMenuLayout and 8-player HUD / standings overflow (`phase7` + `phase9` tests).
- No automated pixel-diff against a live browser screenshot in this session; parity is enforced by shared widgets/tokens and prior web reference implementation.
- Remaining risk: device-specific safe-area / cutout insets may still nudge HUD chrome by a few pixels on notched phones — gameplay viewport remains 640×360 letterboxed.
