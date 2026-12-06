import '../models/enums.dart';

/// Named logical screen routes covering every Phase 5B.2 interface.
abstract final class LutangaiRoutes {
  static const String bootstrap = '/';
  static const String splash = '/splash';
  static const String loading = '/loading';
  static const String title = '/title';
  static const String mainMenu = '/menu';
  static const String profile = '/profile';
  static const String characterSelect = '/characters';
  static const String mapSelect = '/maps';
  static const String soloSetup = '/setup/solo';
  static const String practiceSetup = '/setup/practice';
  static const String endlessSetup = '/setup/endless';
  static const String tournamentSetup = '/setup/tournament';
  static const String raceSetup = '/setup';
  static const String multiplayerMenu = '/multiplayer';
  static const String hostGame = '/multiplayer/host';
  static const String joinGame = '/multiplayer/join';
  static const String multiplayerLobby = '/lobby';
  static const String connectionError = '/multiplayer/error';
  static const String raceIntro = '/race/intro';
  static const String raceCountdown = '/race/countdown';
  static const String race = '/race';
  static const String pauseMenu = '/race/pause';
  static const String spectator = '/race/spectator';
  static const String victory = '/victory';
  static const String results = '/results';
  static const String leaderboards = '/leaderboards';
  static const String settings = '/settings';
  static const String tutorial = '/tutorial';
  static const String credits = '/credits';
  static const String phase5b1 = '/phase5b1';

  static String routeFor(AppScreen screen) {
    switch (screen) {
      case AppScreen.splash:
        return splash;
      case AppScreen.loading:
        return loading;
      case AppScreen.title:
        return title;
      case AppScreen.mainMenu:
        return mainMenu;
      case AppScreen.profile:
        return profile;
      case AppScreen.characterSelect:
        return characterSelect;
      case AppScreen.mapSelect:
        return mapSelect;
      case AppScreen.soloSetup:
        return soloSetup;
      case AppScreen.practiceSetup:
        return practiceSetup;
      case AppScreen.endlessSetup:
        return endlessSetup;
      case AppScreen.tournamentSetup:
        return tournamentSetup;
      case AppScreen.multiplayerMenu:
        return multiplayerMenu;
      case AppScreen.hostGame:
        return hostGame;
      case AppScreen.joinGame:
        return joinGame;
      case AppScreen.multiplayerLobby:
        return multiplayerLobby;
      case AppScreen.connectionError:
        return connectionError;
      case AppScreen.raceIntro:
        return raceIntro;
      case AppScreen.raceCountdown:
        return raceCountdown;
      case AppScreen.raceHud:
        return race;
      case AppScreen.pauseMenu:
        return pauseMenu;
      case AppScreen.spectator:
        return spectator;
      case AppScreen.victory:
        return victory;
      case AppScreen.results:
        return results;
      case AppScreen.leaderboards:
        return leaderboards;
      case AppScreen.settings:
        return settings;
      case AppScreen.tutorial:
        return tutorial;
      case AppScreen.credits:
        return credits;
    }
  }
}
