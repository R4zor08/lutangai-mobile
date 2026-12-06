# LUTANGAI — Device & Platform Compatibility (Phase 7)

Strict separation: **Verified** means I executed it on this workstation and saw it pass. **Not executed** means it was not run, and nothing about it should be assumed.

## Verified

| Platform | What was run | Result |
| --- | --- | --- |
| Windows 10 desktop (x64) | `flutter build windows --release`; launch smoke test; `integration_test/app_e2e_test.dart -d windows` (2 tests) | PASS. Release exe alive, title `LUTANGAI`; E2E 2 / 2 |
| Web (Chromium) | `flutter build web --release` (Wasm dry run passed); served over HTTP and played in Chromium | PASS. Title, menu, solo setup, countdown, race, camera scrolling and gravity flip; no console errors. Web cannot host a native LAN server (`dart:io`); it can only join |
| Android 16 (API 36) x86_64 **emulator**, 1080x2400 (landscape 2400x1080) | `app-x86_64-release.apk` install, cold launch, tutorial race with taps, screenshots, `logcat` | PASS. Landscape lock, immersive mode, HUD and tracker positioned correctly, touch FLIP works, process alive, no app crash in `logcat` |
| Android cleartext `ws://` | `lan_cleartext_probe_test.dart` to `ws://10.0.2.2:9100/ws`; echo server saw the client | PASS |
| Android builds | arm64-v8a, armeabi-v7a, x86_64 APKs and AAB built and signed (`CN=LUTANGAI`) | PASS (built); only x86_64 was run |
| Screen sizes in widget tests | phone 667x375, tablet, desktop 1280x720 across all 27 screens | PASS |

SDK levels: `minSdk 24` (Android 7.0), `targetSdk` and `compileSdk 36`.

## Not executed (blocked)

| Target | Why | What remains unknown |
| --- | --- | --- |
| Physical Android phones | None available | Real touch latency, multi-touch FLIP, haptics, audio, frame rate, thermals, battery, notch/cutout, gesture back, wakelock, background/resume |
| Physical Android tablets | None available | Layout and ergonomics at real tablet sizes and densities |
| Android 7 to 11 | Only Android 16 emulator | Legacy splash path and older WebView/runtime behaviour |
| 32-bit ARM (armeabi-v7a) | APK built, not run | Everything at runtime |
| 64-bit ARM (arm64-v8a) | APK built, not run | Everything at runtime (Dart AOT is the same toolchain, but not tested) |
| iOS (iPhone / iPad) | Needs macOS + Xcode | `ios/` project never compiled; see `IOS_BUILD.md` |
| macOS, Linux desktop | Not targeted / not built | Unknown |
| Safari, Firefox, Edge | Only Chromium tested | Web behaviour elsewhere |
| Two-device Wi-Fi LAN, mobile hotspot, UDP discovery on a real network, AP isolation, firewall prompts | One machine | Real-world LAN play |
| Public `wss://` relay | No public server | TLS relay end to end |
| Google Play upload / Play App Signing | Not attempted | Store listing, signing enrolment |

## Caveats on the emulator result

- The emulator ran with `-no-audio`, so sound was not tested on Android.
- On this host it is slow and shows jank (see `PERFORMANCE_REPORT.md` section 7); it also hit a System UI ANR and a failed debug attach after long use. A cold boot fixed it. Treat Android emulator timings as meaningless for phone performance.
- Touch input was injected through `adb input tap`, not a real multi-touch screen.
