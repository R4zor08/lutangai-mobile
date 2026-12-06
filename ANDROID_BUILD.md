# LUTANGAI — Android Build, Install & Test Guide (Phase 6)

Native Android build of the Flutter + Flame game. Capacitor is **not** used.

## Configuration

| Item | Value |
| --- | --- |
| App name | `LUTANGAI` |
| Application ID / namespace | `com.lutangai.game` |
| Version | `1.0.0+1` (`pubspec.yaml`; versionName `1.0.0`, versionCode `1`) |
| minSdk / targetSdk / compileSdk | 24 (Android 7.0) / 36 / 36 |
| Orientation | `sensorLandscape` (landscape only) |
| Immersive fullscreen | Enabled in app (system "Viewing full screen" prompt confirmed on device); `windowFullscreen` launch themes |
| Launcher icon | Original LUTANGAI mark as an adaptive icon (`mipmap-anydpi-v26`, background `#11151B`) |
| Native splash | Android 12+ SplashScreen API (`values-v31`) and a legacy `launch_background` layer-list for Android 11 and below; dark ink `#11151B` window background to avoid white flashes |
| Permissions | `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `VIBRATE` |
| Uses-features (all `required="false"`) | touchscreen, wifi, landscape screen |
| Cleartext / network security | `usesCleartextTraffic="false"` + `res/xml/network_security_config.xml` (cleartext only for `localhost`, `127.0.0.1`, `.local`). LAN `ws://` uses `dart:io` sockets, which are not subject to that config (verified, see below) |
| Assets | Characters, maps, UI, metadata, SFX, music and 11 font files declared in `pubspec.yaml` (about 4.3 MB of source assets) are bundled |

## Environment (verified with `flutter doctor -v`)

Flutter 3.47.8, Dart 3.13.7, Android SDK platform 36 and build-tools, JDK 23, Gradle 9.3.1, AGP 9.1.0, Kotlin 2.4.0. Emulator: Android 16 (API 36) x86_64.

## Build commands

```powershell
cd "c:\Users\Admin\System Apps\lutangai_flutter"
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# Do not add --no-pub to Android release builds: after a debug/integration run
# the dev-only integration_test plugin stays registered and breaks the release compile.
flutter build apk --release                    # universal APK
flutter build apk --release --split-per-abi    # per-architecture APKs
flutter build appbundle --release              # Play Store bundle
flutter build web --release
flutter build windows --release
```

## Artifacts (actual output)

All paths are under `c:\Users\Admin\System Apps\lutangai_flutter\`.

| Artifact | Path | Size |
| --- | --- | --- |
| Debug APK | `build\app\outputs\flutter-apk\app-debug.apk` | ~172 MB |
| Release APK (universal: arm64-v8a, armeabi-v7a, x86_64) | `build\app\outputs\flutter-apk\app-release.apk` | 57.8 MB |
| Release APK, arm64-v8a (most modern phones) | `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` | 22.4 MB |
| Release APK, armeabi-v7a (older 32-bit phones) | `build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk` | 20.1 MB |
| Release APK, x86_64 (emulators) | `build\app\outputs\flutter-apk\app-x86_64-release.apk` | 23.9 MB |
| Release App Bundle | `build\app\outputs\bundle\release\app-release.aab` | 55.8 MB |
| Web build | `build\web\` | 44.9 MB (109 files) |
| Windows release | `build\windows\x64\runner\Release\lutangai.exe` (+ DLLs and `data\`) | 33.6 MB folder (83 files) |

Release APKs and the AAB are signed with the `LUTANGAI` release certificate (SHA-256 `4ad1debf...8722de`, RSA 2048, valid 10000 days). `apksigner verify` confirms the APK; the AAB contains `META-INF/LUTANGAI.SF`.

## Release signing

- Keystore: `android/keystore/lutangai-release.jks`, alias `lutangai`. Credentials: `android/key.properties` (template: `android/key.properties.example`).
- Both are excluded by `android/.gitignore`. **Back up the keystore and its passwords outside the repo.** If it is lost, existing installs cannot be updated with a new build signed under a different key (Play App Signing can mitigate this if you enroll before first upload).
- If `key.properties` is missing the build falls back to the debug key and prints a warning. Never distribute such a build.
- The debug and release builds have different signatures, so one must be uninstalled before installing the other (`adb uninstall com.lutangai.game`).

## Installing

**USB device (recommended):**
1. On the phone enable Developer options > USB debugging, connect the cable and accept the RSA prompt.
2. `adb devices` should list the device, then:
   ```powershell
   adb install -r build\app\outputs\flutter-apk\app-arm64-v8a-release.apk
   ```
   Use `app-release.apk` if unsure of the architecture.

**Sideload from the phone:** copy an APK to the phone, open it from a file manager and allow "Install unknown apps" for that app when asked.

**Emulator:** `adb install -r build\app\outputs\flutter-apk\app-release.apk` (or `flutter run --release -d emulator-5554`).

**Play Store:** upload `app-release.aab` to a Play Console internal-testing track.

## Test results

| Check | Result |
| --- | --- |
| `flutter pub get` | PASS |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`185 / 185`, run on a quiet machine). One earlier run, made while the emulator and Gradle were saturating the CPU, hit the 30 s timeout in the Node `/ws` interop test; that test passes alone in about 9 s and in the clean full rerun. Avoid running the suite while the emulator is busy. |
| Debug APK build | PASS |
| Debug APK on Android 16 emulator | PASS: launches, landscape, immersive, title screen, first-run tutorial race with HUD, no Flutter exceptions in logcat |
| Release APK / AAB / per-ABI builds | PASS (R8 enabled) |
| Release APK signature | PASS (LUTANGAI certificate, v2 scheme) |
| Release APK on emulator | PASS: launched, tutorial race ran, touch input advanced to lesson 2, process alive for a 60 s soak, no `FATAL EXCEPTION` |
| Cleartext LAN `ws://` from Android to a non-localhost host | PASS: `integration_test/lan_cleartext_probe_test.dart` connected to `ws://10.0.2.2:9100/ws` and completed an echo round trip against `tool/ws_echo_server.dart` |
| Windows release build + launch | PASS (`lutangai.exe` stayed alive 10 s, window title `LUTANGAI`) |
| Web release build | PASS (build only in Phase 6; HTTP boot was verified in Phase 5B.8) |

### Emulator stability note

This host (i5-10210U, 7.8 GB RAM) runs the Android emulator under heavy load. During testing the emulator's `system_server` and later its `qemu` process crashed several times (`DeadSystemException` in logcat, `adb` reporting the device offline). Those were emulator failures, not app crashes: the app's own process stayed alive and logged no exceptions. Restarting with `-gpu host -memory 3072 -no-audio -no-snapshot` was stable for the release soak test. Emulator frame rate on this machine says nothing about real-device performance.

## Remaining device-testing requirements

Not verified and requiring a physical Android phone/tablet:
1. Touch latency and multi-touch FLIP ergonomics, and performance/frame rate on real hardware (including low-end 32-bit ARM devices).
2. Vibration haptics and audio (the emulator ran with `-no-audio`).
3. Notch / display-cutout and gesture-navigation behaviour in immersive mode; hardware/gesture Back handling.
4. Wakelock behaviour and pause/background/resume recovery.
5. Real Wi-Fi LAN play with two devices: UDP room discovery (port 41234), manual IP:port join (8080 / 9000), router/AP client isolation, and mobile-hotspot hosting. To test the cleartext path from a phone: run `dart run tool/ws_echo_server.dart 9100 0.0.0.0` on the PC (allow it through Windows Firewall) and run the probe with `--dart-define=LAN_WS_URL=ws://<PC-LAN-IP>:9100/ws`.
6. Online `wss://` play against a public TLS-terminated relay.
7. Play Store upload and Play App Signing enrolment.
8. Android 7-11 (legacy splash path), since only Android 16 was exercised.
