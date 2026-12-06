import '../config/game_constants.dart';
import 'enums.dart';

class PlayerStats {
  const PlayerStats({
    this.races = 0,
    this.wins = 0,
    this.bestEndless = 0,
    this.switches = 0,
    this.perfects = 0,
    this.cupWins = 0,
    this.insane = 0,
    this.podiums = 0,
  });

  final int races;
  final int wins;
  final int bestEndless;
  final int switches;
  final int perfects;
  final int cupWins;
  final int insane;
  final int podiums;

  PlayerStats copyWith({
    int? races,
    int? wins,
    int? bestEndless,
    int? switches,
    int? perfects,
    int? cupWins,
    int? insane,
    int? podiums,
  }) {
    return PlayerStats(
      races: races ?? this.races,
      wins: wins ?? this.wins,
      bestEndless: bestEndless ?? this.bestEndless,
      switches: switches ?? this.switches,
      perfects: perfects ?? this.perfects,
      cupWins: cupWins ?? this.cupWins,
      insane: insane ?? this.insane,
      podiums: podiums ?? this.podiums,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'races': races,
    'wins': wins,
    'bestEndless': bestEndless,
    'switches': switches,
    'perfects': perfects,
    'cupWins': cupWins,
    'insane': insane,
    'podiums': podiums,
  };

  factory PlayerStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PlayerStats();
    return PlayerStats(
      races: (json['races'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      bestEndless: (json['bestEndless'] as num?)?.toInt() ?? 0,
      switches: (json['switches'] as num?)?.toInt() ?? 0,
      perfects: (json['perfects'] as num?)?.toInt() ?? 0,
      cupWins: (json['cupWins'] as num?)?.toInt() ?? 0,
      insane: (json['insane'] as num?)?.toInt() ?? 0,
      podiums: (json['podiums'] as num?)?.toInt() ?? 0,
    );
  }
}

class LastRaceChoice {
  const LastRaceChoice({
    required this.mode,
    required this.mapId,
    required this.length,
  });

  final GameMode mode;
  final String mapId;
  final RaceLength length;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mode': mode.name,
    'mapId': mapId,
    'length': length.name,
  };

  factory LastRaceChoice.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const LastRaceChoice(
        mode: GameMode.solo,
        mapId: 'first-run',
        length: RaceLength.standard,
      );
    }
    return LastRaceChoice(
      mode: GameMode.values.firstWhere(
        (m) => m.name == json['mode'],
        orElse: () => GameMode.solo,
      ),
      mapId: json['mapId'] as String? ?? 'first-run',
      length: RaceLength.values.firstWhere(
        (l) => l.name == json['length'],
        orElse: () => RaceLength.standard,
      ),
    );
  }
}

class GhostSample {
  const GhostSample(this.x, this.y, this.g);

  final double x;
  final double y;
  final int g;

  /// Positions are stored to 0.1 px (invisible at ghost playback speed) which
  /// keeps a full-length ghost small enough for `shared_preferences`.
  List<dynamic> toJson() => <dynamic>[_r1(x), _r1(y), g];

  static double _r1(double v) => (v * 10).round() / 10.0;

  factory GhostSample.fromJson(List<dynamic> list) => GhostSample(
    (list[0] as num).toDouble(),
    (list[1] as num).toDouble(),
    (list[2] as num).toInt() == -1 ? -1 : 1,
  );
}

class GhostSummary {
  const GhostSummary({
    required this.seed,
    required this.mapId,
    required this.length,
    required this.charId,
    required this.time,
    this.track = TrackLevel.normal,
    this.samples = const <GhostSample>[],
  });

  static const double step = 1.0 / 15.0;
  static const int maxSamples = 9000;

  final int seed;
  final String mapId;
  final RaceLength length;
  final String charId;
  final double time;
  final TrackLevel track;
  final List<GhostSample> samples;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'seed': seed,
    'mapId': mapId,
    'length': length.name,
    'charId': charId,
    'time': time,
    'track': track.name,
    'samples': samples.map((s) => s.toJson()).toList(growable: false),
  };

  factory GhostSummary.fromJson(Map<String, dynamic> json) {
    final rawSamples = json['samples'] is List
        ? json['samples'] as List<dynamic>
        : const <dynamic>[];
    final samples = <GhostSample>[];
    for (final e in rawSamples) {
      // jsonDecode nested arrays are List<dynamic> / List<Object?> — accept both.
      if (e is! List || e.length < 3) continue;
      try {
        samples.add(GhostSample.fromJson(List<dynamic>.from(e)));
      } catch (_) {
        // Skip a corrupt sample; keep the rest of the ghost.
      }
    }
    return GhostSummary(
      seed: (json['seed'] as num?)?.toInt() ?? 0,
      mapId: json['mapId'] as String? ?? 'first-run',
      length: RaceLength.values.firstWhere(
        (l) => l.name == json['length'],
        orElse: () => RaceLength.standard,
      ),
      charId: json['charId'] as String? ?? 'ember',
      time: (json['time'] as num?)?.toDouble() ?? 0.0,
      track: TrackLevel.values.firstWhere(
        (t) => t.name == json['track'],
        orElse: () => TrackLevel.normal,
      ),
      samples: samples,
    );
  }
}

/// Lightweight personal-best row for the Leaderboards screen.
/// Independent of ghost sample payloads so a large/failed ghost write cannot
/// wipe the visible time after restart.
class PersonalBest {
  const PersonalBest({
    required this.time,
    required this.charId,
    required this.nickname,
    required this.recordedAt,
    required this.position,
    required this.mode,
    this.mapId = 'first-run',
    this.length = RaceLength.standard,
    this.track = TrackLevel.normal,
  });

  final double time;
  final String charId;
  final String nickname;
  final String recordedAt;
  final int position;
  final String mode;
  final String mapId;
  final RaceLength length;
  final TrackLevel track;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'time': time,
    'charId': charId,
    'nickname': nickname,
    'recordedAt': recordedAt,
    'position': position,
    'mode': mode,
    'mapId': mapId,
    'length': length.name,
    'track': track.name,
  };

  factory PersonalBest.fromJson(Map<String, dynamic> json) => PersonalBest(
    time: (json['time'] as num?)?.toDouble() ?? 0.0,
    charId: json['charId'] as String? ?? 'ember',
    nickname: json['nickname'] as String? ?? 'Runner',
    recordedAt: json['recordedAt'] as String? ?? '',
    position: (json['position'] as num?)?.toInt() ?? 0,
    mode: json['mode'] as String? ?? GameMode.solo.name,
    mapId: json['mapId'] as String? ?? 'first-run',
    length: RaceLength.values.firstWhere(
      (l) => l.name == json['length'],
      orElse: () => RaceLength.standard,
    ),
    track: TrackLevel.values.firstWhere(
      (t) => t.name == json['track'],
      orElse: () => TrackLevel.normal,
    ),
  );
}

class DailyRecord {
  const DailyRecord({
    this.date = '',
    this.best,
    this.done = false,
    this.streak = 0,
  });

  final String date;
  final double? best;
  final bool done;
  final int streak;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'date': date,
    'best': best,
    'done': done,
    'streak': streak,
  };

  factory DailyRecord.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DailyRecord();
    return DailyRecord(
      date: json['date'] as String? ?? '',
      best: (json['best'] as num?)?.toDouble(),
      done: json['done'] as bool? ?? false,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
    );
  }
}

class PlayerProfile {
  const PlayerProfile({
    this.charId = 'ember',
    this.nickname = 'Runner',
    this.last,
    this.stats = const PlayerStats(),
    this.ghosts = const <String, GhostSummary>{},
    this.bestTimes = const <String, double>{},
    this.personalBests = const <String, PersonalBest>{},
    this.daily = const DailyRecord(),
    this.outfits = const <String, String>{},
    this.tutorialDone = false,
    this.seen = const <String>[],
    this.menuItem,
    this.achievements = const <String, String>{},
  });

  /// Unlocked achievement id -> ISO date it was first earned.
  final Map<String, String> achievements;

  final String charId;
  final String nickname;
  final LastRaceChoice? last;
  final PlayerStats stats;
  final Map<String, GhostSummary> ghosts;
  final Map<String, double> bestTimes;

  /// Leaderboard rows (time + identity). Survives even if ghost samples fail
  /// to persist under SharedPreferences size limits.
  final Map<String, PersonalBest> personalBests;
  final DailyRecord daily;
  final Map<String, String> outfits;
  final bool tutorialDone;
  final List<String> seen;
  final String? menuItem;

  bool hasSeen(String id) => seen.contains(id);

  bool get isDailyDoneToday =>
      daily.done && daily.date == ProfileCatalog.todayIso();

  static String ghostKey(
    String mapId,
    RaceLength length, [
    TrackLevel track = TrackLevel.normal,
  ]) => '$mapId:${length.name}:${track.name}:${GameConstants.genVersion}';

  /// Leaderboard / best-time key (no gen version — times outlive layout gens).
  static String bestKey(
    String mapId,
    RaceLength length, [
    TrackLevel track = TrackLevel.normal,
  ]) => '$mapId:${length.name}:${track.name}';

  GhostSummary? ghostFor(
    String mapId,
    RaceLength length, [
    TrackLevel track = TrackLevel.normal,
  ]) => ghosts[ghostKey(mapId, length, track)];

  PersonalBest? personalBestFor(
    String mapId,
    RaceLength length, [
    TrackLevel track = TrackLevel.normal,
  ]) => personalBests[bestKey(mapId, length, track)];

  OutfitDef wornOutfitFor(String runnerId) {
    final chosenId = outfits[runnerId];
    for (final o in ProfileCatalog.outfits) {
      if (o.id == chosenId && o.isUnlocked(stats)) return o;
    }
    return ProfileCatalog.outfits.first;
  }

  PlayerProfile copyWith({
    String? charId,
    String? nickname,
    LastRaceChoice? last,
    bool clearLast = false,
    Map<String, PersonalBest>? personalBests,
    PlayerStats? stats,
    Map<String, GhostSummary>? ghosts,
    Map<String, double>? bestTimes,
    DailyRecord? daily,
    Map<String, String>? outfits,
    bool? tutorialDone,
    List<String>? seen,
    String? menuItem,
    Map<String, String>? achievements,
  }) {
    return PlayerProfile(
      achievements: achievements ?? this.achievements,
      charId: charId ?? this.charId,
      nickname: nickname ?? this.nickname,
      last: clearLast ? null : (last ?? this.last),
      stats: stats ?? this.stats,
      ghosts: ghosts ?? this.ghosts,
      bestTimes: bestTimes ?? this.bestTimes,
      personalBests: personalBests ?? this.personalBests,
      daily: daily ?? this.daily,
      outfits: outfits ?? this.outfits,
      tutorialDone: tutorialDone ?? this.tutorialDone,
      seen: seen ?? this.seen,
      menuItem: menuItem ?? this.menuItem,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'charId': charId,
    'nickname': nickname,
    'last': last?.toJson(),
    'stats': stats.toJson(),
    'ghosts': ghosts.map((k, v) => MapEntry(k, v.toJson())),
    'bestTimes': bestTimes,
    'personalBests': personalBests.map((k, v) => MapEntry(k, v.toJson())),
    'daily': daily.toJson(),
    'outfits': outfits,
    'tutorialDone': tutorialDone,
    'seen': seen,
    'menuItem': menuItem,
    'achievements': achievements,
  };

  /// Tolerant decoding: one corrupt ghost / record never costs the player their
  /// nickname, character, stats or the rest of their saved data.
  factory PlayerProfile.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> asMap(Object? v) =>
        v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

    final rawGhosts = asMap(json['ghosts']);
    final rawBest = asMap(json['bestTimes']);
    final rawPersonal = asMap(json['personalBests']);
    final rawOutfits = asMap(json['outfits']);
    final rawAchievements = asMap(json['achievements']);
    final rawSeen = json['seen'] is List
        ? json['seen'] as List<dynamic>
        : const <dynamic>[];

    final ghosts = <String, GhostSummary>{};
    for (final e in rawGhosts.entries) {
      try {
        final v = e.value;
        if (v is Map) {
          ghosts[e.key] = GhostSummary.fromJson(Map<String, dynamic>.from(v));
        }
      } catch (_) {
        // Skip just this ghost.
      }
    }
    final bestTimes = <String, double>{};
    for (final e in rawBest.entries) {
      final v = e.value;
      if (v is num) bestTimes[e.key] = v.toDouble();
    }
    final personalBests = <String, PersonalBest>{};
    for (final e in rawPersonal.entries) {
      try {
        final v = e.value;
        if (v is Map) {
          personalBests[e.key] = PersonalBest.fromJson(
            Map<String, dynamic>.from(v),
          );
        }
      } catch (_) {
        // Skip corrupt row.
      }
    }
    // Migrate legacy bestTimes → personalBests when missing.
    for (final e in bestTimes.entries) {
      if (personalBests.containsKey(e.key)) continue;
      String charId = 'ember';
      final parts = e.key.split(':');
      if (parts.length >= 3) {
        for (final g in ghosts.values) {
          if (g.mapId == parts[0] &&
              g.length.name == parts[1] &&
              g.track.name == parts[2]) {
            charId = g.charId;
            break;
          }
        }
      }
      personalBests[e.key] = PersonalBest(
        time: e.value,
        charId: charId,
        nickname: json['nickname'] is String
            ? json['nickname'] as String
            : 'Runner',
        recordedAt: '',
        position: 0,
        mode: GameMode.solo.name,
        mapId: parts.isNotEmpty ? parts.first : 'first-run',
      );
    }

    String nick = json['nickname'] is String
        ? json['nickname'] as String
        : 'Runner';
    if (nick.trim().isEmpty) nick = 'Runner';

    return PlayerProfile(
      charId: json['charId'] is String ? json['charId'] as String : 'ember',
      nickname: nick,
      last: json['last'] is Map
          ? LastRaceChoice.fromJson(
              Map<String, dynamic>.from(json['last'] as Map),
            )
          : null,
      stats: PlayerStats.fromJson(
        json['stats'] is Map
            ? Map<String, dynamic>.from(json['stats'] as Map)
            : null,
      ),
      ghosts: ghosts,
      bestTimes: bestTimes,
      personalBests: personalBests,
      daily: DailyRecord.fromJson(
        json['daily'] is Map
            ? Map<String, dynamic>.from(json['daily'] as Map)
            : null,
      ),
      outfits: rawOutfits.map((k, v) => MapEntry(k, v.toString())),
      tutorialDone: json['tutorialDone'] as bool? ?? false,
      seen: rawSeen.map((e) => e.toString()).toList(growable: false),
      menuItem: json['menuItem'] as String?,
      achievements: rawAchievements.map((k, v) => MapEntry(k, v.toString())),
    );
  }
}

/// A locally-tracked achievement. Progress is derived from the persisted
/// profile; the first time the target is met the unlock date is stored in
/// `PlayerProfile.achievements` so it survives even if stats are later reset.
class AchievementDef {
  const AchievementDef({
    required this.id,
    required this.name,
    required this.description,
    required this.target,
    required this.current,
  });

  final String id;
  final String name;
  final String description;
  final int target;
  final int Function(PlayerProfile p) current;

  int progressFor(PlayerProfile p) {
    final c = current(p);
    return c < 0 ? 0 : c;
  }

  bool isMet(PlayerProfile p) => progressFor(p) >= target;
}

abstract final class AchievementCatalog {
  static final List<AchievementDef> all = <AchievementDef>[
    AchievementDef(
      id: 'first-steps',
      name: 'First steps',
      description: 'Finish the tutorial',
      target: 1,
      current: (p) => p.tutorialDone ? 1 : 0,
    ),
    AchievementDef(
      id: 'first-race',
      name: 'Off the line',
      description: 'Run your first race',
      target: 1,
      current: (p) => p.stats.races,
    ),
    AchievementDef(
      id: 'regular',
      name: 'Regular',
      description: 'Run 10 races',
      target: 10,
      current: (p) => p.stats.races,
    ),
    AchievementDef(
      id: 'first-win',
      name: 'Winner',
      description: 'Win a race',
      target: 1,
      current: (p) => p.stats.wins,
    ),
    AchievementDef(
      id: 'five-wins',
      name: 'On a roll',
      description: 'Win 5 races',
      target: 5,
      current: (p) => p.stats.wins,
    ),
    AchievementDef(
      id: 'podium-regular',
      name: 'Podium regular',
      description: 'Finish on the podium 10 times',
      target: 10,
      current: (p) => p.stats.podiums,
    ),
    AchievementDef(
      id: 'perfectionist',
      name: 'Perfectionist',
      description: 'Land 50 perfect flips',
      target: 50,
      current: (p) => p.stats.perfects,
    ),
    AchievementDef(
      id: 'flip-master',
      name: 'Flip master',
      description: 'Switch gravity 500 times',
      target: 500,
      current: (p) => p.stats.switches,
    ),
    AchievementDef(
      id: 'insane',
      name: 'Insane',
      description: 'Finish an Insane track',
      target: 1,
      current: (p) => p.stats.insane,
    ),
    AchievementDef(
      id: 'cup-champion',
      name: 'Cup champion',
      description: 'Win a points cup',
      target: 1,
      current: (p) => p.stats.cupWins,
    ),
    AchievementDef(
      id: 'endless-500',
      name: 'Long haul',
      description: 'Survive 500 m in Endless',
      target: 500,
      current: (p) => p.stats.bestEndless,
    ),
    AchievementDef(
      id: 'ghost-hunter',
      name: 'Ghost maker',
      description: 'Save a personal-best ghost',
      target: 1,
      current: (p) => p.ghosts.length,
    ),
    AchievementDef(
      id: 'daily-streak',
      name: 'Daily habit',
      description: 'Reach a 3-day daily-run streak',
      target: 3,
      current: (p) => p.daily.streak,
    ),
  ];

  static AchievementDef? byId(String id) {
    for (final a in all) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Ids met by [p] that are not recorded as unlocked yet.
  static List<String> newlyUnlocked(PlayerProfile p) => <String>[
    for (final a in all)
      if (!p.achievements.containsKey(a.id) && a.isMet(p)) a.id,
  ];

  /// Returns [p] with every newly met achievement stamped with [today].
  static PlayerProfile applyUnlocks(PlayerProfile p, [String? today]) {
    final fresh = newlyUnlocked(p);
    if (fresh.isEmpty) return p;
    final stamp = today ?? ProfileCatalog.todayIso();
    return p.copyWith(
      achievements: <String, String>{
        ...p.achievements,
        for (final id in fresh) id: stamp,
      },
    );
  }
}

class OutfitDef {
  const OutfitDef({
    required this.id,
    required this.name,
    required this.unlock,
    required this.isUnlocked,
    this.progress,
  });

  final String id;
  final String name;
  final String unlock;
  final bool Function(PlayerStats s) isUnlocked;
  final (int, int) Function(PlayerStats s)? progress;
}

class DailyChallengeDef {
  const DailyChallengeDef({
    required this.id,
    required this.text,
    required this.test,
  });

  final String id;
  final String text;
  final bool Function({
    required bool finished,
    required int position,
    required int deaths,
    required int perfects,
    required int field,
  })
  test;
}

abstract final class ProfileCatalog {
  static const List<String> dailyMaps = <String>[
    'the-crossing',
    'split-passage',
    'broken-grounds',
    'final-stretch',
    'first-run',
  ];

  static final List<DailyChallengeDef> challenges = <DailyChallengeDef>[
    DailyChallengeDef(
      id: 'clean',
      text: 'Finish without a single wipeout',
      test: ({
        required finished,
        required position,
        required deaths,
        required perfects,
        required field,
      }) => finished && deaths == 0,
    ),
    DailyChallengeDef(
      id: 'perfect',
      text: 'Land 6 perfect flips',
      test: ({
        required finished,
        required position,
        required deaths,
        required perfects,
        required field,
      }) => perfects >= 6,
    ),
    DailyChallengeDef(
      id: 'podium',
      text: 'Finish in the top 3',
      test: ({
        required finished,
        required position,
        required deaths,
        required perfects,
        required field,
      }) => finished && position <= 3,
    ),
    DailyChallengeDef(
      id: 'win',
      text: 'Win the daily run',
      test: ({
        required finished,
        required position,
        required deaths,
        required perfects,
        required field,
      }) => finished && position == 1,
    ),
    DailyChallengeDef(
      id: 'flawless',
      text: 'Finish with 3 perfect flips and no wipeouts',
      test: ({
        required finished,
        required position,
        required deaths,
        required perfects,
        required field,
      }) => finished && deaths == 0 && perfects >= 3,
    ),
  ];

  static final List<OutfitDef> outfits = <OutfitDef>[
    OutfitDef(
      id: 'classic',
      name: 'Classic',
      unlock: 'Always yours',
      isUnlocked: (_) => true,
    ),
    OutfitDef(
      id: 'shadow',
      name: 'Shadow',
      unlock: 'Run 10 races',
      isUnlocked: (s) => s.races >= 10,
      progress: (s) => (s.races, 10),
    ),
    OutfitDef(
      id: 'neon',
      name: 'Neon',
      unlock: 'Land 50 perfect flips',
      isUnlocked: (s) => s.perfects >= 50,
      progress: (s) => (s.perfects, 50),
    ),
    OutfitDef(
      id: 'gold',
      name: 'Gold',
      unlock: 'Win 5 races',
      isUnlocked: (s) => s.wins >= 5,
      progress: (s) => (s.wins, 5),
    ),
    OutfitDef(
      id: 'ruby',
      name: 'Ruby',
      unlock: 'Finish on the podium 10 times',
      isUnlocked: (s) => s.podiums >= 10,
      progress: (s) => (s.podiums, 10),
    ),
    OutfitDef(
      id: 'prism',
      name: 'Prism',
      unlock: 'Finish an Insane track',
      isUnlocked: (s) => s.insane >= 1,
      progress: (s) => (s.insane, 1),
    ),
    OutfitDef(
      id: 'champion',
      name: 'Champion',
      unlock: 'Win a points cup',
      isUnlocked: (s) => s.cupWins >= 1,
      progress: (s) => (s.cupWins, 1),
    ),
  ];

  static String todayIso([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static int dailySeed([String? date]) {
    final target = date ?? todayIso();
    var h = 2166136261;
    for (var i = 0; i < target.length; i++) {
      h ^= target.codeUnitAt(i);
      h = _imul32(h, 16777619);
    }
    return h & 0xFFFFFFFF;
  }

  static String dailyMap([String? date]) {
    final seed = dailySeed(date);
    return dailyMaps[seed % dailyMaps.length];
  }

  static DailyChallengeDef dailyChallenge([String? date]) {
    final seed = dailySeed(date);
    return challenges[(seed >> 3) % challenges.length];
  }

  static Duration timeToNextDay([DateTime? now]) {
    final d = now ?? DateTime.now();
    final next = DateTime(d.year, d.month, d.day + 1);
    return next.difference(d);
  }

  static int _imul32(int a, int b) {
    final aHi = (a >> 16) & 0xFFFF;
    final aLo = a & 0xFFFF;
    final bHi = (b >> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final lo = aLo * bLo;
    final mid = ((aHi * bLo + aLo * bHi) & 0xFFFF) << 16;
    return (lo + mid).toSigned(32);
  }
}
