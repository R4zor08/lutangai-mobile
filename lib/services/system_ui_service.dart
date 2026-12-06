import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Platform chrome for gameplay on handhelds: landscape lock, fullscreen
/// immersive mode, and "keep the screen on during a race".
///
/// Everything is a safe no-op on web and desktop and never throws, so the same
/// code path runs in widget tests and on every platform.
abstract final class SystemUi {
  /// Test hook: overrides the platform check so unit tests can exercise the
  /// handheld code path.
  @visibleForTesting
  static bool? debugForceHandheld;

  @visibleForTesting
  static int immersiveApplyCount = 0;

  @visibleForTesting
  static int wakelockEnableCount = 0;

  @visibleForTesting
  static int wakelockDisableCount = 0;

  static bool get isHandheld {
    final forced = debugForceHandheld;
    if (forced != null) return forced;
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Lock to landscape (both directions) on phones and tablets.
  static Future<void> lockLandscape() async {
    if (!isHandheld) return;
    try {
      await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } catch (_) {}
  }

  /// Hide the status / navigation bars. Android drops immersive mode after the
  /// app is backgrounded, a dialog or the keyboard appears, so this is
  /// re-applied whenever the app returns to the foreground.
  static Future<void> applyImmersive() async {
    if (!isHandheld) return;
    immersiveApplyCount++;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
  }

  /// Orientation lock + immersive mode, used at start-up.
  static Future<void> applyGameplayChrome() async {
    await lockLandscape();
    await applyImmersive();
  }

  static int _wakeHolders = 0;

  /// Number of live race screens currently asking for the display to stay on.
  @visibleForTesting
  static int get wakeHolders => _wakeHolders;

  /// Prevent the display from sleeping while a race is on screen.
  ///
  /// Reference counted: screens overlap briefly during animated transitions
  /// (the incoming race stage is created before the outgoing one is
  /// disposed), so the wakelock is only released when the *last* holder goes.
  static Future<void> keepScreenOn(bool on) async {
    if (on) {
      _wakeHolders++;
      if (_wakeHolders != 1) return;
      wakelockEnableCount++;
    } else {
      if (_wakeHolders == 0) return;
      _wakeHolders--;
      if (_wakeHolders != 0) return;
      wakelockDisableCount++;
    }
    try {
      if (on) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // Plugin unavailable (tests, unsupported platform): not fatal.
    }
  }
}
