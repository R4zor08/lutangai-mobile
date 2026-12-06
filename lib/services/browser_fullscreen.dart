import 'browser_fullscreen_stub.dart'
    if (dart.library.html) 'browser_fullscreen_web.dart'
    as impl;

/// User-triggered browser fullscreen for the Flutter web build.
abstract final class BrowserFullscreen {
  static bool get isSupported => impl.isBrowserFullscreenSupportedImpl;

  static bool get isActive => impl.isBrowserFullscreenImpl;

  static Future<void> enter() => impl.enterBrowserFullscreenImpl();

  static Future<void> exit() => impl.exitBrowserFullscreenImpl();

  static Future<void> toggle() async {
    if (isActive) {
      await exit();
    } else {
      await enter();
    }
  }
}
