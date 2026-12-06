import 'package:flutter/material.dart';

import '../maps/map_catalog.dart';
import '../utilities/rng.dart';
import 'enums.dart';

class StandingRow {
  const StandingRow({
    required this.id,
    required this.name,
    required this.charId,
    required this.isPlayer,
    required this.isAi,
    required this.position,
    required this.finished,
    required this.finishTime,
    required this.eliminated,
    required this.distance,
    required this.switches,
    required this.deaths,
    this.points = 0,
    this.perfects = 0,
  });

  final String id;
  final String name;
  final String charId;
  final bool isPlayer;
  final bool isAi;
  final int position;
  final bool finished;
  final double? finishTime;
  final bool eliminated;
  final int distance;
  final int switches;
  final int deaths;
  final int points;
  final int perfects;
}

class CupTableRow {
  const CupTableRow({
    required this.id,
    required this.name,
    required this.charId,
    required this.isPlayer,
    required this.points,
    required this.gained,
  });

  final String id;
  final String name;
  final String charId;
  final bool isPlayer;
  final int points;
  final int gained;
}

class CupState {
  const CupState({
    required this.seed,
    required this.maps,
    this.round = 0,
    this.table = const <CupTableRow>[],
  });

  static const int totalRaces = 4;
  static const List<int> tournamentPoints = <int>[10, 8, 6, 5, 4, 3, 2, 1];

  final int seed;
  final List<String> maps;
  final int round;
  final List<CupTableRow> table;

  bool get isOver => round >= totalRaces;

  static CupState create(int seed) {
    final rng = DeterministicRng(seed);
    final pool = MapCatalog.raceMaps.map((m) => m.id).toList();
    pool.sort((_, _) => rng.next() < 0.5 ? -1 : 1);
    return CupState(
      seed: seed,
      maps: pool.take(totalRaces).toList(growable: false),
    );
  }

  CupState scoreRace(List<StandingRow> standings) {
    final map = <String, CupTableRow>{
      for (final row in table)
        row.id: CupTableRow(
          id: row.id,
          name: row.name,
          charId: row.charId,
          isPlayer: row.isPlayer,
          points: row.points,
          gained: 0,
        ),
    };
    for (final s in standings) {
      final basePoints =
          s.position >= 1 && s.position <= tournamentPoints.length
          ? tournamentPoints[s.position - 1]
          : s.points;
      final bonus = s.finished && s.deaths == 0 ? 1 : 0;
      final gained = (s.points > 0 ? s.points : basePoints) + bonus;
      final prev = map[s.id];
      map[s.id] = CupTableRow(
        id: s.id,
        name: s.name,
        charId: s.charId,
        isPlayer: s.isPlayer,
        points: (prev?.points ?? 0) + gained,
        gained: gained,
      );
    }
    final sorted = map.values.toList()
      ..sort((a, b) {
        final cmp = b.points.compareTo(a.points);
        if (cmp != 0) return cmp;
        if (a.isPlayer != b.isPlayer) return a.isPlayer ? -1 : 1;
        return a.name.compareTo(b.name);
      });
    return CupState(seed: seed, maps: maps, round: round + 1, table: sorted);
  }
}

class LiveRunner {
  const LiveRunner({
    required this.id,
    required this.name,
    required this.charId,
    required this.color,
    required this.isPlayer,
    required this.isHuman,
    required this.progress,
    required this.gapMeters,
    required this.finished,
    required this.eliminated,
    required this.dead,
  });

  final String id;
  final String name;
  final String charId;
  final Color color;
  final bool isPlayer;
  final bool isHuman;
  final double progress;
  final int gapMeters;
  final bool finished;
  final bool eliminated;
  final bool dead;
}

class LiveTick {
  const LiveTick({
    required this.time,
    required this.kmh,
    required this.progress,
    required this.distance,
    required this.position,
    required this.racers,
    required this.endless,
    required this.field,
  });

  final double time;
  final int kmh;
  final double progress;
  final int distance;
  final int position;
  final int racers;
  final bool endless;
  final List<LiveRunner> field;
}

class HudRacer {
  const HudRacer({
    required this.id,
    required this.name,
    required this.charId,
    required this.color,
    required this.isPlayer,
    required this.isHuman,
    required this.progress,
    this.gapMeters = 0,
    this.dead = false,
    this.finished = false,
    this.finishTime,
    this.eliminated = false,
    this.emoteText,
    this.lives,
    this.place,
  });

  final String id;
  final String name;
  final String charId;
  final Color color;
  final bool isPlayer;
  final bool isHuman;
  final double progress;
  final int gapMeters;
  final bool dead;
  final bool finished;
  final double? finishTime;
  final bool eliminated;
  final String? emoteText;
  /// Remaining competitive lives (null in Practice/Tutorial).
  final int? lives;
  /// 1-based live rank among the field.
  final int? place;

  HudRacer copyWith({
    double? progress,
    int? gapMeters,
    bool? dead,
    bool? finished,
    double? finishTime,
    bool? eliminated,
    String? emoteText,
    bool clearEmote = false,
    int? lives,
    int? place,
  }) {
    return HudRacer(
      id: id,
      name: name,
      charId: charId,
      color: color,
      isPlayer: isPlayer,
      isHuman: isHuman,
      progress: progress ?? this.progress,
      gapMeters: gapMeters ?? this.gapMeters,
      dead: dead ?? this.dead,
      finished: finished ?? this.finished,
      finishTime: finishTime ?? this.finishTime,
      eliminated: eliminated ?? this.eliminated,
      emoteText: clearEmote ? null : (emoteText ?? this.emoteText),
      lives: lives ?? this.lives,
      place: place ?? this.place,
    );
  }
}

class LessonInfo {
  const LessonInfo({
    required this.index,
    required this.total,
    required this.title,
    required this.text,
    this.goal,
    this.done = false,
  });

  final int index;
  final int total;
  final String title;
  final String text;
  final String? goal;
  final bool done;
}

class HudCallout {
  const HudCallout({required this.text, required this.tone});
  final String text;
  final String tone; // 'accent' | 'good' | 'bad'
}

class HudBanner {
  const HudBanner({
    required this.text,
    this.sub,
    this.big = false,
    this.isDanger = false,
    this.isAccent = false,
  });

  final String text;
  final String? sub;
  final bool big;
  final bool isDanger;
  final bool isAccent;
}

class HudState {
  const HudState({
    required this.phase,
    required this.lights,
    required this.time,
    required this.position,
    required this.racers,
    required this.progress,
    required this.distance,
    required this.kmh,
    required this.field,
    this.rules = RuleSet.classic,
    this.endless = false,
    this.lives,
    this.maxLives = 3,
    this.meter = 0.0,
    this.sprintReady = false,
    this.overdriveReady = false,
    this.sprinting = false,
    this.overdrive = false,
    this.skills = true,
    this.unlockedSprint = true,
    this.unlockedSkill = true,
    this.skill,
    this.skillTarget,
    this.knockedUp = false,
    this.dead = false,
    this.respawnIn = 0.0,
    this.finishedPos,
    this.eliminated = false,
    this.shielded = false,
    this.danger = false,
    this.sprintFinish = false,
    this.canEmote = true,
    this.perfects = 0,
    this.knockIn,
    this.chaseGap,
    this.ghostGap,
    this.callout,
    this.banner,
    this.lesson,
    this.hintTitle,
    this.hintText,
  });

  final RacePhase phase;
  final int lights;
  final double time;
  final int position;
  final int racers;
  final double progress;
  final int distance;
  final int kmh;
  final List<HudRacer> field;
  final RuleSet rules;
  final bool endless;
  final int? lives;
  final int maxLives;
  final double meter;
  final bool sprintReady;
  final bool overdriveReady;
  final bool sprinting;
  final bool overdrive;
  final bool skills;
  final bool unlockedSprint;
  final bool unlockedSkill;
  final SkillKind? skill;
  final String? skillTarget;
  final bool knockedUp;
  final bool dead;
  final double respawnIn;
  final int? finishedPos;
  final bool eliminated;
  final bool shielded;
  final bool danger;
  final bool sprintFinish;
  final bool canEmote;
  final int perfects;
  final double? knockIn;
  final int? chaseGap;
  final int? ghostGap;
  final HudCallout? callout;
  final HudBanner? banner;
  final LessonInfo? lesson;
  final String? hintTitle;
  final String? hintText;
}

class LobbyMember {
  const LobbyMember({
    required this.id,
    required this.name,
    required this.charId,
    this.isHost = false,
    this.isSelf = false,
    this.ready = false,
    this.away = false,
    this.ping,
    this.quality,
  });

  final String id;
  final String name;
  final String charId;
  final bool isHost;
  final bool isSelf;
  final bool ready;
  final bool away;
  final int? ping;
  final ConnectionQuality? quality;

  LobbyMember copyWith({
    String? name,
    String? charId,
    bool? isHost,
    bool? isSelf,
    bool? ready,
    bool? away,
    int? ping,
    bool clearPing = false,
    ConnectionQuality? quality,
    bool clearQuality = false,
  }) {
    return LobbyMember(
      id: id,
      name: name ?? this.name,
      charId: charId ?? this.charId,
      isHost: isHost ?? this.isHost,
      isSelf: isSelf ?? this.isSelf,
      ready: ready ?? this.ready,
      away: away ?? this.away,
      ping: clearPing ? null : (ping ?? this.ping),
      quality: clearQuality ? null : (quality ?? this.quality),
    );
  }
}

class RoomSettingsModel {
  const RoomSettingsModel({
    this.mode = GameMode.solo,
    this.mapId = 'the-crossing',
    this.length = RaceLength.standard,
    this.bots = 1,
    this.difficulty = Difficulty.normal,
    this.track = TrackLevel.normal,
    this.skills = true,
    this.style = RaceStyle.arcade,
  });

  final GameMode mode;
  final String mapId;
  final RaceLength length;
  final int bots;
  final Difficulty difficulty;
  final TrackLevel track;
  final bool skills;
  final RaceStyle style;

  RoomSettingsModel copyWith({
    GameMode? mode,
    String? mapId,
    RaceLength? length,
    int? bots,
    Difficulty? difficulty,
    TrackLevel? track,
    bool? skills,
    RaceStyle? style,
  }) {
    return RoomSettingsModel(
      mode: mode ?? this.mode,
      mapId: mapId ?? this.mapId,
      length: length ?? this.length,
      bots: bots ?? this.bots,
      difficulty: difficulty ?? this.difficulty,
      track: track ?? this.track,
      skills: skills ?? this.skills,
      style: style ?? this.style,
    );
  }
}

class ServerConfigModel {
  const ServerConfigModel({
    this.signal = '',
    this.secure = false,
    this.stun = const <String>[
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
      'stun:global.stun.twilio.com:3478',
    ],
    this.turn = '',
  });

  final String signal;
  final bool secure;
  final List<String> stun;
  final String turn;

  ServerConfigModel copyWith({
    String? signal,
    bool? secure,
    List<String>? stun,
    String? turn,
  }) {
    return ServerConfigModel(
      signal: signal ?? this.signal,
      secure: secure ?? this.secure,
      stun: stun ?? this.stun,
      turn: turn ?? this.turn,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'signal': signal,
    'secure': secure,
    'stun': stun,
    'turn': turn,
  };

  factory ServerConfigModel.fromJson(Map<String, dynamic> json) {
    final rawStun = json['stun'] as List<dynamic>?;
    return ServerConfigModel(
      signal: json['signal'] as String? ?? '',
      secure: json['secure'] as bool? ?? false,
      stun:
          rawStun?.map((e) => e.toString()).toList(growable: false) ??
          const ServerConfigModel().stun,
      turn: json['turn'] as String? ?? '',
    );
  }
}

class ServerHealthModel {
  const ServerHealthModel({required this.ok, required this.message});

  final bool ok;
  final String message;
}
