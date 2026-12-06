import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/system_ui_service.dart';

/// Pure lifecycle policy, split out so it is trivially unit-testable.
abstract final class AppLifecyclePolicy {
  /// The app is not visible / not receiving input at all.
  static bool isBackground(AppLifecycleState s) =>
      s == AppLifecycleState.paused ||
      s == AppLifecycleState.hidden ||
      s == AppLifecycleState.detached;

  /// Any state other than `resumed`: notification shade, incoming call,
  /// window focus lost, app switcher, screen lock. Single-player races pause
  /// on all of these; online races never do.
  static bool interruptsRace(AppLifecycleState s) =>
      s != AppLifecycleState.resumed;

  /// Persisted state should be written out when going to the background.
  static bool shouldFlushState(AppLifecycleState s) => isBackground(s);
}

/// App-wide lifecycle observer.
///
/// * Silences / restores background music (never the authoritative race).
/// * Re-applies fullscreen immersive mode when the app returns to the
///   foreground (Android drops it while backgrounded).
/// * Flushes profile + settings to local storage when backgrounded so nothing
///   is lost if the OS kills the process while we are away.
///
/// Race-specific behaviour (single-player auto-pause, online non-pause and
/// reconnect) lives in `RaceScreen`, which owns the `RaceController`.
class AppLifecycleScope extends ConsumerStatefulWidget {
  const AppLifecycleScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLifecycleScope> createState() => _AppLifecycleScopeState();
}

class _AppLifecycleScopeState extends ConsumerState<AppLifecycleScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final audio = ref.read(audioServiceProvider);
    if (AppLifecyclePolicy.isBackground(state)) {
      audio.onAppBackgrounded();
    }
    if (AppLifecyclePolicy.shouldFlushState(state)) {
      flushPersistedState();
    }
    if (state == AppLifecycleState.resumed) {
      audio.onAppResumed();
      SystemUi.applyImmersive();
    }
  }

  /// Re-write profile + settings (idempotent). Exposed for tests.
  void flushPersistedState() {
    final storage = ref.read(storageServiceProvider);
    storage.saveProfile(ref.read(profileProvider));
    storage.saveSettings(ref.read(settingsProvider));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
