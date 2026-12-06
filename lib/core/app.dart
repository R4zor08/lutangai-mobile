import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../screens/character_selection_screen.dart';
import '../screens/credits_screen.dart';
import '../screens/leaderboards_screen.dart';
import '../screens/loading_screen.dart';
import '../screens/main_menu_screen.dart';
import '../screens/map_selection_screen.dart';
import '../screens/multiplayer_lobby_screen.dart';
import '../screens/phase5b1_shell_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/race_screen.dart';
import '../screens/race_setup_screen.dart';
import '../screens/results_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/title_screen.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/rotate_prompt.dart';
import 'app_lifecycle.dart';
import 'back_navigation.dart';
import 'routes.dart';
import 'theme.dart';

class LutangaiApp extends StatelessWidget {
  const LutangaiApp({
    super.key,
    this.enableFlameCanvas = true,
    this.autoAdvanceSplashAndLoading = true,
  });

  final bool enableFlameCanvas;
  final bool autoAdvanceSplashAndLoading;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LUTANGAI',
      debugShowCheckedModeBanner: false,
      theme: buildLutangaiTheme(),
      initialRoute: LutangaiRoutes.bootstrap,
      builder: (context, child) =>
          AppLifecycleScope(child: child ?? const SizedBox.shrink()),
      routes: <String, WidgetBuilder>{
        LutangaiRoutes.bootstrap: (_) => LutangaiShell(
          enableFlameCanvas: enableFlameCanvas,
          autoAdvanceSplashAndLoading: autoAdvanceSplashAndLoading,
        ),
        LutangaiRoutes.splash: (_) => LandscapeGuard(
          child: SplashScreen(autoAdvance: autoAdvanceSplashAndLoading),
        ),
        LutangaiRoutes.loading: (_) => LandscapeGuard(
          child: LoadingScreen(autoStart: autoAdvanceSplashAndLoading),
        ),
        LutangaiRoutes.title: (_) => const LandscapeGuard(child: TitleScreen()),
        LutangaiRoutes.mainMenu: (_) =>
            const LandscapeGuard(child: MainMenuScreen()),
        LutangaiRoutes.profile: (_) =>
            const LandscapeGuard(child: ProfileScreen()),
        LutangaiRoutes.characterSelect: (_) =>
            const LandscapeGuard(child: CharacterSelectionScreen()),
        LutangaiRoutes.mapSelect: (_) =>
            const LandscapeGuard(child: MapSelectionScreen()),
        LutangaiRoutes.soloSetup: (_) => const LandscapeGuard(
          child: RaceSetupScreen(initialMode: GameMode.solo),
        ),
        LutangaiRoutes.practiceSetup: (_) => const LandscapeGuard(
          child: RaceSetupScreen(initialMode: GameMode.practice),
        ),
        LutangaiRoutes.endlessSetup: (_) => const LandscapeGuard(
          child: RaceSetupScreen(initialMode: GameMode.endless),
        ),
        LutangaiRoutes.tournamentSetup: (_) => const LandscapeGuard(
          child: RaceSetupScreen(initialMode: GameMode.tournament),
        ),
        LutangaiRoutes.raceSetup: (_) => const LandscapeGuard(
          child: RaceSetupScreen(initialMode: GameMode.solo),
        ),
        LutangaiRoutes.multiplayerMenu: (_) => const LandscapeGuard(
          child: MultiplayerLobbyScreen(initialView: LobbyView.menu),
        ),
        LutangaiRoutes.hostGame: (_) => const LandscapeGuard(
          child: MultiplayerLobbyScreen(initialView: LobbyView.host),
        ),
        LutangaiRoutes.joinGame: (_) => const LandscapeGuard(
          child: MultiplayerLobbyScreen(initialView: LobbyView.join),
        ),
        LutangaiRoutes.multiplayerLobby: (_) => const LandscapeGuard(
          child: MultiplayerLobbyScreen(initialView: LobbyView.lobbyHost),
        ),
        LutangaiRoutes.connectionError: (_) => const LandscapeGuard(
          child: MultiplayerLobbyScreen(initialView: LobbyView.error),
        ),
        LutangaiRoutes.raceIntro: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.raceIntro,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.raceCountdown: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.raceCountdown,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.race: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.raceHud,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.pauseMenu: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.pauseMenu,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.spectator: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.spectator,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.victory: (_) =>
            const LandscapeGuard(child: ResultsScreen(victoryHighlight: true)),
        LutangaiRoutes.results: (_) =>
            const LandscapeGuard(child: ResultsScreen()),
        LutangaiRoutes.leaderboards: (_) =>
            const LandscapeGuard(child: LeaderboardsScreen()),
        LutangaiRoutes.settings: (_) =>
            const LandscapeGuard(child: SettingsScreen()),
        LutangaiRoutes.tutorial: (_) => LandscapeGuard(
          child: RaceScreen(
            initialStage: AppScreen.tutorial,
            enableFlameCanvas: enableFlameCanvas,
          ),
        ),
        LutangaiRoutes.credits: (_) =>
            const LandscapeGuard(child: CreditsScreen()),
        LutangaiRoutes.phase5b1: (_) =>
            Phase5B1ShellScreen(enableFlameCanvas: enableFlameCanvas),
      },
      onGenerateRoute: (settings) {
        final routeTable = <String, WidgetBuilder>{
          LutangaiRoutes.bootstrap: (_) => LutangaiShell(
            enableFlameCanvas: enableFlameCanvas,
            autoAdvanceSplashAndLoading: autoAdvanceSplashAndLoading,
          ),
          LutangaiRoutes.splash: (_) => LandscapeGuard(
            child: SplashScreen(autoAdvance: autoAdvanceSplashAndLoading),
          ),
          LutangaiRoutes.loading: (_) => LandscapeGuard(
            child: LoadingScreen(autoStart: autoAdvanceSplashAndLoading),
          ),
          LutangaiRoutes.title: (_) => const LandscapeGuard(child: TitleScreen()),
          LutangaiRoutes.mainMenu: (_) =>
              const LandscapeGuard(child: MainMenuScreen()),
          LutangaiRoutes.profile: (_) =>
              const LandscapeGuard(child: ProfileScreen()),
          LutangaiRoutes.characterSelect: (_) =>
              const LandscapeGuard(child: CharacterSelectionScreen()),
          LutangaiRoutes.mapSelect: (_) =>
              const LandscapeGuard(child: MapSelectionScreen()),
          LutangaiRoutes.soloSetup: (_) => const LandscapeGuard(
            child: RaceSetupScreen(initialMode: GameMode.solo),
          ),
          LutangaiRoutes.practiceSetup: (_) => const LandscapeGuard(
            child: RaceSetupScreen(initialMode: GameMode.practice),
          ),
          LutangaiRoutes.endlessSetup: (_) => const LandscapeGuard(
            child: RaceSetupScreen(initialMode: GameMode.endless),
          ),
          LutangaiRoutes.tournamentSetup: (_) => const LandscapeGuard(
            child: RaceSetupScreen(initialMode: GameMode.tournament),
          ),
          LutangaiRoutes.raceSetup: (_) => const LandscapeGuard(
            child: RaceSetupScreen(initialMode: GameMode.solo),
          ),
          LutangaiRoutes.multiplayerMenu: (_) => const LandscapeGuard(
            child: MultiplayerLobbyScreen(initialView: LobbyView.menu),
          ),
          LutangaiRoutes.hostGame: (_) => const LandscapeGuard(
            child: MultiplayerLobbyScreen(initialView: LobbyView.host),
          ),
          LutangaiRoutes.joinGame: (_) => const LandscapeGuard(
            child: MultiplayerLobbyScreen(initialView: LobbyView.join),
          ),
          LutangaiRoutes.multiplayerLobby: (_) => const LandscapeGuard(
            child: MultiplayerLobbyScreen(initialView: LobbyView.lobbyHost),
          ),
          LutangaiRoutes.connectionError: (_) => const LandscapeGuard(
            child: MultiplayerLobbyScreen(initialView: LobbyView.error),
          ),
          LutangaiRoutes.raceIntro: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.raceIntro,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.raceCountdown: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.raceCountdown,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.race: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.raceHud,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.pauseMenu: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.pauseMenu,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.spectator: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.spectator,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.victory: (_) =>
              const LandscapeGuard(child: ResultsScreen(victoryHighlight: true)),
          LutangaiRoutes.results: (_) =>
              const LandscapeGuard(child: ResultsScreen()),
          LutangaiRoutes.leaderboards: (_) =>
              const LandscapeGuard(child: LeaderboardsScreen()),
          LutangaiRoutes.settings: (_) =>
              const LandscapeGuard(child: SettingsScreen()),
          LutangaiRoutes.tutorial: (_) => LandscapeGuard(
            child: RaceScreen(
              initialStage: AppScreen.tutorial,
              enableFlameCanvas: enableFlameCanvas,
            ),
          ),
          LutangaiRoutes.credits: (_) =>
              const LandscapeGuard(child: CreditsScreen()),
          LutangaiRoutes.phase5b1: (_) =>
              Phase5B1ShellScreen(enableFlameCanvas: enableFlameCanvas),
        };
        final normalized = _normalizeRoutePath(settings.name);
        final builder = routeTable[normalized] ?? routeTable[LutangaiRoutes.bootstrap]!;
        return MaterialPageRoute<void>(settings: settings, builder: builder);
      },
      onUnknownRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => LutangaiShell(
          enableFlameCanvas: enableFlameCanvas,
          autoAdvanceSplashAndLoading: autoAdvanceSplashAndLoading,
        ),
      ),
    );
  }
}

String _normalizeRoutePath(String? rawName) {
  if (rawName == null || rawName.isEmpty) return LutangaiRoutes.bootstrap;
  final parsed = Uri.tryParse(rawName);
  var path = parsed?.path ?? rawName;
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return path.isEmpty ? LutangaiRoutes.bootstrap : path;
}

/// Primary state-driven Phase 5B.2 app shell connecting all 27 screens to Riverpod navigation.
class LutangaiShell extends ConsumerStatefulWidget {
  const LutangaiShell({
    super.key,
    this.enableFlameCanvas = true,
    this.autoAdvanceSplashAndLoading = true,
    this.exitConfirmWindow = const Duration(seconds: 2),
    this.onExitApp,
  });

  final bool enableFlameCanvas;
  final bool autoAdvanceSplashAndLoading;

  /// How long "press back again to exit" stays armed.
  final Duration exitConfirmWindow;

  /// Called when the player confirms exit with a second back press. Defaults
  /// to `SystemNavigator.pop()`; tests inject their own.
  final VoidCallback? onExitApp;

  @override
  ConsumerState<LutangaiShell> createState() => _LutangaiShellState();

  static Widget buildScreenFor(
    AppScreen screen, {
    bool enableFlameCanvas = true,
    bool autoAdvanceSplashAndLoading = true,
  }) => _buildScreenFor(
    screen,
    enableFlameCanvas: enableFlameCanvas,
    autoAdvanceSplashAndLoading: autoAdvanceSplashAndLoading,
  );
}

class _LutangaiShellState extends ConsumerState<LutangaiShell> {
  bool _exitArmed = false;
  Timer? _exitTimer;
  AppScreen? _lastScreen;
  int _transitionSerial = 0;

  @override
  void dispose() {
    _exitTimer?.cancel();
    super.dispose();
  }

  void _armExit() {
    _exitTimer?.cancel();
    setState(() => _exitArmed = true);
    _exitTimer = Timer(widget.exitConfirmWindow, () {
      if (mounted) setState(() => _exitArmed = false);
    });
  }

  /// Single entry point for the Android back button / predictive back /
  /// system back gesture.
  void _handleBack() {
    // 1. Screens with local state (race, lobby) get first refusal.
    if (ref.read(backHandlerRegistryProvider).dispatch()) return;

    // 2. Otherwise apply the default action for the visible screen.
    final nav = ref.read(navigationProvider.notifier);
    final screen = ref.read(navigationProvider).screen;
    final action = BackNavigation.actionFor(screen);
    if (action is BackIgnore) return;
    if (action is BackExit) {
      if (_exitArmed) {
        _exitTimer?.cancel();
        (widget.onExitApp ?? () => SystemNavigator.pop()).call();
      } else {
        _armExit();
      }
      return;
    }
    if (action is BackGoTo) {
      if ((screen == AppScreen.victory || screen == AppScreen.results) &&
          ref.read(raceSessionProvider).config.isOnline) {
        unawaited(ref.read(lobbyProvider.notifier).returnToMenu());
      }
      nav.goTo(action.screen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = ref.watch(navigationProvider.select((n) => n.screen));
    if (_lastScreen != screen) {
      _lastScreen = screen;
      _transitionSerial++;
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: LandscapeGuard(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            AnimatedSwitcher(
              duration: LutangaiMotion.medium,
              switchInCurve: LutangaiMotion.ease,
              switchOutCurve: LutangaiMotion.ease,
              child: KeyedSubtree(
                key: ValueKey<String>('${screen.name}-$_transitionSerial'),
                child: _buildScreenFor(
                  screen,
                  enableFlameCanvas: widget.enableFlameCanvas,
                  autoAdvanceSplashAndLoading:
                      widget.autoAdvanceSplashAndLoading,
                ),
              ),
            ),
            if (_exitArmed)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: IgnorePointer(child: _ExitHint()),
              ),
          ],
        ),
      ),
    );
  }
}

class _ExitHint extends StatelessWidget {
  const _ExitHint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        key: const ValueKey<String>('exit-hint'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: LutangaiColors.ink.withValues(alpha: 0.92),
          border: Border.all(color: LutangaiColors.accent),
        ),
        child: const Text(
          'Press back again to exit',
          style: TextStyle(
            fontFamily: LutangaiFonts.sans,
            fontWeight: FontWeight.w700,
            fontSize: 14,
            decoration: TextDecoration.none,
            color: LutangaiColors.text,
          ),
        ),
      ),
    );
  }
}

Widget _buildScreenFor(
  AppScreen screen, {
  bool enableFlameCanvas = true,
  bool autoAdvanceSplashAndLoading = true,
}) {
  switch (screen) {
    case AppScreen.splash:
      return SplashScreen(autoAdvance: autoAdvanceSplashAndLoading);
    case AppScreen.loading:
      return LoadingScreen(autoStart: autoAdvanceSplashAndLoading);
    case AppScreen.title:
      return const TitleScreen();
    case AppScreen.mainMenu:
      return const MainMenuScreen();
    case AppScreen.profile:
      return const ProfileScreen();
    case AppScreen.characterSelect:
      return const CharacterSelectionScreen();
    case AppScreen.mapSelect:
      return const MapSelectionScreen();
    case AppScreen.soloSetup:
      return const RaceSetupScreen(initialMode: GameMode.solo);
    case AppScreen.practiceSetup:
      return const RaceSetupScreen(initialMode: GameMode.practice);
    case AppScreen.endlessSetup:
      return const RaceSetupScreen(initialMode: GameMode.endless);
    case AppScreen.tournamentSetup:
      return const RaceSetupScreen(initialMode: GameMode.tournament);
    case AppScreen.multiplayerMenu:
      return const MultiplayerLobbyScreen(initialView: LobbyView.menu);
    case AppScreen.hostGame:
      return const MultiplayerLobbyScreen(initialView: LobbyView.host);
    case AppScreen.joinGame:
      return const MultiplayerLobbyScreen(initialView: LobbyView.join);
    case AppScreen.multiplayerLobby:
      return const MultiplayerLobbyScreen(initialView: LobbyView.lobbyHost);
    case AppScreen.connectionError:
      return const MultiplayerLobbyScreen(initialView: LobbyView.error);
    case AppScreen.raceIntro:
      return RaceScreen(
        initialStage: AppScreen.raceIntro,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.raceCountdown:
      return RaceScreen(
        initialStage: AppScreen.raceCountdown,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.raceHud:
      return RaceScreen(
        initialStage: AppScreen.raceHud,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.pauseMenu:
      return RaceScreen(
        initialStage: AppScreen.pauseMenu,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.spectator:
      return RaceScreen(
        initialStage: AppScreen.spectator,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.victory:
      return const ResultsScreen(victoryHighlight: true);
    case AppScreen.results:
      return const ResultsScreen();
    case AppScreen.leaderboards:
      return const LeaderboardsScreen();
    case AppScreen.settings:
      return const SettingsScreen();
    case AppScreen.tutorial:
      return RaceScreen(
        initialStage: AppScreen.tutorial,
        enableFlameCanvas: enableFlameCanvas,
      );
    case AppScreen.credits:
      return const CreditsScreen();
  }
}
