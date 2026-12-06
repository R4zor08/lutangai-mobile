import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../game/race_controller.dart';
import '../maps/map_catalog.dart';
import '../models/character_model.dart';
import '../models/enums.dart';
import '../models/map_model.dart';
import '../models/profile_model.dart';
import '../models/race_config_model.dart';
import '../models/race_ui_models.dart';
import '../models/settings_model.dart';
import '../networking/lan_network_info.dart';
import '../networking/network_defaults.dart';
import '../networking/room_controller.dart';
import '../networking/udp_discovery.dart';
import '../services/audio_service.dart';
import '../services/storage_service.dart';
import '../utilities/rng.dart';

final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService(),
);

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService();
  final settings = ref.watch(settingsProvider);
  service.applySettings(settings);
  ref.onDispose(service.dispose);
  return service;
});

// -----------------------------------------------------------------------------
// Navigation & Screen Flow State
// -----------------------------------------------------------------------------

class NavigationState {
  const NavigationState({
    this.screen = AppScreen.splash,
    this.welcomeNotice = false,
    this.nextAfterLoading = AppScreen.title,
  });

  final AppScreen screen;
  final bool welcomeNotice;
  final AppScreen nextAfterLoading;

  NavigationState copyWith({
    AppScreen? screen,
    bool? welcomeNotice,
    AppScreen? nextAfterLoading,
  }) {
    return NavigationState(
      screen: screen ?? this.screen,
      welcomeNotice: welcomeNotice ?? this.welcomeNotice,
      nextAfterLoading: nextAfterLoading ?? this.nextAfterLoading,
    );
  }
}

class NavigationNotifier extends Notifier<NavigationState> {
  NavigationNotifier([this._initialScreen = AppScreen.splash]);

  final AppScreen _initialScreen;

  @override
  NavigationState build() => NavigationState(screen: _initialScreen);

  void goTo(AppScreen screen, {bool? welcomeNotice}) {
    state = state.copyWith(
      screen: screen,
      welcomeNotice: welcomeNotice ?? state.welcomeNotice,
    );
  }

  void dismissWelcome() {
    state = state.copyWith(welcomeNotice: false);
  }

  void finishSplash() {
    state = state.copyWith(screen: AppScreen.loading);
  }

  void finishLoading() {
    state = state.copyWith(screen: AppScreen.title);
  }

  void startFromTitle() {
    final p = ref.read(profileProvider);
    final isNew =
        !p.tutorialDone && p.stats.races == 0 && !p.hasSeen('first-run');
    if (isNew) {
      ref.read(raceSessionProvider.notifier).startTutorial();
      state = state.copyWith(screen: AppScreen.tutorial);
    } else {
      state = state.copyWith(screen: AppScreen.mainMenu);
    }
  }
}

final navigationProvider =
    NotifierProvider<NavigationNotifier, NavigationState>(
      () => NavigationNotifier(),
    );

// -----------------------------------------------------------------------------
// Player Profile & Outfit State
// -----------------------------------------------------------------------------

class ProfileNotifier extends Notifier<PlayerProfile> {
  @override
  PlayerProfile build() {
    final storage = ref.read(storageServiceProvider);
    return storage.loadProfile();
  }

  void selectCharacter(String charId) {
    final next = state.copyWith(charId: charId);
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void setNickname(String nickname) {
    final trimmed = nickname.trim();
    final safe = trimmed.isEmpty
        ? 'Runner'
        : trimmed.substring(0, trimmed.length > 12 ? 12 : trimmed.length);
    final next = state.copyWith(nickname: safe);
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void selectOutfit(String charId, String outfitId) {
    final next = state.copyWith(
      outfits: <String, String>{...state.outfits, charId: outfitId},
    );
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void setMenuItem(String key) {
    final next = state.copyWith(menuItem: key);
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void markSeen(String id) {
    if (state.hasSeen(id)) return;
    final next = state.copyWith(seen: <String>[...state.seen, id]);
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void markTutorialDone() {
    final next = AchievementCatalog.applyUnlocks(
      state.copyWith(
        tutorialDone: true,
        seen: state.hasSeen('first-run')
            ? state.seen
            : <String>[...state.seen, 'first-run'],
      ),
    );
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  void recordLastRace(RaceConfig config) {
    if (config.mode == GameMode.tutorial ||
        config.mode == GameMode.tournament) {
      return;
    }
    final next = state.copyWith(
      charId: config.characterId,
      nickname: config.nickname,
      last: LastRaceChoice(
        mode: config.mode,
        mapId: config.mapId,
        length: config.length,
      ),
    );
    state = next;
    ref.read(storageServiceProvider).saveProfile(next);
  }

  Future<({bool savedGhost, ({String text, bool done})? challenge})>
  recordMatchResult(
    RaceSummary s, {
    required bool isDaily,
    required bool cupWon,
  }) async {
    final me = s.standings.where((x) => x.isPlayer).firstOrNull;
    final counts = s.mode != GameMode.practice && s.mode != GameMode.tutorial;
    final won =
        me != null &&
        me.position == 1 &&
        (me.finished || s.mode == GameMode.endless) &&
        counts &&
        s.standings.length > 1;
    final time = me?.finishTime ?? s.time;
    final today = ProfileCatalog.todayIso();
    final prevDailyBest = state.daily.date == today ? state.daily.best : null;

    var dailyState = state.daily;
    ({String text, bool done})? challengeSummary;
    if (isDaily) {
      final ch = ProfileCatalog.dailyChallenge(today);
      final met =
          me != null &&
          ch.test(
            finished: me.finished,
            position: me.position,
            deaths: me.deaths,
            perfects: me.perfects,
            field: s.standings.length,
          );
      final wasDoneToday = state.daily.date == today && state.daily.done;
      final done = wasDoneToday || met;
      final nextStreak = done && !wasDoneToday
          ? (state.daily.date ==
                        ProfileCatalog.todayIso(
                          DateTime.now().subtract(const Duration(days: 1)),
                        ) &&
                    state.daily.done
                ? state.daily.streak + 1
                : 1)
          : state.daily.streak;
      dailyState = DailyRecord(
        date: today,
        best: (me?.finished ?? false)
            ? (prevDailyBest == null
                  ? time
                  : (time < prevDailyBest ? time : prevDailyBest))
            : prevDailyBest,
        done: done,
        streak: nextStreak,
      );
      challengeSummary = (text: ch.text, done: done);
    }

    var nextTutorialDone = state.tutorialDone;
    var nextSeen = state.seen;
    if (s.mode == GameMode.tutorial && (me?.finished ?? false)) {
      nextTutorialDone = true;
      if (!nextSeen.contains('first-run')) {
        nextSeen = <String>[...nextSeen, 'first-run'];
      }
      if (!nextSeen.contains('tutorial-v2')) {
        nextSeen = <String>[...nextSeen, 'tutorial-v2'];
      }
    }

    final nextBestTimes = Map<String, double>.from(state.bestTimes);
    final nextPersonal = Map<String, PersonalBest>.from(state.personalBests);
    // Competitive finishes (solo / tournament / online) record a lightweight
    // personal best for the Leaderboards screen. Practice/tutorial/endless do
    // not set timed map rows. Eliminated (unfinished) racers are skipped.
    final recordsBoard =
        counts &&
        (me?.finished ?? false) &&
        (s.mode == GameMode.solo ||
            s.mode == GameMode.tournament ||
            s.mode == GameMode.online);
    if (recordsBoard) {
      final key = PlayerProfile.bestKey(s.mapId, s.length, s.track);
      final prev = nextPersonal[key];
      final prevTime = nextBestTimes[key] ?? prev?.time;
      if (prevTime == null || time < prevTime) {
        nextBestTimes[key] = time;
        nextPersonal[key] = PersonalBest(
          time: time,
          charId: me!.charId,
          nickname: state.nickname,
          recordedAt: today,
          position: me.position,
          mode: s.mode.name,
          mapId: s.mapId,
          length: s.length,
          track: s.track,
        );
      }
    }

    var savedGhost = false;
    final nextGhosts = Map<String, GhostSummary>.from(state.ghosts);
    // Offline solo only — ghost samples are large; never block the PB write.
    if (s.samples != null &&
        s.samples!.isNotEmpty &&
        (me?.finished ?? false) &&
        s.mode == GameMode.solo) {
      final gKey = PlayerProfile.ghostKey(s.mapId, s.length, s.track);
      final old = nextGhosts[gKey];
      if (old == null || time < old.time) {
        nextGhosts[gKey] = GhostSummary(
          seed: s.seed,
          mapId: s.mapId,
          length: s.length,
          charId: me!.charId,
          time: time,
          track: s.track,
          samples: s.samples!,
        );
        savedGhost = true;
      }
    }

    final nextStats = state.stats.copyWith(
      races: state.stats.races + 1,
      wins: state.stats.wins + (won ? 1 : 0),
      bestEndless: s.mode == GameMode.endless
          ? ((me?.distance ?? 0) > state.stats.bestEndless
                ? (me?.distance ?? 0)
                : state.stats.bestEndless)
          : state.stats.bestEndless,
      switches: state.stats.switches + (me?.switches ?? 0),
      perfects:
          state.stats.perfects + (counts ? (me?.perfects ?? s.perfects) : 0),
      cupWins: state.stats.cupWins + (cupWon ? 1 : 0),
      insane:
          state.stats.insane +
          (counts && s.track == TrackLevel.insane && (me?.finished ?? false)
              ? 1
              : 0),
      podiums:
          state.stats.podiums +
          (counts &&
                  (me?.finished ?? false) &&
                  me!.position <= 3 &&
                  s.standings.length > 1
              ? 1
              : 0),
    );

    final next = AchievementCatalog.applyUnlocks(
      state.copyWith(
        stats: nextStats,
        daily: dailyState,
        ghosts: nextGhosts,
        bestTimes: nextBestTimes,
        personalBests: nextPersonal,
        tutorialDone: nextTutorialDone,
        seen: nextSeen,
      ),
    );
    state = next;
    // Await persistence so a quick app switch/kill cannot drop the PB.
    await ref.read(storageServiceProvider).saveProfile(next);
    return (savedGhost: savedGhost, challenge: challengeSummary);
  }
}

final profileProvider = NotifierProvider<ProfileNotifier, PlayerProfile>(
  () => ProfileNotifier(),
);

final selectedCharacterProvider = Provider<CharacterDef>((ref) {
  final id = ref.watch(profileProvider.select((p) => p.charId));
  return CharacterCatalog.byId(id);
});

final selectedMapIdProvider = NotifierProvider<_StringNotifier, String>(
  () => _StringNotifier('first-run'),
);

class _StringNotifier extends Notifier<String> {
  _StringNotifier(this._initial);
  final String _initial;

  @override
  String build() => _initial;

  void select(String id) => state = id;
}

final selectedMapProvider = Provider<MapDef>((ref) {
  final id = ref.watch(selectedMapIdProvider);
  return MapCatalog.byId(id);
});

// -----------------------------------------------------------------------------
// Settings State
// -----------------------------------------------------------------------------

class SettingsNotifier extends Notifier<GameSettings> {
  @override
  GameSettings build() => ref.read(storageServiceProvider).loadSettings();

  void toggleSound() =>
      _save(state.copyWith(soundEnabled: !state.soundEnabled));

  void setSoundEnabled(bool value) =>
      _save(state.copyWith(soundEnabled: value));

  void setMusic(double value) =>
      _save(state.copyWith(music: value.clamp(0.0, 1.0)));

  void setSfx(double value) =>
      _save(state.copyWith(sfx: value.clamp(0.0, 1.0)));

  void setQuality(Quality q) => _save(state.copyWith(quality: q));

  void setHaptics(bool value) => _save(state.copyWith(haptics: value));

  void setLeftHanded(bool value) => _save(state.copyWith(leftHanded: value));

  void setColourAssist(bool value) =>
      _save(state.copyWith(colourAssist: value));

  void bindKey(ControlAction action, String code) {
    final nextKeys = Map<ControlAction, String?>.from(state.keys);
    for (final a in ControlAction.values) {
      if (nextKeys[a] == code) nextKeys[a] = null;
    }
    nextKeys[action] = code;
    _save(state.copyWith(keys: nextKeys));
  }

  void resetKeys() {
    _save(
      state.copyWith(
        keys: const <ControlAction, String?>{
          ControlAction.flip: null,
          ControlAction.sprint: null,
          ControlAction.skill: null,
        },
      ),
    );
  }

  void _save(GameSettings next) {
    state = next;
    ref.read(storageServiceProvider).saveSettings(next);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, GameSettings>(
  () => SettingsNotifier(),
);

// -----------------------------------------------------------------------------
// Race Setup, Active Session Preview, Cup & Match Results State
// -----------------------------------------------------------------------------

class RaceSessionState {
  const RaceSessionState({
    this.config = const RaceConfig(),
    this.seed = 20261204,
    this.isDaily = false,
    this.label,
    this.cup,
    this.standings = const <StandingRow>[],
    this.raceTime = 84.62,
    this.perfects = 6,
    this.hasGhost = false,
    this.newGhost = false,
    this.dailyChallenge,
    this.lessons,
    this.showWelcomeOnMenu = false,
  });

  final RaceConfig config;
  final int seed;
  final bool isDaily;
  final String? label;
  final CupState? cup;
  final List<StandingRow> standings;
  final double raceTime;
  final int perfects;
  final bool hasGhost;
  final bool newGhost;
  final ({String text, bool done})? dailyChallenge;
  final ({int done, int total, List<String> missed})? lessons;
  final bool showWelcomeOnMenu;

  RaceSessionState copyWith({
    RaceConfig? config,
    int? seed,
    bool? isDaily,
    String? label,
    bool clearLabel = false,
    CupState? cup,
    bool clearCup = false,
    List<StandingRow>? standings,
    double? raceTime,
    int? perfects,
    bool? hasGhost,
    bool? newGhost,
    ({String text, bool done})? dailyChallenge,
    bool clearDailyChallenge = false,
    ({int done, int total, List<String> missed})? lessons,
    bool clearLessons = false,
    bool? showWelcomeOnMenu,
  }) {
    return RaceSessionState(
      config: config ?? this.config,
      seed: seed ?? this.seed,
      isDaily: isDaily ?? this.isDaily,
      label: clearLabel ? null : (label ?? this.label),
      cup: clearCup ? null : (cup ?? this.cup),
      standings: standings ?? this.standings,
      raceTime: raceTime ?? this.raceTime,
      perfects: perfects ?? this.perfects,
      hasGhost: hasGhost ?? this.hasGhost,
      newGhost: newGhost ?? this.newGhost,
      dailyChallenge: clearDailyChallenge
          ? null
          : (dailyChallenge ?? this.dailyChallenge),
      lessons: clearLessons ? null : (lessons ?? this.lessons),
      showWelcomeOnMenu: showWelcomeOnMenu ?? this.showWelcomeOnMenu,
    );
  }
}

class RaceSessionNotifier extends Notifier<RaceSessionState> {
  @override
  RaceSessionState build() {
    final p = ref.read(profileProvider);
    final initialConfig = RaceConfig(
      characterId: p.charId,
      nickname: p.nickname,
    );
    return RaceSessionState(
      config: initialConfig,
      standings: defaultPreviewStandings(initialConfig),
    );
  }

  void updateConfig(RaceConfig config) {
    state = state.copyWith(config: config);
  }

  void startConfiguredRace(
    RaceConfig config, {
    bool isDaily = false,
    String? label,
    CupState? cup,
    int? seed,
  }) {
    final profile = ref.read(profileProvider);
    final storedGhost = config.mode == GameMode.solo
        ? profile.ghostFor(config.mapId, config.length, config.track)
        : null;
    final useSeed =
        seed ??
        ((config.useGhost && storedGhost != null)
            ? storedGhost.seed
            : nextMatchSeed());
    if (config.mode != GameMode.tutorial) {
      ref.read(profileProvider.notifier).recordLastRace(config);
    }
    state = state.copyWith(
      config: config,
      seed: useSeed,
      isDaily: isDaily,
      label:
          label ??
          (config.useGhost && storedGhost != null ? 'Ghost race' : null),
      clearLabel: label == null && !(config.useGhost && storedGhost != null),
      cup: cup,
      clearCup: cup == null && config.mode != GameMode.tournament,
      standings: defaultPreviewStandings(config),
      hasGhost: storedGhost != null,
      newGhost: false,
      clearDailyChallenge: true,
      clearLessons: true,
      showWelcomeOnMenu: false,
    );
  }

  void startGhostRace() {
    final cfg = state.config;
    final g = ref
        .read(profileProvider)
        .ghostFor(cfg.mapId, cfg.length, cfg.track);
    if (g == null) {
      startConfiguredRace(cfg);
      return;
    }
    startConfiguredRace(
      cfg.copyWith(
        mode: GameMode.solo,
        mapId: g.mapId,
        length: g.length,
        track: g.track,
        useGhost: true,
      ),
      seed: g.seed,
      label: 'Ghost race',
    );
  }

  Future<void> recordRaceSummary(RaceSummary summary) async {
    final wasTutorialDone = ref.read(profileProvider).tutorialDone;
    CupState? nextCup = state.cup;
    var cupWon = false;
    if (summary.mode == GameMode.tournament && nextCup != null) {
      nextCup = nextCup.scoreRace(summary.standings);
      cupWon =
          nextCup.isOver &&
          nextCup.table.isNotEmpty &&
          nextCup.table.first.isPlayer;
    }
    final res = await ref
        .read(profileProvider.notifier)
        .recordMatchResult(summary, isDaily: state.isDaily, cupWon: cupWon);
    final isNowTutorialDone = ref.read(profileProvider).tutorialDone;
    final profile = ref.read(profileProvider);
    final hasGhost =
        summary.mode == GameMode.solo &&
        profile.ghostFor(summary.mapId, summary.length, summary.track) != null;
    state = state.copyWith(
      standings: summary.standings,
      cup: nextCup,
      raceTime: summary.time,
      perfects: summary.perfects,
      hasGhost: hasGhost,
      newGhost: res.savedGhost,
      dailyChallenge: res.challenge,
      clearDailyChallenge: res.challenge == null,
      lessons: summary.lessons,
      clearLessons: summary.lessons == null,
      showWelcomeOnMenu:
          summary.mode == GameMode.tutorial &&
          !wasTutorialDone &&
          isNowTutorialDone,
    );
  }

  void consumeWelcomeNoticeFlag() {
    if (state.showWelcomeOnMenu) {
      state = state.copyWith(showWelcomeOnMenu: false);
    }
  }

  void startDaily() {
    final p = ref.read(profileProvider);
    final cfg = RaceConfig(
      mode: GameMode.solo,
      mapId: ProfileCatalog.dailyMap(),
      aiCount: 5,
      difficulty: Difficulty.normal,
      length: RaceLength.standard,
      nickname: p.nickname,
      characterId: p.charId,
    );
    startConfiguredRace(
      cfg,
      isDaily: true,
      label: 'Daily run',
      seed: ProfileCatalog.dailySeed(),
    );
  }

  void startTutorial() {
    final p = ref.read(profileProvider);
    final cfg = RaceConfig(
      mode: GameMode.tutorial,
      mapId: 'first-run',
      aiCount: 1,
      difficulty: Difficulty.easy,
      length: RaceLength.standard,
      track: TrackLevel.normal,
      style: RaceStyle.arcade,
      skills: true,
      rules: RuleSet.classic,
      nickname: p.nickname,
      characterId: p.charId,
    );
    startConfiguredRace(cfg, label: 'Tutorial');
  }

  void startCup(RaceConfig setup) {
    final seed = setup.nameSeed ?? nextMatchSeed();
    final cup = CupState.create(seed);
    final firstCfg = setup.copyWith(
      mode: GameMode.tournament,
      mapId: cup.maps.first,
      rules: RuleSet.classic,
      nameSeed: seed,
    );
    startConfiguredRace(
      firstCfg,
      cup: cup,
      label: 'Cup race 1 of ${CupState.totalRaces}',
    );
  }

  void restartCurrentRace() {
    if (state.isDaily) {
      startConfiguredRace(
        state.config,
        isDaily: true,
        label: state.label ?? 'Daily run',
        seed: state.seed,
      );
      return;
    }
    startConfiguredRace(state.config, cup: state.cup, label: state.label);
  }

  void completePreviewResults({required bool playerWon}) {
    final cfg = state.config;
    final rows = defaultPreviewStandings(cfg, playerFirst: playerWon);
    CupState? nextCup = state.cup;
    if (cfg.mode == GameMode.tournament && nextCup != null) {
      nextCup = nextCup.scoreRace(rows);
    }
    state = state.copyWith(
      standings: rows,
      cup: nextCup,
      raceTime: playerWon ? 81.37 : 84.62,
      perfects: playerWon ? 7 : 4,
      dailyChallenge: state.isDaily
          ? (text: ProfileCatalog.dailyChallenge().text, done: playerWon)
          : null,
      clearDailyChallenge: !state.isDaily,
    );
  }

  void advanceCupOrReplay() {
    final cup = state.cup;
    if (state.config.mode == GameMode.tournament && cup != null) {
      if (cup.isOver) {
        startCup(state.config.copyWith(clearNameSeed: true));
      } else {
        final nextCfg = state.config.copyWith(mapId: cup.maps[cup.round]);
        startConfiguredRace(
          nextCfg,
          cup: cup,
          label: 'Cup race ${cup.round + 1} of ${CupState.totalRaces}',
        );
      }
      return;
    }
    if (state.isDaily) {
      startDaily();
      return;
    }
    startConfiguredRace(state.config);
  }

  int nextMatchSeed() {
    final storage = ref.read(storageServiceProvider);
    final seed = generateMatchSeed(lastSeed: storage.loadLastSeed());
    storage.saveLastSeed(seed);
    return seed;
  }

  static int newMatchSeed({int? lastSeed}) =>
      generateMatchSeed(lastSeed: lastSeed);

  static List<StandingRow> defaultPreviewStandings(
    RaceConfig config, {
    bool playerFirst = false,
  }) {
    final playerChar = CharacterCatalog.byId(config.characterId);
    final others = CharacterCatalog.all
        .where((c) => c.id != playerChar.id)
        .toList();
    final aiCount = config.mode == GameMode.practice
        ? 0
        : config.mode == GameMode.tutorial
        ? 1
        : config.aiCount.clamp(1, 7);

    final bots = <({String id, String name, String charId})>[
      for (var i = 0; i < aiCount; i++)
        (
          id: 'ai-$i',
          name: config.mode == GameMode.tutorial
              ? 'Bolt'
              : const <String>[
                  'Tala',
                  'Kidlat',
                  'Alon',
                  'Bolt',
                  'Ulan',
                  'Dagat',
                  'Sinag',
                ][i % 7],
          charId: others[i % others.length].id,
        ),
    ];

    final rows = <StandingRow>[];
    if (aiCount == 0) {
      rows.add(
        StandingRow(
          id: 'you',
          name: config.nickname,
          charId: playerChar.id,
          isPlayer: true,
          isAi: false,
          position: 1,
          finished: true,
          finishTime: 78.40,
          eliminated: false,
          distance: 497,
          switches: 64,
          deaths: 0,
          perfects: 5,
        ),
      );
      return rows;
    }

    final total = aiCount + 1;
    final playerPos = playerFirst ? 1 : (total >= 2 ? 2 : 1);
    var botIdx = 0;
    for (var pos = 1; pos <= total; pos++) {
      final isYou = pos == playerPos;
      if (isYou) {
        rows.add(
          StandingRow(
            id: 'you',
            name: config.nickname,
            charId: playerChar.id,
            isPlayer: true,
            isAi: false,
            position: pos,
            finished: true,
            finishTime: playerFirst ? 81.37 : 84.62,
            eliminated: false,
            distance: 497,
            switches: 71,
            deaths: playerFirst ? 0 : 1,
            points: pos <= CupState.tournamentPoints.length
                ? CupState.tournamentPoints[pos - 1]
                : 0,
            perfects: playerFirst ? 7 : 6,
          ),
        );
      } else {
        final b = bots[botIdx++];
        final finished = pos <= total - 1 || total <= 2;
        rows.add(
          StandingRow(
            id: b.id,
            name: b.name,
            charId: b.charId,
            isPlayer: false,
            isAi: true,
            position: pos,
            finished: finished,
            finishTime: finished ? 80.50 + pos * 2.15 : null,
            eliminated: config.mode == GameMode.endless && pos > 2,
            distance: finished ? 497 : 412,
            switches: 60 + pos * 4,
            deaths: pos - 1,
            points: pos <= CupState.tournamentPoints.length
                ? CupState.tournamentPoints[pos - 1]
                : 0,
            perfects: 3,
          ),
        );
      }
    }
    return rows;
  }
}

final raceSessionProvider =
    NotifierProvider<RaceSessionNotifier, RaceSessionState>(
      () => RaceSessionNotifier(),
    );

// -----------------------------------------------------------------------------
// Live Multiplayer & Server State (Phase 5B.6 Native LAN + Online WSS)
// -----------------------------------------------------------------------------

final roomControllerProvider = Provider<RoomController>((ref) {
  final room = RoomController();
  ref.onDispose(room.dispose);
  return room;
});

class LobbyUiState {
  const LobbyUiState({
    this.view = LobbyView.menu,
    this.roomStatus = RoomStatus.idle,
    this.connectionMode = ConnectionMode.lan,
    this.roomCode = '',
    this.joinCode = '',
    this.lanIp = '',
    this.lanPort = NetworkDefaults.defaultNativeLanPort,
    this.allowAlternativePort = true,
    this.enableUdpDiscovery = true,
    this.useExternalRelay = false,
    this.isHost = true,
    this.ready = false,
    this.votedRematch = false,
    this.rematchVotes = 0,
    this.racing = false,
    this.reconnecting = false,
    this.ping,
    this.quality,
    this.away = const <String>[],
    this.errorMessage = '',
    this.closedReason,
    this.members = const <LobbyMember>[],
    this.settings = const RoomSettingsModel(),
    this.serverConfig = const ServerConfigModel(),
    this.health,
    this.checkingHealth = false,
    this.localAddresses = const <LanAddressInfo>[],
    this.scanningAddresses = false,
    this.boundPort,
    this.usedAlternativePort = false,
    this.primaryJoinAddress,
    this.wsEndpoint,
    this.discoveredRooms = const <LanDiscoveredRoom>[],
    this.scanningDiscovery = false,
  });

  final LobbyView view;
  final RoomStatus roomStatus;
  final ConnectionMode connectionMode;
  final String roomCode;
  final String joinCode;
  final String lanIp;
  final int lanPort;
  final bool allowAlternativePort;
  final bool enableUdpDiscovery;
  final bool useExternalRelay;
  final bool isHost;
  final bool ready;
  final bool votedRematch;
  final int rematchVotes;
  final bool racing;
  final bool reconnecting;
  final int? ping;
  final ConnectionQuality? quality;
  final List<String> away;
  final String errorMessage;
  final String? closedReason;
  final List<LobbyMember> members;
  final RoomSettingsModel settings;
  final ServerConfigModel serverConfig;
  final ServerHealthModel? health;
  final bool checkingHealth;
  final List<LanAddressInfo> localAddresses;
  final bool scanningAddresses;
  final int? boundPort;
  final bool usedAlternativePort;
  final String? primaryJoinAddress;
  final String? wsEndpoint;
  final List<LanDiscoveredRoom> discoveredRooms;
  final bool scanningDiscovery;

  bool get allReady => members.every((m) => m.isHost || m.ready);

  bool get canStartRace =>
      isHost &&
      roomStatus == RoomStatus.lobby &&
      !racing &&
      members.length >= 2 &&
      allReady;

  LobbyUiState copyWith({
    LobbyView? view,
    RoomStatus? roomStatus,
    ConnectionMode? connectionMode,
    String? roomCode,
    String? joinCode,
    String? lanIp,
    int? lanPort,
    bool? allowAlternativePort,
    bool? enableUdpDiscovery,
    bool? useExternalRelay,
    bool? isHost,
    bool? ready,
    bool? votedRematch,
    int? rematchVotes,
    bool? racing,
    bool? reconnecting,
    int? ping,
    bool clearPing = false,
    ConnectionQuality? quality,
    bool clearQuality = false,
    List<String>? away,
    String? errorMessage,
    String? closedReason,
    bool clearClosedReason = false,
    List<LobbyMember>? members,
    RoomSettingsModel? settings,
    ServerConfigModel? serverConfig,
    ServerHealthModel? health,
    bool clearHealth = false,
    bool? checkingHealth,
    List<LanAddressInfo>? localAddresses,
    bool? scanningAddresses,
    int? boundPort,
    bool clearBoundPort = false,
    bool? usedAlternativePort,
    String? primaryJoinAddress,
    bool clearPrimaryJoinAddress = false,
    String? wsEndpoint,
    bool clearWsEndpoint = false,
    List<LanDiscoveredRoom>? discoveredRooms,
    bool? scanningDiscovery,
  }) {
    return LobbyUiState(
      view: view ?? this.view,
      roomStatus: roomStatus ?? this.roomStatus,
      connectionMode: connectionMode ?? this.connectionMode,
      roomCode: roomCode ?? this.roomCode,
      joinCode: joinCode ?? this.joinCode,
      lanIp: lanIp ?? this.lanIp,
      lanPort: lanPort ?? this.lanPort,
      allowAlternativePort: allowAlternativePort ?? this.allowAlternativePort,
      enableUdpDiscovery: enableUdpDiscovery ?? this.enableUdpDiscovery,
      useExternalRelay: useExternalRelay ?? this.useExternalRelay,
      isHost: isHost ?? this.isHost,
      ready: ready ?? this.ready,
      votedRematch: votedRematch ?? this.votedRematch,
      rematchVotes: rematchVotes ?? this.rematchVotes,
      racing: racing ?? this.racing,
      reconnecting: reconnecting ?? this.reconnecting,
      ping: clearPing ? null : (ping ?? this.ping),
      quality: clearQuality ? null : (quality ?? this.quality),
      away: away ?? this.away,
      errorMessage: errorMessage ?? this.errorMessage,
      closedReason: clearClosedReason
          ? null
          : (closedReason ?? this.closedReason),
      members: members ?? this.members,
      settings: settings ?? this.settings,
      serverConfig: serverConfig ?? this.serverConfig,
      health: clearHealth ? null : (health ?? this.health),
      checkingHealth: checkingHealth ?? this.checkingHealth,
      localAddresses: localAddresses ?? this.localAddresses,
      scanningAddresses: scanningAddresses ?? this.scanningAddresses,
      boundPort: clearBoundPort ? null : (boundPort ?? this.boundPort),
      usedAlternativePort: usedAlternativePort ?? this.usedAlternativePort,
      primaryJoinAddress: clearPrimaryJoinAddress
          ? null
          : (primaryJoinAddress ?? this.primaryJoinAddress),
      wsEndpoint: clearWsEndpoint ? null : (wsEndpoint ?? this.wsEndpoint),
      discoveredRooms: discoveredRooms ?? this.discoveredRooms,
      scanningDiscovery: scanningDiscovery ?? this.scanningDiscovery,
    );
  }
}

class LobbyNotifier extends Notifier<LobbyUiState> {
  late RoomController _room;
  LanUdpDiscoveryScanner? _scanner;
  StreamSubscription<List<LanDiscoveredRoom>>? _scannerSub;
  int? _launchedRaceSeed;
  bool _disposed = false;

  @override
  LobbyUiState build() {
    _disposed = false;
    _room = ref.read(roomControllerProvider);
    _room.addListener(_onRoomChanged);

    ref.listen<PlayerProfile>(profileProvider, (prev, next) {
      if (prev?.nickname != next.nickname || prev?.charId != next.charId) {
        syncSelfProfile(next.nickname, next.charId);
      }
    });

    ref.onDispose(() {
      _disposed = true;
      _room.removeListener(_onRoomChanged);
      unawaited(stopDiscoveryScan());
    });

    final storage = ref.read(storageServiceProvider);
    var servers = storage.loadServers();
    if (servers.signal.trim().isEmpty) {
      final fallback = NetworkDefaults.defaultOnlineServerConfig(
        isWeb: kIsWeb,
        baseUri: kIsWeb ? Uri.base : null,
      );
      if (fallback.signal.isNotEmpty) {
        servers = fallback;
      }
    }

    final invite = kIsWeb ? NetworkDefaults.parseInviteLaunch(Uri.base) : null;
    var connectionMode = ConnectionMode.lan;
    var joinCode = '';
    if (invite != null) {
      if (invite.roomCode.isNotEmpty) joinCode = invite.roomCode;
      if (invite.connectionMode != null) {
        connectionMode = invite.connectionMode!;
      }
      if (invite.serverSignal != null) {
        final invSignal = invite.serverSignal!;
        final invHost = NetworkDefaults.splitHostAndPort(invSignal).host;
        final isOnlineInvite =
            connectionMode == ConnectionMode.internet ||
            NetworkDefaults.requiresTlsForOnline(invHost);
        servers = servers.copyWith(
          signal: invSignal,
          secure: invite.secure ?? (isOnlineInvite ? true : servers.secure),
        );
      }
    }

    final parsed = NetworkDefaults.splitHostAndPort(servers.signal);
    final initialPort = parsed.port ?? NetworkDefaults.defaultNativeLanPort;

    return LobbyUiState(
      connectionMode: connectionMode,
      joinCode: joinCode,
      lanIp: parsed.host,
      lanPort: initialPort,
      serverConfig: servers,
    );
  }

  void _onRoomChanged() {
    if (_disposed) return;
    final snap = _room.snapshot;

    LobbyView nextView = state.view;
    switch (snap.status) {
      case RoomStatus.idle:
        break;
      case RoomStatus.connecting:
        nextView = LobbyView.connecting;
        break;
      case RoomStatus.lobby:
        nextView = snap.isHost ? LobbyView.lobbyHost : LobbyView.lobbyGuest;
        break;
      case RoomStatus.error:
        nextView = LobbyView.error;
        break;
    }

    final selfMember = snap.members.where((m) => m.isSelf).firstOrNull;
    final votedRematch = snap.rematch.contains(snap.selfId);

    state = state.copyWith(
      view: nextView,
      roomStatus: snap.status,
      connectionMode: snap.network,
      roomCode: snap.code,
      isHost: snap.isHost,
      ready: selfMember?.ready ?? false,
      votedRematch: votedRematch,
      rematchVotes: snap.rematch.length,
      racing: snap.racing,
      reconnecting: snap.reconnecting,
      ping: snap.ping,
      clearPing: snap.ping == null,
      quality: snap.quality,
      clearQuality: snap.quality == null,
      away: snap.away,
      errorMessage: snap.error ?? state.errorMessage,
      closedReason: snap.closedReason,
      clearClosedReason: snap.closedReason == null,
      members: snap.members,
      settings: snap.settings,
      localAddresses: snap.localAddresses.isNotEmpty
          ? snap.localAddresses
          : state.localAddresses,
      boundPort: snap.boundPort,
      clearBoundPort: snap.boundPort == null,
      usedAlternativePort: snap.usedAlternativePort,
      primaryJoinAddress: snap.primaryJoinAddress,
      clearPrimaryJoinAddress: snap.primaryJoinAddress == null,
      wsEndpoint: snap.wsEndpoint,
      clearWsEndpoint: snap.wsEndpoint == null,
    );

    final nav = ref.read(navigationProvider);
    final inRaceOrResults =
        nav.screen == AppScreen.raceIntro ||
        nav.screen == AppScreen.raceCountdown ||
        nav.screen == AppScreen.raceHud ||
        nav.screen == AppScreen.pauseMenu ||
        nav.screen == AppScreen.spectator ||
        nav.screen == AppScreen.victory ||
        nav.screen == AppScreen.results;

    if (snap.status == RoomStatus.error && inRaceOrResults) {
      _launchedRaceSeed = null;
      ref.read(navigationProvider.notifier).goTo(AppScreen.connectionError);
      return;
    }

    final race = snap.race;
    if (snap.status == RoomStatus.lobby &&
        snap.racing &&
        race != null &&
        race.seed != _launchedRaceSeed) {
      _launchedRaceSeed = race.seed;
      unawaited(stopDiscoveryScan());
      final me = race.humans.where((h) => h.id == snap.selfId).firstOrNull;
      final profile = ref.read(profileProvider);
      final cfg = RaceConfig(
        mode: race.settings.mode,
        mapId: race.settings.mode == GameMode.endless
            ? 'endless-run'
            : race.settings.mapId,
        characterId: me?.charId ?? profile.charId,
        nickname: me?.name ?? profile.nickname,
        aiCount: race.bots.length,
        difficulty: race.settings.difficulty,
        length: race.settings.length,
        track: race.settings.track,
        skills: race.settings.skills,
        style: race.settings.style,
        isOnline: true,
        online: OnlineLineup(
          localId: snap.selfId,
          isHost: snap.isHost,
          humans: race.humans,
          bots: race.bots,
          startAt: race.startAt,
          genVersion: race.genVersion,
        ),
      );
      ref
          .read(raceSessionProvider.notifier)
          .startConfiguredRace(
            cfg,
            seed: race.seed,
            label: snap.network == ConnectionMode.lan
                ? 'LAN · ${snap.code}'
                : 'Online · ${snap.code}',
          );
      ref.read(navigationProvider.notifier).goTo(AppScreen.raceIntro);
    }
  }

  void setView(LobbyView view) {
    state = state.copyWith(view: view);
  }

  void setConnectionMode(ConnectionMode mode) {
    state = state.copyWith(connectionMode: mode);
  }

  void setLanIp(String ip) {
    final trimmed = ip.trim();
    final split = NetworkDefaults.splitHostAndPort(trimmed);
    state = state.copyWith(
      lanIp: trimmed,
      lanPort: split.port ?? state.lanPort,
      clearHealth: true,
    );
  }

  void setLanPort(int port) {
    final normalized = NetworkDefaults.normalizePort(
      port,
      fallback: NetworkDefaults.defaultNativeLanPort,
    );
    state = state.copyWith(lanPort: normalized, clearHealth: true);
  }

  void setAllowAlternativePort(bool value) {
    state = state.copyWith(allowAlternativePort: value);
  }

  void setEnableUdpDiscovery(bool value) {
    state = state.copyWith(enableUdpDiscovery: value);
  }

  void setUseExternalRelay(bool value) {
    state = state.copyWith(useExternalRelay: value);
  }

  void saveLanEndpoint() {
    final hostAndPort = NetworkDefaults.withNativeLanPort(
      state.lanIp,
      defaultPort: state.lanPort,
    );
    final nextServer = state.serverConfig.copyWith(
      signal: hostAndPort,
      secure: false,
    );
    ref.read(storageServiceProvider).saveServers(nextServer);
    state = state.copyWith(serverConfig: nextServer);
  }

  void saveServerConfig(ServerConfigModel cfg) {
    final normalizedSignal = cfg.secure
        ? cfg.signal.trim()
        : NetworkDefaults.withLanPort(
            cfg.signal,
            defaultPort: NetworkDefaults.defaultNativeLanPort,
          );
    final saved = cfg.copyWith(signal: normalizedSignal);
    ref.read(storageServiceProvider).saveServers(saved);
    final split = NetworkDefaults.splitHostAndPort(normalizedSignal);
    state = state.copyWith(
      serverConfig: saved,
      lanIp: split.host,
      lanPort: split.port ?? state.lanPort,
      clearHealth: true,
    );
  }

  void resetServers() {
    const defaults = ServerConfigModel();
    ref.read(storageServiceProvider).saveServers(defaults);
    state = state.copyWith(
      serverConfig: defaults,
      lanIp: '',
      lanPort: NetworkDefaults.defaultNativeLanPort,
      clearHealth: true,
    );
  }

  Future<void> checkServerHealth([ServerConfigModel? overrideConfig]) async {
    final cfg = overrideConfig ?? state.serverConfig;
    if (overrideConfig != null) {
      saveServerConfig(overrideConfig);
    }
    state = state.copyWith(checkingHealth: true);
    final result = await LanNetworkInfo.checkServerHealth(
      cfg,
      isLan: state.connectionMode == ConnectionMode.lan,
      defaultPort: state.connectionMode == ConnectionMode.lan
          ? NetworkDefaults.defaultNativeLanPort
          : 443,
    );
    if (_disposed) return;
    state = state.copyWith(health: result, checkingHealth: false);
  }

  Future<void> refreshLocalAddresses() async {
    state = state.copyWith(scanningAddresses: true);
    final addresses = await LanNetworkInfo.detectLocalIpv4Addresses();
    if (_disposed) return;
    final preferred = LanNetworkInfo.preferredLanAddress(addresses);
    final shouldFill = preferred != null &&
        (state.lanIp.trim().isEmpty ||
            addresses.every((a) => a.address != state.lanIp.trim()));
    state = state.copyWith(
      localAddresses: addresses,
      scanningAddresses: false,
      lanIp: shouldFill ? preferred.address : null,
    );
  }

  Future<void> startDiscoveryScan() async {
    if (!LanUdpDiscoveryScanner.isSupported) return;
    await stopDiscoveryScan();
    state = state.copyWith(scanningDiscovery: true);
    try {
      final scanner = await LanUdpDiscoveryScanner.start();
      if (_disposed) {
        await scanner.close();
        return;
      }
      _scanner = scanner;
      _scannerSub = scanner.roomsStream.listen((rooms) {
        if (!_disposed) {
          state = state.copyWith(discoveredRooms: rooms);
        }
      });
      await scanner.sendProbe();
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(scanningDiscovery: false);
      }
    }
  }

  Future<void> probeDiscoveryNow() async {
    if (_scanner != null) {
      await _scanner!.sendProbe();
    } else {
      await startDiscoveryScan();
    }
  }

  Future<void> stopDiscoveryScan() async {
    await _scannerSub?.cancel();
    _scannerSub = null;
    final old = _scanner;
    _scanner = null;
    if (old != null) {
      await old.close();
    }
    if (!_disposed) {
      state = state.copyWith(scanningDiscovery: false);
    }
  }

  void selectDiscoveredRoom(LanDiscoveredRoom room) {
    state = state.copyWith(
      lanIp: room.hostAddress,
      lanPort: room.wsPort,
      joinCode: room.roomCode,
    );
  }

  void setJoinCode(String raw) {
    final clean = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final trimmed = clean.length > 5 ? clean.substring(0, 5) : clean;
    state = state.copyWith(joinCode: trimmed);
  }

  Future<void> createRoom({bool loopbackOnly = false}) async {
    final p = ref.read(profileProvider);
    _launchedRaceSeed = null;
    await stopDiscoveryScan();

    final isLan = state.connectionMode == ConnectionMode.lan;
    final relayAddr = isLan
        ? NetworkDefaults.withNativeLanPort(
            state.lanIp.isNotEmpty ? state.lanIp : state.serverConfig.signal,
            defaultPort: state.lanPort,
          )
        : state.serverConfig.signal;

    await _room.createRoom(
      name: p.nickname,
      charId: p.charId,
      network: state.connectionMode,
      port: state.lanPort,
      allowAlternativePort: state.allowAlternativePort,
      enableUdpDiscovery: state.enableUdpDiscovery,
      externalRelayAddress: relayAddr,
      useExternalRelay: isLan ? state.useExternalRelay : true,
      loopbackOnly: loopbackOnly,
      initialSettings: state.settings,
    );
  }

  Future<void> joinRoom({
    String? overrideCode,
    String? overrideHostAddress,
    int? overridePort,
  }) async {
    final p = ref.read(profileProvider);
    _launchedRaceSeed = null;
    await stopDiscoveryScan();

    final code = overrideCode ?? state.joinCode;
    final rawHost =
        overrideHostAddress ??
        (state.connectionMode == ConnectionMode.lan
            ? (state.lanIp.isNotEmpty ? state.lanIp : state.serverConfig.signal)
            : state.serverConfig.signal);
    final port = overridePort ?? state.lanPort;

    if (state.connectionMode == ConnectionMode.lan &&
        rawHost.trim().isNotEmpty) {
      saveLanEndpoint();
    }

    await _room.joinRoom(
      rawCode: code,
      name: p.nickname,
      charId: p.charId,
      network: state.connectionMode,
      hostAddress: rawHost,
      defaultLanPort: port,
    );
  }

  bool startOnlineRace({bool requireTwoHumans = true}) {
    return _room.startRace(requireTwoHumans: requireTwoHumans);
  }

  Future<void> returnToMenu() async {
    _launchedRaceSeed = null;
    await stopDiscoveryScan();
    await _room.leaveRoom();
    state = state.copyWith(view: LobbyView.menu, clearClosedReason: true);
  }

  Future<void> retireAndLeave() async {
    _launchedRaceSeed = null;
    _room.retire();
    await _room.leaveRoom();
    state = state.copyWith(view: LobbyView.menu);
  }

  void clearErrorToJoin() {
    _room.clearError();
    state = state.copyWith(view: LobbyView.join);
  }

  void toggleReady() {
    _room.setReady(!state.ready);
  }

  void updateRoomSettings(RoomSettingsModel settings) {
    _room.updateSettings(settings);
    if (_room.snapshot.status == RoomStatus.idle) {
      state = state.copyWith(settings: settings);
    }
  }

  void syncSelfProfile(String name, String charId) {
    if (_room.snapshot.status == RoomStatus.lobby) {
      _room.updateProfile(name, charId);
    }
  }

  void voteRematch() {
    _room.voteRematch();
  }

  // Test/fallback helper to preview a connection error view cleanly.
  void showConnectionError(String message) {
    state = state.copyWith(view: LobbyView.error, errorMessage: message);
  }
}

final lobbyProvider = NotifierProvider<LobbyNotifier, LobbyUiState>(
  () => LobbyNotifier(),
);

final assetSummaryProvider =
    Provider<({int characters, int maps, int sfx, int music})>(
      (ref) => (
        characters: LutangaiAssets.characterIds.length,
        maps: LutangaiAssets.mapBackgroundFiles.length,
        sfx: LutangaiAssets.sfxIds.length,
        music: LutangaiAssets.musicTracks.length,
      ),
    );
