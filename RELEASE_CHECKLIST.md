# LUTANGAI — Release Checklist (v1.0.0+1)

Legend: [x] done and verified on this workstation, [ ] not done / not possible here.

## A. Code quality (verified in Phase 7)
- [x] `dart analyze` reports `No issues found!`
- [x] `flutter test --no-pub -j 1`: 194 / 194 passed (exit code 0)
- [x] Windows desktop E2E passes (2 / 2)
- [x] Reference repo `c:\Users\Admin\System Apps\lutangai` untouched (`git status --short` empty)

## B. Build order (important)
Run this on a quiet machine; close the emulator first (8 GB RAM host).

```powershell
cd "c:\Users\Admin\System Apps\lutangai_flutter"
flutter pub get
dart analyze
flutter test --no-pub -j 1
flutter build windows --release --no-pub
flutter build web --release --no-pub
# Android: do NOT add --no-pub. integration_test is a dev dependency; after any
# debug/integration run it stays in GeneratedPluginRegistrant.java and breaks
# the release compile unless plugins are re-injected (BUG_REPORT.md #6).
flutter build apk --release
flutter build apk --release --split-per-abi
flutter build appbundle --release
.\android\gradlew.bat --stop
```

## C. Android artifacts (built after all Phase 7 fixes)
- [x] `app-release.apk` universal, 58.1 MB, signature verified (`CN=LUTANGAI`, SHA-256 `4ad1debf...8722de`)
- [x] `app-arm64-v8a-release.apk` (23.6 MB), `app-armeabi-v7a-release.apk` (21.2 MB), `app-x86_64-release.apk` (25.1 MB)
- [x] `app-release.aab` (58.6 MB), signed with the LUTANGAI key
- [x] Installed and ran on the Android 16 emulator (x86_64 build)
- [ ] Installed and ran on a physical phone / tablet
- [ ] arm64-v8a and armeabi-v7a APKs executed anywhere

## D. Signing and secrets
- [x] Release keystore `android/keystore/lutangai-release.jks`, alias `lutangai`, config in `android/key.properties`; both are git-ignored
- [ ] **Keystore and passwords backed up outside the repo** (owner action; losing it blocks updates unless Play App Signing is enrolled)
- [ ] Play App Signing enrolled

## E. Other platforms
- [x] Windows release folder built and launched (`lutangai.exe`)
- [x] Web release built; played in Chromium
- [ ] Web tested in Safari / Firefox / Edge
- [ ] iOS build and device test (needs macOS + Xcode; `IOS_BUILD.md`)

## F. Network features
- [x] Loopback LAN host and join, Node `/ws` relay interop, cleartext `ws://` from Android to a non-localhost host
- [ ] Two-device Wi-Fi LAN play and UDP discovery
- [ ] Mobile hotspot play
- [ ] Public `wss://` relay deployed and tested

## G. Store submission
- [ ] Real-device QA pass (see `DEVICE_COMPATIBILITY.md`)
- [ ] Store listing, screenshots, privacy policy, content rating
- [ ] Upload `app-release.aab` to an internal-testing track

## H. Release decision
Items under A, B and C (emulator-level) are complete. Sections D to G contain unchecked items. The build is a valid release candidate for **internal/emulator testing**. It should not be shipped to the public until real-device testing and key backup are done.
