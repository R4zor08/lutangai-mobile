import 'enums.dart';

class OnlineRunner {
  const OnlineRunner({
    required this.id,
    required this.name,
    required this.charId,
  });

  final String id;
  final String name;
  final String charId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'charId': charId,
  };

  factory OnlineRunner.fromJson(Map<String, dynamic> json) => OnlineRunner(
    id: json['id'] as String,
    name: json['name'] as String,
    charId: json['charId'] as String,
  );
}

class OnlineLineup {
  const OnlineLineup({
    required this.localId,
    required this.isHost,
    required this.humans,
    required this.bots,
    this.startAt,
    this.genVersion,
  });

  final String localId;
  final bool isHost;
  final List<OnlineRunner> humans;
  final List<OnlineRunner> bots;
  final int? startAt;
  final String? genVersion;
}

class RaceConfig {
  const RaceConfig({
    this.mode = GameMode.solo,
    this.mapId = 'first-run',
    this.characterId = 'ember',
    this.nickname = 'Runner',
    this.aiCount = 5,
    this.difficulty = Difficulty.normal,
    this.length = RaceLength.standard,
    this.rules = RuleSet.classic,
    this.track = TrackLevel.normal,
    this.checkpoints = true,
    this.rounds = 3,
    this.nameSeed,
    this.practiceSpeed = 1.0,
    this.invincible = false,
    this.skills = true,
    this.style = RaceStyle.arcade,
    this.isOnline = false,
    this.useGhost = false,
    this.online,
  });

  final GameMode mode;
  final String mapId;
  final String characterId;
  final String nickname;
  final int aiCount;
  final Difficulty difficulty;
  final RaceLength length;
  final RuleSet rules;
  final TrackLevel track;
  final bool checkpoints;
  final int rounds;
  final int? nameSeed;
  final double practiceSpeed;
  final bool invincible;
  final bool skills;
  final RaceStyle style;
  final bool isOnline;
  final bool useGhost;
  final OnlineLineup? online;

  RaceConfig copyWith({
    GameMode? mode,
    String? mapId,
    String? characterId,
    String? nickname,
    int? aiCount,
    Difficulty? difficulty,
    RaceLength? length,
    RuleSet? rules,
    TrackLevel? track,
    bool? checkpoints,
    int? rounds,
    int? nameSeed,
    bool clearNameSeed = false,
    double? practiceSpeed,
    bool? invincible,
    bool? skills,
    RaceStyle? style,
    bool? isOnline,
    bool? useGhost,
    OnlineLineup? online,
    bool clearOnline = false,
  }) {
    return RaceConfig(
      mode: mode ?? this.mode,
      mapId: mapId ?? this.mapId,
      characterId: characterId ?? this.characterId,
      nickname: nickname ?? this.nickname,
      aiCount: aiCount ?? this.aiCount,
      difficulty: difficulty ?? this.difficulty,
      length: length ?? this.length,
      rules: rules ?? this.rules,
      track: track ?? this.track,
      checkpoints: checkpoints ?? this.checkpoints,
      rounds: rounds ?? this.rounds,
      nameSeed: clearNameSeed ? null : (nameSeed ?? this.nameSeed),
      practiceSpeed: practiceSpeed ?? this.practiceSpeed,
      invincible: invincible ?? this.invincible,
      skills: skills ?? this.skills,
      style: style ?? this.style,
      isOnline: isOnline ?? this.isOnline,
      useGhost: useGhost ?? this.useGhost,
      online: clearOnline ? null : (online ?? this.online),
    );
  }
}
