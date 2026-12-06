# LUTANGAI — iOS Build Requirements

**Status: NOT BUILT / NOT TESTED.** iOS compilation requires macOS and Xcode, which are not available on the Windows development host. The `ios/` project is configured but has never been compiled or run. Treat every item below as unverified until completed on a Mac.

## Requirements

| Item | Requirement |
| --- | --- |
| Host OS | macOS (Apple Silicon or Intel) |
| Xcode | Current stable release from the Mac App Store, with the iOS SDK and simulator runtimes installed. Run `sudo xcodebuild -runFirstLaunch` once. |
| Flutter | Same SDK as the Android build (Flutter 3.47.8 / Dart 3.13.7); verify with `flutter doctor -v` |
| CocoaPods | `sudo gem install cocoapods` (or `brew install cocoapods`) |
| Apple ID | Free Apple ID for installing on your own device (7-day provisioning). A paid Apple Developer Program membership is required for TestFlight / App Store distribution. |
| Device | iPhone/iPad with a USB cable, Developer Mode enabled (Settings > Privacy & Security > Developer Mode) |

## Identifiers already configured

- Bundle identifier: `com.lutangai.game` (and `com.lutangai.game.RunnerTests` for tests) in `ios/Runner.xcodeproj/project.pbxproj`. This matches the Android application ID.
- Display name and version come from `pubspec.yaml` (`1.0.0+1`).
- `ios/Runner/Info.plist` already declares: display name `LUTANGAI`, landscape-only orientations (iPhone and iPad), `UIRequiresFullScreen`, hidden status bar, and `NSLocalNetworkUsageDescription` for LAN play. These are configured but unverified on a device.

## Build steps (on the Mac)

```bash
cd lutangai_flutter
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace      # set Signing & Capabilities > Team, keep bundle id com.lutangai.game
flutter build ios --release      # or: flutter run --release -d <iphone>
flutter build ipa --release      # produces an .xcarchive/.ipa for TestFlight / App Store
```

## Items that need attention before shipping on iOS

1. **Signing:** Select a Team in Xcode; automatic signing is simplest. Create the App ID `com.lutangai.game` if using a paid account.
2. **Launch screen / icons:** Android's adaptive icon and splash were done in Phase 6. The iOS `Assets.xcassets` AppIcon and `LaunchScreen.storyboard` have not been re-verified against the original icon; check them in Xcode.
3. **Local network privacy (LAN multiplayer):** `NSLocalNetworkUsageDescription` is already present in `Info.plist`. The game uses raw UDP discovery (port 41234) and WebSocket (port 8080 / 9000), not Bonjour, so `NSBonjourServices` should not be needed. Verify the permission prompt appears and that LAN host/join works on a physical device.
4. **App Transport Security:** Cleartext `ws://` to LAN IPs is blocked by ATS for `URLSession`-based stacks. The game uses `dart:io` sockets, which are not subject to ATS, but this must be confirmed on a device. Online play uses enforced `wss://`.
5. **Fullscreen / immersive:** Verify the status bar and home indicator behaviour on notched iPhones.
6. **Haptics, wakelock, audio session:** Verify vibration feedback, `wakelock_plus` and `flame_audio` playback with the silent switch and after backgrounding.
7. **Physical-device test pass:** Touch latency, multi-touch FLIP, safe-area layout, pause/resume.

None of the iOS items above have been executed.
