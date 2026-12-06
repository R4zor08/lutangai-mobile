import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';

/// A screen-level back-button interceptor. Return `true` when the press was
/// consumed (for example "close the server drawer" or "open the pause menu").
typedef BackHandler = bool Function();

/// Stack of live back-button interceptors, newest first.
///
/// Screens with local state (the race, the multiplayer lobby) register a
/// handler while mounted. The app shell asks the registry first and only falls
/// back to [BackNavigation.parentOf] when nobody consumed the press. Using one
/// registry (instead of nested `PopScope`s, which would all fire) guarantees a
/// single, predictable action per Android back press.
class BackHandlerRegistry {
  final List<BackHandler> _handlers = <BackHandler>[];

  int get length => _handlers.length;

  void register(BackHandler handler) => _handlers.add(handler);

  void unregister(BackHandler handler) => _handlers.remove(handler);

  /// Offer the press to handlers, most recently registered first.
  bool dispatch() {
    for (final handler in _handlers.reversed.toList(growable: false)) {
      if (handler()) return true;
    }
    return false;
  }
}

final backHandlerRegistryProvider = Provider<BackHandlerRegistry>(
  (ref) => BackHandlerRegistry(),
);

/// What the Android back button does on a screen that has no local handler.
sealed class BackAction {
  const BackAction();
}

/// Go to another app screen.
class BackGoTo extends BackAction {
  const BackGoTo(this.screen);
  final AppScreen screen;
}

/// Root screen: first press arms "press back again to exit".
class BackExit extends BackAction {
  const BackExit();
}

/// Ignore the press (boot screens).
class BackIgnore extends BackAction {
  const BackIgnore();
}

abstract final class BackNavigation {
  /// Pure mapping from the visible screen to the default back action.
  static BackAction actionFor(AppScreen screen) {
    switch (screen) {
      case AppScreen.splash:
      case AppScreen.loading:
        return const BackIgnore();
      case AppScreen.title:
      case AppScreen.mainMenu:
        return const BackExit();
      case AppScreen.profile:
      case AppScreen.characterSelect:
      case AppScreen.mapSelect:
      case AppScreen.soloSetup:
      case AppScreen.practiceSetup:
      case AppScreen.endlessSetup:
      case AppScreen.tournamentSetup:
      case AppScreen.settings:
      case AppScreen.leaderboards:
      case AppScreen.credits:
        return const BackGoTo(AppScreen.mainMenu);
      case AppScreen.multiplayerMenu:
      case AppScreen.hostGame:
      case AppScreen.joinGame:
      case AppScreen.multiplayerLobby:
      case AppScreen.connectionError:
        // The lobby screen registers its own handler (leave room, close
        // drawer); this is only the fallback.
        return const BackGoTo(AppScreen.mainMenu);
      case AppScreen.raceIntro:
      case AppScreen.raceCountdown:
      case AppScreen.raceHud:
      case AppScreen.pauseMenu:
      case AppScreen.spectator:
      case AppScreen.tutorial:
        // The race screen registers its own handler (pause menu); fallback
        // only if it somehow is not mounted yet.
        return const BackGoTo(AppScreen.mainMenu);
      case AppScreen.victory:
      case AppScreen.results:
        return const BackGoTo(AppScreen.mainMenu);
    }
  }

  /// Convenience for tests / callers that only need the target screen.
  static AppScreen? parentOf(AppScreen screen) {
    final action = actionFor(screen);
    return action is BackGoTo ? action.screen : null;
  }
}
