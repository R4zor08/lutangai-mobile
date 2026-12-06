import 'dart:math' as math;

import '../characters/character_catalog.dart';
import '../config/game_constants.dart';
import '../maps/level.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/race_config_model.dart';
import '../models/race_ui_models.dart';
import '../utilities/rng.dart';

/// Protocol v3 constants, strict wire validation, InputGuard, clock sync,
/// and phase helpers matching `src/shared/net/protocol.ts`.
const int protocolVersion = 3;
const double lineupTimeSeconds = 2.6;
const double goAfterSeconds = 0.6 + 3 * 0.7;

const int inputTickLead = 10;
const int inputTickLag = 24;
const int inputMaxPerSec = 28;
const int inputStrikeLimit = 40;
const int maxSwitchRate = 12;
const double minKnockGap = 1.1;
const int stateStrikeLimit = 40;

const String roomCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

ConnectionQuality? qualityForPing(num? pingMs) {
  if (pingMs == null || !pingMs.isFinite) return null;
  if (pingMs <= 60) return ConnectionQuality.good;
  if (pingMs <= 140) return ConnectionQuality.fair;
  return ConnectionQuality.poor;
}

String normalizeRoomCode(String raw) {
  final upper = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return upper.length > 5 ? upper.substring(0, 5) : upper;
}

String cleanPlayerName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\u0000-\u001f]'), '').trim();
  if (cleaned.isEmpty) return 'Runner';
  return cleaned.length > 12 ? cleaned.substring(0, 12) : cleaned;
}

String cleanCharacterId(String id) {
  for (final c in CharacterCatalog.all) {
    if (c.id == id) return id;
  }
  return 'ember';
}

enum InputAction {
  switchGravity('switch'),
  sprint('sprint'),
  skill('skill'),
  emote('emote');

  const InputAction(this.wire);
  final String wire;

  static InputAction? fromWire(Object? raw) {
    for (final a in values) {
      if (a.wire == raw) return a;
    }
    return null;
  }
}

class BufferedInput {
  const BufferedInput({
    required this.seq,
    required this.tick,
    required this.action,
    this.emote,
  });

  final int seq;
  final int tick;
  final InputAction action;
  final int? emote;
}

class RacerAuthState {
  const RacerAuthState({
    required this.id,
    required this.x,
    required this.y,
    required this.vy,
    required this.g,
    required this.grounded,
    required this.airSwitch,
    required this.blocked,
    required this.blockedTime,
    required this.zoneX,
    required this.dead,
    required this.cause,
    required this.respawnTimer,
    required this.protect,
    required this.finished,
    required this.finishTime,
    required this.eliminated,
    required this.eliminatedAt,
    required this.bestX,
    required this.lastCheckpoint,
    required this.lastDeathCp,
    required this.cpDeaths,
    required this.switches,
    required this.deaths,
    required this.perfects,
    required this.boost,
    required this.meter,
    required this.sprint,
    required this.overdrive,
    required this.stumble,
    required this.padX,
    required this.orbX,
    required this.skill,
    required this.knock,
    required this.emote,
    required this.emoteN,
  });

  final String id;
  final double x;
  final double y;
  final double vy;
  final int g;
  final bool grounded;
  final bool airSwitch;
  final bool blocked;
  final double blockedTime;
  final double zoneX;
  final bool dead;
  final String cause; // '' | 'spike' | 'fall' | 'trapped'
  final double respawnTimer;
  final double protect;
  final bool finished;
  final double? finishTime;
  final bool eliminated;
  final double? eliminatedAt;
  final double bestX;
  final double lastCheckpoint;
  final double lastDeathCp;
  final int cpDeaths;
  final int switches;
  final int deaths;
  final int perfects;
  final double boost;
  final double meter;
  final double sprint;
  final bool overdrive;
  final double stumble;
  final double padX;
  final double orbX;
  final SkillKind? skill;
  final double knock;
  final int emote;
  final int emoteN;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'x': x,
    'y': y,
    'vy': vy,
    'g': g,
    'grounded': grounded,
    'airSwitch': airSwitch,
    'blocked': blocked,
    'blockedTime': blockedTime,
    'zoneX': zoneX,
    'dead': dead,
    'cause': cause,
    'respawnTimer': respawnTimer,
    'protect': protect,
    'finished': finished,
    'finishTime': finishTime,
    'eliminated': eliminated,
    'eliminatedAt': eliminatedAt,
    'bestX': bestX,
    'lastCheckpoint': lastCheckpoint,
    'lastDeathCp': lastDeathCp,
    'cpDeaths': cpDeaths,
    'switches': switches,
    'deaths': deaths,
    'perfects': perfects,
    'boost': boost,
    'meter': meter,
    'sprint': sprint,
    'overdrive': overdrive,
    'stumble': stumble,
    'padX': padX,
    'orbX': orbX,
    'skill': skill?.wire,
    'knock': knock,
    'emote': emote,
    'emoteN': emoteN,
  };

  static RacerAuthState? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _asId(raw['id']);
    final x = _asFiniteNum(raw['x']);
    final y = _asFiniteNum(raw['y']);
    final vy = _asFiniteNum(raw['vy']);
    final g = _asExactSign(raw['g']);
    final grounded = raw['grounded'];
    final airSwitch = raw['airSwitch'];
    final blocked = raw['blocked'];
    final blockedTime = _asFiniteNum(raw['blockedTime']);
    final zoneX = _asFiniteNum(raw['zoneX']);
    final dead = raw['dead'];
    final cause = raw['cause'];
    final respawnTimer = _asFiniteNum(raw['respawnTimer']);
    final protect = _asFiniteNum(raw['protect']);
    final finished = raw['finished'];
    final finishTime = _optFiniteNum(raw['finishTime']);
    final eliminated = raw['eliminated'];
    final eliminatedAt = _optFiniteNum(raw['eliminatedAt']);
    final bestX = _asFiniteNum(raw['bestX']);
    final lastCheckpoint = _asFiniteNum(raw['lastCheckpoint']);
    final lastDeathCp = _asFiniteNum(raw['lastDeathCp']);
    final cpDeaths = _asFiniteInt(raw['cpDeaths']);
    final switches = _asFiniteInt(raw['switches']);
    final deaths = _asFiniteInt(raw['deaths']);
    final perfects = _asFiniteInt(raw['perfects']);
    final boost = _asFiniteNum(raw['boost']);
    final meter = _asFiniteNum(raw['meter']);
    final sprint = _asFiniteNum(raw['sprint']);
    final overdrive = raw['overdrive'];
    final stumble = _asFiniteNum(raw['stumble']);
    final padX = _asFiniteNum(raw['padX']);
    final orbX = _asFiniteNum(raw['orbX']);
    final rawSkill = raw['skill'];
    final knock = _asFiniteNum(raw['knock']);
    final emote = _asFiniteInt(raw['emote']);
    final emoteN = _asFiniteInt(raw['emoteN']);

    if (id == null ||
        x == null ||
        x < -1000 ||
        x > 5000000 ||
        y == null ||
        y < -500 ||
        y > 1000 ||
        vy == null ||
        vy < -3000 ||
        vy > 3000 ||
        g == null ||
        grounded is! bool ||
        airSwitch is! bool ||
        blocked is! bool ||
        blockedTime == null ||
        blockedTime < 0 ||
        blockedTime > 60 ||
        zoneX == null ||
        dead is! bool ||
        (cause != '' &&
            cause != 'spike' &&
            cause != 'fall' &&
            cause != 'trapped') ||
        respawnTimer == null ||
        respawnTimer < -1 ||
        respawnTimer > 10 ||
        protect == null ||
        protect < -1 ||
        protect > 10 ||
        finished is! bool ||
        !finishTime.valid ||
        (finishTime.value != null &&
            (finishTime.value! < 0 || finishTime.value! > 36000)) ||
        eliminated is! bool ||
        !eliminatedAt.valid ||
        bestX == null ||
        lastCheckpoint == null ||
        lastDeathCp == null ||
        cpDeaths == null ||
        switches == null ||
        switches < 0 ||
        switches > 100000 ||
        deaths == null ||
        deaths < 0 ||
        deaths > 1000 ||
        perfects == null ||
        perfects < 0 ||
        perfects > 100000 ||
        boost == null ||
        boost < 0 ||
        boost > 10 ||
        meter == null ||
        meter < 0 ||
        meter > 1.001 ||
        sprint == null ||
        sprint < 0 ||
        sprint > 10 ||
        overdrive is! bool ||
        stumble == null ||
        stumble < 0 ||
        stumble > 10 ||
        padX == null ||
        orbX == null ||
        knock == null ||
        knock < 0 ||
        knock > 10 ||
        emote == null ||
        emote < -1 ||
        emote > 3 ||
        emoteN == null ||
        emoteN < 0) {
      return null;
    }

    SkillKind? skill;
    if (rawSkill != null) {
      if (rawSkill == 'uppercut') {
        skill = SkillKind.uppercut;
      } else if (rawSkill == 'quake') {
        skill = SkillKind.quake;
      } else {
        return null;
      }
    }

    return RacerAuthState(
      id: id,
      x: x,
      y: y,
      vy: vy,
      g: g,
      grounded: grounded,
      airSwitch: airSwitch,
      blocked: blocked,
      blockedTime: blockedTime,
      zoneX: zoneX,
      dead: dead,
      cause: cause as String,
      respawnTimer: respawnTimer,
      protect: protect,
      finished: finished,
      finishTime: finishTime.value,
      eliminated: eliminated,
      eliminatedAt: eliminatedAt.value,
      bestX: bestX,
      lastCheckpoint: lastCheckpoint,
      lastDeathCp: lastDeathCp,
      cpDeaths: cpDeaths,
      switches: switches,
      deaths: deaths,
      perfects: perfects,
      boost: boost,
      meter: meter,
      sprint: sprint,
      overdrive: overdrive,
      stumble: stumble,
      padX: padX,
      orbX: orbX,
      skill: skill,
      knock: knock,
      emote: emote,
      emoteN: emoteN,
    );
  }
}

sealed class SnapshotEvent {
  const SnapshotEvent();

  Map<String, dynamic> toJson();

  static SnapshotEvent? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    switch (raw['type']) {
      case 'cast':
        final id = _asId(raw['id']);
        final sk = _asSkill(raw['skill']);
        final targetsRaw = raw['targets'];
        if (id == null ||
            sk == null ||
            targetsRaw is! List ||
            targetsRaw.length > 8) {
          return null;
        }
        final targets = <String>[];
        for (final t in targetsRaw) {
          final tid = _asId(t);
          if (tid == null) return null;
          targets.add(tid);
        }
        return CastSnapshotEvent(id: id, skill: sk, targets: targets);
      case 'knockup':
        final id = _asId(raw['id']);
        final by = _asStr(raw['by'], 24);
        final sk = _asSkill(raw['skill']);
        if (id == null || by == null || sk == null) return null;
        return KnockupSnapshotEvent(id: id, by: by, skill: sk);
      case 'bump':
        final id = _asId(raw['id']);
        final target = _asId(raw['target']);
        if (id == null || target == null) return null;
        return BumpSnapshotEvent(id: id, target: target);
      case 'knockout':
        final id = _asId(raw['id']);
        if (id == null) return null;
        return KnockoutSnapshotEvent(id: id);
      default:
        return null;
    }
  }
}

class CastSnapshotEvent extends SnapshotEvent {
  const CastSnapshotEvent({
    required this.id,
    required this.skill,
    required this.targets,
  });

  final String id;
  final SkillKind skill;
  final List<String> targets;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'cast',
    'id': id,
    'skill': skill.wire,
    'targets': targets,
  };
}

class KnockupSnapshotEvent extends SnapshotEvent {
  const KnockupSnapshotEvent({
    required this.id,
    required this.by,
    required this.skill,
  });

  final String id;
  final String by;
  final SkillKind skill;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'knockup',
    'id': id,
    'by': by,
    'skill': skill.wire,
  };
}

class BumpSnapshotEvent extends SnapshotEvent {
  const BumpSnapshotEvent({required this.id, required this.target});

  final String id;
  final String target;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'bump',
    'id': id,
    'target': target,
  };
}

class KnockoutSnapshotEvent extends SnapshotEvent {
  const KnockoutSnapshotEvent({required this.id});

  final String id;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'knockout',
    'id': id,
  };
}

class RaceStart {
  const RaceStart({
    required this.seed,
    required this.settings,
    required this.humans,
    required this.bots,
    this.startAt,
    this.genVersion,
  });

  final int seed;
  final RoomSettingsModel settings;
  final List<OnlineRunner> humans;
  final List<OnlineRunner> bots;
  final int? startAt;
  final String? genVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'seed': seed,
    'settings': roomSettingsToWire(settings),
    'humans': humans.map((h) => h.toJson()).toList(growable: false),
    'bots': bots.map((b) => b.toJson()).toList(growable: false),
    if (startAt != null) 'startAt': startAt,
    if (genVersion != null) 'genVersion': genVersion,
  };

  static RaceStart? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final seedNum = _asFiniteNum(raw['seed']);
    final settings = roomSettingsFromWire(raw['settings']);
    final humansRaw = raw['humans'];
    final botsRaw = raw['bots'];
    final startAtRaw = _optFiniteNum(raw['startAt']);
    final genVerRaw = raw['genVersion'];

    if (seedNum == null ||
        settings == null ||
        humansRaw is! List ||
        humansRaw.length > 8 ||
        botsRaw is! List ||
        botsRaw.length > 8 ||
        !startAtRaw.valid) {
      return null;
    }

    final humans = <OnlineRunner>[];
    for (final h in humansRaw) {
      final parsed = _parseRunner(h);
      if (parsed == null) return null;
      humans.add(parsed);
    }
    final bots = <OnlineRunner>[];
    for (final b in botsRaw) {
      final parsed = _parseRunner(b);
      if (parsed == null) return null;
      bots.add(parsed);
    }

    return RaceStart(
      seed: seedNum.round(),
      settings: settings,
      humans: humans,
      bots: bots,
      startAt: startAtRaw.value?.round(),
      genVersion: genVerRaw is String && genVerRaw.length <= 24
          ? genVerRaw
          : null,
    );
  }
}

sealed class NetMsg {
  const NetMsg();

  Map<String, dynamic> toJson();

  static NetMsg? parse(Object? raw) {
    if (raw is! Map) return null;
    switch (raw['type']) {
      case 'hello':
        final name = _asStr(raw['name'], 40);
        final charId = _asStr(raw['charId'], 16);
        final tok = raw['token'];
        if (name == null ||
            charId == null ||
            (tok != null && (tok is! String || tok.length > 80))) {
          return null;
        }
        final v = _asFiniteInt(raw['v']);
        if (v != null && v != protocolVersion) return null;
        final genVer = raw['genVersion'];
        return HelloMsg(
          name: name,
          charId: charId,
          token: tok as String?,
          v: v,
          genVersion: genVer is String && genVer.length <= 24 ? genVer : null,
        );
      case 'welcome':
        final id = _asId(raw['id']);
        if (id == null) return null;
        RaceStart? race;
        if (raw['race'] != null) {
          race = RaceStart.tryFromJson(raw['race']);
          if (race == null) return null;
        }
        return WelcomeMsg(id: id, race: race);
      case 'profile':
        final name = _asStr(raw['name'], 40);
        final charId = _asStr(raw['charId'], 16);
        if (name == null || charId == null) return null;
        return ProfileMsg(name: name, charId: charId);
      case 'ready':
        final ready = raw['ready'];
        if (ready is! bool) return null;
        return ReadyMsg(ready: ready);
      case 'roster':
        final membersRaw = raw['members'];
        final settings = roomSettingsFromWire(raw['settings']);
        if (membersRaw is! List || membersRaw.length > 8 || settings == null) {
          return null;
        }
        final members = <LobbyMember>[];
        for (final m in membersRaw) {
          final parsed = _parseMember(m);
          if (parsed == null) return null;
          members.add(parsed);
        }
        final rematch = _asIdList(raw['rematch']);
        final away = _asIdList(raw['away']);
        final racing = raw['racing'] is bool ? raw['racing'] as bool : false;
        return RosterMsg(
          members: members,
          settings: settings,
          rematch: rematch,
          away: away,
          racing: racing,
        );
      case 'rematch':
        return const RematchMsg();
      case 'full':
        return const FullMsg();
      case 'busy':
        return const BusyMsg();
      case 'host-closed':
        final reason = raw['reason'];
        if (reason != null && (reason is! String || reason.length > 200)) {
          return null;
        }
        return HostClosedMsg(reason: reason as String?);
      case 'start':
        final race = RaceStart.tryFromJson(raw['race']);
        if (race == null) return null;
        return StartMsg(race: race);
      case 'geometry':
        final seed = _asFiniteNum(raw['seed']);
        final geoRaw = raw['geometry'];
        if (seed == null || geoRaw is! Map) return null;
        try {
          final geo = AuthoritativeLevelGeometry.fromJson(
            Map<String, dynamic>.from(geoRaw),
          );
          return GeometryMsg(seed: seed.round(), geometry: geo);
        } catch (_) {
          return null;
        }
      case 'input':
        final seed = _asFiniteNum(raw['seed']);
        final seq = _asFiniteInt(raw['seq']);
        final tick = _asFiniteInt(raw['tick']);
        final action = InputAction.fromWire(raw['action']);
        if (seed == null ||
            seq == null ||
            seq < 1 ||
            seq > 10000000 ||
            tick == null ||
            tick < 0 ||
            tick > 10000000 ||
            action == null) {
          return null;
        }
        int? emote;
        if (action == InputAction.emote) {
          emote = _asFiniteInt(raw['emote']);
          if (emote == null || emote < 0 || emote > 3) return null;
        } else if (raw['emote'] != null) {
          return null;
        }
        return InputMsg(
          seed: seed.round(),
          seq: seq,
          tick: tick,
          action: action,
          emote: emote,
        );
      case 'snapshot':
        final seed = _asFiniteNum(raw['seed']);
        final tick = _asFiniteInt(raw['tick']);
        final chaseX = _asFiniteNum(raw['chaseX']);
        final nextKnock = _asFiniteNum(raw['nextKnock']);
        final over = raw['over'];
        final ackRaw = raw['ack'];
        final racersRaw = raw['racers'];
        if (seed == null ||
            tick == null ||
            tick < 0 ||
            tick > 10000000 ||
            chaseX == null ||
            nextKnock == null ||
            over is! bool ||
            ackRaw is! Map ||
            ackRaw.length > 8 ||
            racersRaw is! List ||
            racersRaw.isEmpty ||
            racersRaw.length > 8) {
          return null;
        }
        final ack = <String, int>{};
        for (final entry in ackRaw.entries) {
          final k = _asId(entry.key);
          final v = _asFiniteInt(entry.value);
          if (k == null || v == null || v < 0) return null;
          ack[k] = v;
        }
        final racers = <RacerAuthState>[];
        for (final r in racersRaw) {
          final parsed = RacerAuthState.tryFromJson(r);
          if (parsed == null) return null;
          racers.add(parsed);
        }
        List<SnapshotEvent>? events;
        if (raw['events'] != null) {
          final evRaw = raw['events'];
          if (evRaw is! List || evRaw.length > 32) return null;
          events = <SnapshotEvent>[];
          for (final e in evRaw) {
            final parsed = SnapshotEvent.tryFromJson(e);
            if (parsed == null) return null;
            events.add(parsed);
          }
        }
        return SnapshotMsg(
          seed: seed.round(),
          tick: tick,
          ack: ack,
          chaseX: chaseX,
          nextKnock: nextKnock,
          over: over,
          racers: racers,
          events: events,
        );
      case 'left':
        final id = _asId(raw['id']);
        if (id == null) return null;
        return LeftMsg(id: id);
      case 'ping':
        final t0 = _asFiniteNum(raw['t0']);
        final rtt = _optFiniteNum(raw['rtt']);
        if (t0 == null ||
            !rtt.valid ||
            (rtt.value != null && (rtt.value! < 0 || rtt.value! > 60000))) {
          return null;
        }
        return PingMsg(t0: t0, rtt: rtt.value);
      case 'pong':
        final t0 = _asFiniteNum(raw['t0']);
        final host = _asFiniteNum(raw['host']);
        if (t0 == null || host == null) return null;
        return PongMsg(t0: t0, host: host);
      default:
        return null;
    }
  }
}

class HelloMsg extends NetMsg {
  const HelloMsg({
    required this.name,
    required this.charId,
    this.token,
    this.v = protocolVersion,
    this.genVersion = GameConstants.genVersion,
  });

  final String name;
  final String charId;
  final String? token;
  final int? v;
  final String? genVersion;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'hello',
    'name': name,
    'charId': charId,
    if (token != null) 'token': token,
    if (v != null) 'v': v,
    if (genVersion != null) 'genVersion': genVersion,
  };
}

class WelcomeMsg extends NetMsg {
  const WelcomeMsg({required this.id, this.race});

  final String id;
  final RaceStart? race;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'welcome',
    'id': id,
    'race': race?.toJson(),
  };
}

class ProfileMsg extends NetMsg {
  const ProfileMsg({required this.name, required this.charId});

  final String name;
  final String charId;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'profile',
    'name': name,
    'charId': charId,
  };
}

class ReadyMsg extends NetMsg {
  const ReadyMsg({required this.ready});

  final bool ready;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'ready',
    'ready': ready,
  };
}

class RosterMsg extends NetMsg {
  const RosterMsg({
    required this.members,
    required this.settings,
    this.rematch = const <String>[],
    this.away = const <String>[],
    this.racing = false,
  });

  final List<LobbyMember> members;
  final RoomSettingsModel settings;
  final List<String> rematch;
  final List<String> away;
  final bool racing;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'roster',
    'members': members
        .map(
          (m) => <String, dynamic>{
            'id': m.id,
            'name': m.name,
            'charId': m.charId,
            'host': m.isHost,
            'ready': m.ready,
            'ping': m.ping,
            'quality': m.quality?.name,
          },
        )
        .toList(growable: false),
    'settings': roomSettingsToWire(settings),
    'rematch': rematch,
    'away': away,
    'racing': racing,
  };
}

class RematchMsg extends NetMsg {
  const RematchMsg();

  @override
  Map<String, dynamic> toJson() => const <String, dynamic>{'type': 'rematch'};
}

class StartMsg extends NetMsg {
  const StartMsg({required this.race});

  final RaceStart race;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'start',
    'race': race.toJson(),
  };
}

class GeometryMsg extends NetMsg {
  const GeometryMsg({required this.seed, required this.geometry});

  final int seed;
  final AuthoritativeLevelGeometry geometry;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'geometry',
    'seed': seed,
    'geometry': geometry.toJson(),
  };
}

class InputMsg extends NetMsg {
  const InputMsg({
    required this.seed,
    required this.seq,
    required this.tick,
    required this.action,
    this.emote,
  });

  final int seed;
  final int seq;
  final int tick;
  final InputAction action;
  final int? emote;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'input',
    'seed': seed,
    'seq': seq,
    'tick': tick,
    'action': action.wire,
    if (action == InputAction.emote) 'emote': emote ?? 0,
  };
}

class SnapshotMsg extends NetMsg {
  const SnapshotMsg({
    required this.seed,
    required this.tick,
    required this.ack,
    required this.chaseX,
    required this.nextKnock,
    required this.over,
    required this.racers,
    this.events,
  });

  final int seed;
  final int tick;
  final Map<String, int> ack;
  final double chaseX;
  final double nextKnock;
  final bool over;
  final List<RacerAuthState> racers;
  final List<SnapshotEvent>? events;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'snapshot',
    'seed': seed,
    'tick': tick,
    'ack': ack,
    'chaseX': chaseX,
    'nextKnock': nextKnock,
    'over': over,
    'racers': racers.map((r) => r.toJson()).toList(growable: false),
    if (events != null)
      'events': events!.map((e) => e.toJson()).toList(growable: false),
  };
}

class HostClosedMsg extends NetMsg {
  const HostClosedMsg({this.reason});

  final String? reason;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'host-closed',
    if (reason != null) 'reason': reason,
  };
}

class LeftMsg extends NetMsg {
  const LeftMsg({required this.id});

  final String id;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{'type': 'left', 'id': id};
}

class PingMsg extends NetMsg {
  const PingMsg({required this.t0, this.rtt});

  final double t0;
  final double? rtt;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'ping',
    't0': t0,
    if (rtt != null) 'rtt': rtt,
  };
}

class PongMsg extends NetMsg {
  const PongMsg({required this.t0, required this.host});

  final double t0;
  final double host;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'pong',
    't0': t0,
    'host': host,
  };
}

class FullMsg extends NetMsg {
  const FullMsg();

  @override
  Map<String, dynamic> toJson() => const <String, dynamic>{'type': 'full'};
}

class BusyMsg extends NetMsg {
  const BusyMsg();

  @override
  Map<String, dynamic> toJson() => const <String, dynamic>{'type': 'busy'};
}

// ---------- Wire codecs ------------------------------------------------------

Map<String, dynamic> roomSettingsToWire(RoomSettingsModel s) =>
    <String, dynamic>{
      'mode': s.mode == GameMode.endless ? 'endless' : 'solo',
      'mapId': s.mapId,
      'length': s.length.name,
      'bots': s.bots,
      'difficulty': s.difficulty.name,
      'track': s.track.name,
      'skills': s.skills,
      'style': s.style.name,
    };

RoomSettingsModel? roomSettingsFromWire(Object? raw) {
  if (raw is! Map) return null;
  final modeRaw = raw['mode'];
  final mapId = raw['mapId'];
  final lengthRaw = raw['length'];
  final botsNum = _asFiniteNum(raw['bots']);
  final diffRaw = raw['difficulty'];
  final trackRaw = raw['track'];
  final skillsRaw = raw['skills'];
  final styleRaw = raw['style'];

  if (modeRaw != 'solo' && modeRaw != 'endless') return null;
  if (mapId is! String || mapId.length > 40) return null;
  final length = _enumByName(RaceLength.values, lengthRaw);
  final diff = _enumByName(Difficulty.values, diffRaw);
  if (length == null ||
      botsNum == null ||
      botsNum < 0 ||
      botsNum > 7 ||
      diff == null) {
    return null;
  }
  final track = trackRaw == null
      ? TrackLevel.normal
      : _enumByName(TrackLevel.values, trackRaw);
  if (track == null) return null;
  if (skillsRaw != null && skillsRaw is! bool) return null;
  final style = styleRaw == null
      ? RaceStyle.arcade
      : _enumByName(RaceStyle.values, styleRaw);
  if (style == null) return null;

  return RoomSettingsModel(
    mode: modeRaw == 'endless' ? GameMode.endless : GameMode.solo,
    mapId: mapId,
    length: length,
    bots: botsNum.round(),
    difficulty: diff,
    track: track,
    skills: skillsRaw as bool? ?? true,
    style: style,
  );
}

// ---------- Host Input Validation --------------------------------------------

class InputVerdict {
  const InputVerdict._(this.ok, [this.reason]);
  const InputVerdict.accepted() : this._(true);
  const InputVerdict.rejected(String reason) : this._(false, reason);

  final bool ok;
  final String? reason;
}

class _InputTrack {
  int lastSeq = 0;
  final List<int> recentAt = <int>[];
  int strikes = 0;
}

/// Host-side guard for incoming guest [InputMsg] commands. Rejects stale/duplicate
/// sequences, out-of-window simulation ticks, and input flooding.
class InputGuard {
  final Map<String, _InputTrack> _tracks = <String, _InputTrack>{};

  InputVerdict accept(String id, InputMsg msg, int hostTick, int nowMs) {
    final t = _tracks.putIfAbsent(id, _InputTrack.new);
    if (msg.seq <= t.lastSeq) {
      t.strikes++;
      return const InputVerdict.rejected('stale seq');
    }
    if (msg.tick < hostTick - inputTickLag ||
        msg.tick > hostTick + inputTickLead) {
      t.strikes++;
      return const InputVerdict.rejected('tick out of window');
    }
    final cutoff = nowMs - 1000;
    while (t.recentAt.isNotEmpty && t.recentAt.first < cutoff) {
      t.recentAt.removeAt(0);
    }
    if (t.recentAt.length >= inputMaxPerSec) {
      t.strikes++;
      return const InputVerdict.rejected('input rate exceeded');
    }
    t.lastSeq = msg.seq;
    t.recentAt.add(nowMs);
    return const InputVerdict.accepted();
  }

  int strikes(String id) => _tracks[id]?.strikes ?? 0;

  int lastSeq(String id) => _tracks[id]?.lastSeq ?? 0;

  void reset() => _tracks.clear();
}

// ---------- Clock Synchronization & Race Phase -------------------------------

class PingSample {
  const PingSample({required this.t0, required this.host, required this.t1});

  final double t0;
  final double host;
  final double t1;
}

/// Estimates host clock offset & RTT from the ping sample with lowest round trip.
({double offset, double rtt})? clockOffset(List<PingSample> samples) {
  ({double offset, double rtt})? best;
  for (final s in samples) {
    final rtt = s.t1 - s.t0;
    if (!rtt.isFinite || rtt < 0) continue;
    final offset = s.host + rtt / 2.0 - s.t1;
    if (best == null || rtt < best.rtt) {
      best = (offset: offset, rtt: rtt);
    }
  }
  return best;
}

/// Computes synchronized lineup/countdown lights and race clock from `startAt`.
({double phaseT, int lights, double raceTime}) racePhase(
  int nowMs,
  int startAtMs,
  double lineupSeconds,
) {
  final phaseT = math.max(0.0, (nowMs - startAtMs) / 1000.0);
  final lp = phaseT - lineupSeconds;
  final lights = lp < 0.6 ? 0 : math.min(4, ((lp - 0.6) / 0.7).floor() + 1);
  return (
    phaseT: phaseT,
    lights: lights,
    raceTime: math.max(0.0, lp - goAfterSeconds),
  );
}

class RaceRules {
  const RaceRules({
    required this.maxSpeed,
    required this.finishX,
    required this.minFinishTime,
    required this.skills,
  });

  final double maxSpeed;
  final double? finishX;
  final double minFinishTime;
  final bool skills;
}

RaceRules raceRulesForSettings(RoomSettingsModel settings) {
  final map = MapCatalog.byId(
    settings.mode == GameMode.endless ? 'endless-run' : settings.mapId,
  );
  final track = MapCatalog.tracks[settings.track]!;
  final arcade = settings.style != RaceStyle.gravity;
  final base = map.endless ? 290 * track.speed : map.speed * track.speed;
  final maxSpeed = base * (arcade ? 1.6 : 1.0);
  if (map.endless) {
    return RaceRules(
      maxSpeed: maxSpeed,
      finishX: null,
      minFinishTime: double.infinity,
      skills: arcade && settings.skills,
    );
  }
  final total = math.max(6, jsRound(map.chunks * settings.length.scale));
  final finishX = total * GameConstants.chunkW + GameConstants.finishLineOffset;
  final minFinishTime = ((finishX - GameConstants.startX) / maxSpeed) * 0.97;
  return RaceRules(
    maxSpeed: maxSpeed,
    finishX: finishX,
    minFinishTime: minFinishTime,
    skills: arcade && settings.skills,
  );
}

// ---------- Private validation helpers ---------------------------------------

String? _asStr(Object? v, int maxLen) =>
    v is String && v.length <= maxLen ? v : null;

String? _asId(Object? v) =>
    v is String && v.isNotEmpty && v.length <= 80 ? v : null;

double? _asFiniteNum(Object? v) => v is num && v.isFinite ? v.toDouble() : null;

({bool valid, double? value}) _optFiniteNum(Object? v) {
  if (v == null) return (valid: true, value: null);
  final n = _asFiniteNum(v);
  return n == null ? (valid: false, value: null) : (valid: true, value: n);
}

int? _asFiniteInt(Object? v) {
  if (v is int) return v;
  if (v is num && v.isFinite && v == v.truncateToDouble()) return v.toInt();
  return null;
}

int? _asExactSign(Object? v) {
  final n = _asFiniteInt(v);
  return (n == 1 || n == -1) ? n : null;
}

SkillKind? _asSkill(Object? v) {
  if (v == 'uppercut') return SkillKind.uppercut;
  if (v == 'quake') return SkillKind.quake;
  return null;
}

T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final v in values) {
    if (v.name == raw) return v;
  }
  return null;
}

OnlineRunner? _parseRunner(Object? raw) {
  if (raw is! Map) return null;
  final id = _asId(raw['id']);
  final name = _asStr(raw['name'], 24);
  final charId = _asStr(raw['charId'], 16);
  if (id == null || name == null || charId == null) return null;
  return OnlineRunner(id: id, name: name, charId: charId);
}

LobbyMember? _parseMember(Object? raw) {
  if (raw is! Map) return null;
  final id = _asId(raw['id']);
  final name = _asStr(raw['name'], 24);
  final charId = _asStr(raw['charId'], 16);
  final host = raw['host'];
  if (id == null || name == null || charId == null || host is! bool) {
    return null;
  }
  final ready = raw['ready'];
  if (ready != null && ready is! bool) return null;
  final ping = _optFiniteNum(raw['ping']);
  if (!ping.valid ||
      (ping.value != null && (ping.value! < 0 || ping.value! > 60000))) {
    return null;
  }
  final qRaw = raw['quality'];
  ConnectionQuality? quality;
  if (qRaw != null) {
    quality = _enumByName(ConnectionQuality.values, qRaw);
    if (quality == null) return null;
  }
  return LobbyMember(
    id: id,
    name: name,
    charId: charId,
    isHost: host,
    ready: ready as bool? ?? false,
    ping: ping.value?.round(),
    quality: quality,
  );
}

List<String> _asIdList(Object? raw) {
  if (raw is! List) return const <String>[];
  final out = <String>[];
  for (final item in raw) {
    final id = _asId(item);
    if (id != null && out.length < 8) out.add(id);
  }
  return out;
}
