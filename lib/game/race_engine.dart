import 'dart:math' as math;
import 'dart:ui';

import '../ai/ai.dart';
import '../ai/ai_profiles.dart';
import '../characters/character_catalog.dart';
import '../config/game_constants.dart';
import '../maps/level.dart';
import '../models/enums.dart';
import '../models/race_config_model.dart';
import '../models/race_ui_models.dart';
import '../networking/protocol.dart';
import '../physics/physics.dart';
import '../utilities/rng.dart';
import '../utilities/tutorial_lessons.dart';

const double knockTime = 0.65;
const double knockVy = 380.0;
const double knockSpeed = 0.72;
const double uppercutRange = 280.0;
const double quakeRange = 110.0;
const double orbRadius = 8.0;

const double sprintCost = 0.5;
const double sprintTime = 1.6;
const double sprintSpeed = 1.25;
const double slipSpeed = 1.04;
const double padBoost = 0.8;
const double overdriveTime = 3.0;
const double overdriveSpeed = 1.4;
const double chainAdd = 0.5;
const double chainMax = 4.0;
const double slingBoost = 1.0;
const double stumbleTime = 0.6;
const double stumbleSpeed = 0.8;

const double fillPerfect = 0.3;
const double fillPad = 0.1;
const double fillClean = 0.2;
const double fillSlip = 0.14;

const double perfectWindow = 0.13;
const double perfectBoost = 1.0;
const double boostSpeed = 1.12;
const int interpTicks = 3;
const int maxExtrapTicks = 9;

double _r3(double v) => (v * 1000).round() / 1000.0;

String _causeToWire(DeathCause c) {
  switch (c) {
    case DeathCause.none:
      return '';
    case DeathCause.spike:
      return 'spike';
    case DeathCause.fall:
      return 'fall';
    case DeathCause.trapped:
      return 'trapped';
  }
}

DeathCause _wireToCause(String s) {
  switch (s) {
    case 'spike':
      return DeathCause.spike;
    case 'fall':
      return DeathCause.fall;
    case 'trapped':
      return DeathCause.trapped;
    default:
      return DeathCause.none;
  }
}

bool _authDiverged(RacerAuthState? pred, RacerAuthState auth) {
  if (pred == null) return true;
  if ((pred.x - auth.x).abs() > 1.5 || (pred.y - auth.y).abs() > 1.5) {
    return true;
  }
  if (pred.g != auth.g ||
      pred.dead != auth.dead ||
      pred.finished != auth.finished ||
      pred.eliminated != auth.eliminated) {
    return true;
  }
  if (pred.deaths != auth.deaths || pred.switches != auth.switches) {
    return true;
  }
  if ((pred.knock > 0) != (auth.knock > 0) ||
      pred.skill != auth.skill ||
      pred.overdrive != auth.overdrive) {
    return true;
  }
  if ((pred.sprint > 0) != (auth.sprint > 0) ||
      (pred.stumble > 0) != (auth.stumble > 0)) {
    return true;
  }
  return false;
}

class _InterpSample {
  _InterpSample({required this.tick, required this.at, required this.state});
  final int tick;
  final double at;
  final RacerAuthState state;
}

class Racer {
  Racer({
    required this.id,
    required this.name,
    required this.charId,
    required this.color,
    required this.isPlayer,
    required this.ai,
    required this.brain,
    required this.body,
    this.remote = false,
    this.left = false,
  });

  final String id;
  final String name;
  final String charId;
  final Color color;
  bool isPlayer;
  bool ai;
  bool remote;
  bool left;
  Brain? brain;
  BodyState body;

  bool finished = false;
  double? finishTime;
  bool eliminated = false;
  double? eliminatedAt;
  double respawnTimer = 0.0;
  double protect = 0.0;
  int deaths = 0;
  int switches = 0;
  double anim = 0.0;
  double flipAge = 99.0;
  double lastCheckpoint = GameConstants.startX;
  double lastDeathCp = -1.0;
  double bestX = GameConstants.startX;
  double boost = 0.0;
  int perfects = 0;
  double meter = 0.0;
  double sprint = 0.0;
  bool slip = false;
  bool overdrive = false;
  double stumble = 0.0;
  int emote = -1;
  int emoteN = 0;
  double padX = -1.0;
  int cpDeaths = 0;
  SkillKind? skill;
  double orbX = -1.0;
  double knock = 0.0;
  int lastSwitchTick = -1;

  /// Individual lifecycle — never conflated with overall race completion.
  RacerLifecycle get lifecycle {
    if (left && remote) return RacerLifecycle.disconnected;
    if (eliminated) return RacerLifecycle.eliminated;
    if (finished) return RacerLifecycle.finished;
    if (body.dead && respawnTimer > 0) return RacerLifecycle.respawning;
    return RacerLifecycle.racing;
  }
}

sealed class RaceEvent {
  const RaceEvent(this.racer);
  final Racer racer;
}

class PerfectEvent extends RaceEvent {
  const PerfectEvent(super.racer);
}

class SprintEvent extends RaceEvent {
  const SprintEvent(
    super.racer, {
    required this.overdrive,
    required this.sling,
  });
  final bool overdrive;
  final bool sling;
}

class ChainEvent extends RaceEvent {
  const ChainEvent(super.racer);
}

class EmoteEvent extends RaceEvent {
  const EmoteEvent(super.racer, this.emoteIndex);
  final int emoteIndex;
}

class BumpEvent extends RaceEvent {
  const BumpEvent(super.racer, this.target);
  final Racer target;
}

class PadEvent extends RaceEvent {
  const PadEvent(super.racer);
}

class KnockoutEvent extends RaceEvent {
  const KnockoutEvent(super.racer);
}

class SwitchEvent extends RaceEvent {
  const SwitchEvent(super.racer, {this.air = false});
  final bool air;
}

class LandEvent extends RaceEvent {
  const LandEvent(super.racer);
}

class DeathEvent extends RaceEvent {
  const DeathEvent(super.racer);
}

class RespawnEvent extends RaceEvent {
  const RespawnEvent(super.racer);
}

class CheckpointEvent extends RaceEvent {
  const CheckpointEvent(super.racer);
}

class FinishEvent extends RaceEvent {
  const FinishEvent(super.racer, this.position);
  final int position;
}

class EliminatedEvent extends RaceEvent {
  const EliminatedEvent(super.racer);
}

class OrbEvent extends RaceEvent {
  const OrbEvent(super.racer, this.skill);
  final SkillKind skill;
}

class CastEvent extends RaceEvent {
  const CastEvent(super.racer, this.skill, this.targets);
  final SkillKind skill;
  final List<Racer> targets;
}

class KnockupEvent extends RaceEvent {
  const KnockupEvent(super.racer, {required this.by, required this.skill});
  final String by;
  final SkillKind skill;
}

class RaceEngine {
  RaceEngine(this.level, this.config) {
    final online = config.online;
    if (online != null) {
      _buildOnline(config, online);
      return;
    }

    final rng = DeterministicRng(
      hashSeed(<Object>[config.nameSeed ?? level.seed, 'lineup']),
    );
    final others = CharacterCatalog.all
        .where((c) => c.id != config.characterId)
        .toList(growable: false);
    final names = List<String>.from(AIProfiles.aiNames)
      ..sort((_, _) => rng.next() < 0.5 ? -1 : 1);
    final playerChar = CharacterCatalog.byId(config.characterId);
    final count = config.mode == GameMode.practice
        ? 0
        : config.mode == GameMode.tutorial
        ? 1
        : config.aiCount;

    racers.add(
      _makeRacer(
        'you',
        config.nickname.isEmpty ? 'YOU' : config.nickname,
        playerChar.id,
        playerChar.color,
        null,
      ),
    );
    for (var i = 0; i < math.min(7, count); i++) {
      final c = others[i % others.length];
      final diff = config.mode == GameMode.tutorial
          ? Difficulty.easy
          : config.difficulty;
      final rivalName = config.mode == GameMode.tutorial
          ? 'Bolt'
          : names[i % names.length];
      racers.add(
        _makeRacer(
          'ai-$i',
          rivalName,
          c.id,
          c.color,
          createBrain(diff, hashSeed(<Object>[level.seed, 'ai', i])),
        ),
      );
    }
  }

  void _buildOnline(RaceConfig cfg, OnlineLineup online) {
    predMode = !online.isHost;
    final me = online.humans.where((h) => h.id == online.localId).firstOrNull;
    final meChar = CharacterCatalog.byId(me?.charId ?? cfg.characterId);
    racers.add(
      _makeRacer(
        online.localId,
        me?.name ?? cfg.nickname,
        meChar.id,
        meChar.color,
        null,
      ),
    );

    for (final h in online.humans) {
      if (h.id == online.localId) continue;
      final c = CharacterCatalog.byId(h.charId);
      final r = _makeRacer(h.id, h.name, c.id, c.color, null);
      r.isPlayer = false;
      // On host, remote humans are simulated authoritatively via queued inputs;
      // on guests, all non-local racers are smoothly interpolated from host snapshots.
      r.remote = !online.isHost;
      racers.add(r);
    }

    for (var i = 0; i < online.bots.length; i++) {
      final b = online.bots[i];
      final c = CharacterCatalog.byId(b.charId);
      final brain = online.isHost
          ? createBrain(cfg.difficulty, hashSeed(<Object>[level.seed, 'ai', i]))
          : null;
      final r = _makeRacer(b.id, b.name, c.id, c.color, brain);
      r.isPlayer = false;
      r.ai = true;
      r.remote = !online.isHost;
      racers.add(r);
    }
  }

  final Level level;
  final RaceConfig config;
  final List<Racer> racers = <Racer>[];
  int tick = 0;
  double time = 0.0;
  bool running = false;
  bool over = false;
  final List<Racer> finishOrder = <Racer>[];
  final List<Racer> eliminationOrder = <Racer>[];
  final List<RaceEvent> events = <RaceEvent>[];
  double? playerDoneAt;
  double nextKnock = GameConstants.knockEverySeconds;
  double chaseX = GameConstants.startX - 260;

  /// Optional finish-lifecycle probe sink (tests / debug builds).
  void Function(String message)? debugFinishLog;

  /// After local/human is done: last observed lead `bestX` among active racers.
  double? _postDoneLeadBestX;

  /// Sim time when active lead progress last advanced (stuck detection).
  double? _postDoneStallSince;

  /// Absolute ceiling after local/human done before DNF leftover AI (seconds).
  static const double postDoneMaxWait = 45.0;

  /// No meaningful progress for this long → treat remaining as stuck (seconds).
  static const double postDoneStallLimit = 6.0;

  /// True when this device is an online guest running client-side prediction + reconciliation.
  bool predMode = false;

  /// True while rolling back and replaying unacknowledged guest inputs (suppresses duplicate audio/VFX events).
  bool replaying = false;

  /// When true, the presentation layer advances `anim` and `flipAge` off wall-clock `dt`.
  bool decoupledVisuals = false;
  int lesson = -1;
  double? plannedFinishX;
  final ThinkBudget thinkBudget = ThinkBudget(0);

  // Authoritative sync buffers
  final Map<String, List<_InterpSample>> _interpBuf =
      <String, List<_InterpSample>>{};
  final Map<String, List<BufferedInput>> _guestInputs =
      <String, List<BufferedInput>>{};
  final Map<String, int> _lastAck = <String, int>{};
  final List<SnapshotEvent> _pendingSnapEvents = <SnapshotEvent>[];
  final List<BufferedInput> _pendingInputs = <BufferedInput>[];
  int _nextInputSeq = 1;
  final Map<int, RacerAuthState> _predHistory = <int, RacerAuthState>{};
  int _lastAppliedSnapTick = -1;
  int _latestRemoteTick = 0;
  double _estHostTickAt = 0.0;

  Racer get player => racers[0];

  bool get arcade => config.style != RaceStyle.gravity;

  bool get skillsOn =>
      arcade && config.skills && config.mode != GameMode.practice;

  bool get tutorial => config.mode == GameMode.tutorial;

  bool get respawns {
    if (config.mode == GameMode.endless) return false;
    if (config.mode == GameMode.practice || config.mode == GameMode.tutorial) {
      return true;
    }
    return config.rules != RuleSet.elimination;
  }

  bool get limitedLives =>
      respawns &&
      config.mode != GameMode.practice &&
      config.mode != GameMode.tutorial;

  /// Single source of truth for the lives HUD and KO checks.
  /// Always 0 once eliminated so the indicator never shows spare lives after KO.
  int? livesLeft(Racer r) {
    if (!limitedLives) return null;
    if (r.eliminated) return 0;
    return math.max(0, GameConstants.lives - r.deaths);
  }

  void _emit(RaceEvent ev) {
    if (!replaying) events.add(ev);
  }

  void _emitNetEvent(SnapshotEvent ev) {
    if (config.online?.isHost ?? false) {
      _pendingSnapEvents.add(ev);
    }
  }

  void tickVisuals(double dt) {
    final frames = dt * 60.0;
    for (final r in racers) {
      r.anim += dt;
      r.flipAge += frames;
    }
  }

  // ---------------------------------------------------------------------------
  // Online Authoritative Sync API
  // ---------------------------------------------------------------------------

  void enqueueInput(String id, BufferedInput inp) {
    final r = racers.where((x) => x.id == id).firstOrNull;
    if (r == null || r.remote || r.isPlayer || r.left) return;
    if (!running && inp.action == InputAction.emote) {
      applyAction(r, InputAction.emote, inp.emote);
      _lastAck[id] = math.max(_lastAck[id] ?? 0, inp.seq);
      return;
    }
    final q = _guestInputs.putIfAbsent(id, () => <BufferedInput>[]);
    q.add(inp);
    q.sort((a, b) {
      final t = a.tick.compareTo(b.tick);
      return t != 0 ? t : a.seq.compareTo(b.seq);
    });
  }

  BufferedInput? queuePlayerAction(InputAction action, [int? emoteIdx]) {
    final ok = applyAction(player, action, emoteIdx);
    if (!ok) return null;
    final seq = _nextInputSeq++;
    final targetTick = running ? tick + 1 : 0;
    final entry = BufferedInput(
      seq: seq,
      tick: targetTick,
      action: action,
      emote: action == InputAction.emote ? (emoteIdx ?? 0) : null,
    );
    if (predMode && running) {
      _pendingInputs.add(entry);
    }
    return entry;
  }

  bool applyAction(Racer r, InputAction action, [int? emoteIdx]) {
    switch (action) {
      case InputAction.switchGravity:
        return switchRacer(r);
      case InputAction.sprint:
        return sprint(r);
      case InputAction.skill:
        return cast(r);
      case InputAction.emote:
        return emote(r, emoteIdx ?? 0);
    }
  }

  RacerAuthState exportAuthState(Racer r) {
    return RacerAuthState(
      id: r.id,
      x: _r3(r.body.x),
      y: _r3(r.body.y),
      vy: _r3(r.body.vy),
      g: r.body.g,
      grounded: r.body.grounded,
      airSwitch: r.body.airSwitch,
      blocked: r.body.blocked,
      blockedTime: _r3(r.body.blockedTime),
      zoneX: r.body.zoneX,
      dead: r.body.dead,
      cause: _causeToWire(r.body.cause),
      respawnTimer: _r3(r.respawnTimer),
      protect: _r3(r.protect),
      finished: r.finished,
      finishTime: r.finishTime,
      eliminated: r.eliminated,
      eliminatedAt: r.eliminatedAt,
      bestX: _r3(r.bestX),
      lastCheckpoint: r.lastCheckpoint,
      lastDeathCp: r.lastDeathCp,
      cpDeaths: r.cpDeaths,
      switches: r.switches,
      deaths: r.deaths,
      perfects: r.perfects,
      boost: _r3(r.boost),
      meter: _r3(r.meter),
      sprint: _r3(r.sprint),
      overdrive: r.overdrive,
      stumble: _r3(r.stumble),
      padX: r.padX,
      orbX: r.orbX,
      skill: r.skill,
      knock: _r3(r.knock),
      emote: r.emote,
      emoteN: r.emoteN,
    );
  }

  void _applyAuthStateToRacer(
    Racer r,
    RacerAuthState s, {
    bool preserveBody = false,
  }) {
    if (!preserveBody) {
      if (s.g != r.body.g) r.flipAge = 0;
      r.body.x = s.x;
      r.body.y = s.y;
      r.body.vy = s.vy;
      r.body.g = s.g;
      r.body.grounded = s.grounded;
      r.body.airSwitch = s.airSwitch;
      r.body.blocked = s.blocked;
      r.body.blockedTime = s.blockedTime;
      r.body.zoneX = s.zoneX;
      r.body.dead = s.dead;
      r.body.cause = _wireToCause(s.cause);
    }
    r.respawnTimer = s.respawnTimer;
    r.protect = s.protect;
    r.finished = s.finished;
    r.finishTime = s.finishTime;
    r.eliminated = s.eliminated;
    r.eliminatedAt = s.eliminatedAt;
    r.bestX = s.bestX;
    r.lastCheckpoint = s.lastCheckpoint;
    r.lastDeathCp = s.lastDeathCp;
    r.cpDeaths = s.cpDeaths;
    r.switches = s.switches;
    r.deaths = s.deaths;
    r.perfects = s.perfects;
    r.boost = s.boost;
    r.meter = s.meter;
    r.sprint = s.sprint;
    r.overdrive = s.overdrive;
    r.stumble = s.stumble;
    r.padX = s.padX;
    r.orbX = s.orbX;
    r.skill = s.skill;
    r.knock = s.knock;
    r.emote = s.emote;
    r.emoteN = s.emoteN;
  }

  bool hasPendingSnapEvents() => _pendingSnapEvents.isNotEmpty;

  SnapshotMsg exportSnapshot(int seed) {
    final eventsOut = _pendingSnapEvents.isNotEmpty
        ? List<SnapshotEvent>.from(_pendingSnapEvents)
        : null;
    _pendingSnapEvents.clear();
    return SnapshotMsg(
      seed: seed,
      tick: tick,
      ack: Map<String, int>.from(_lastAck),
      chaseX: _r3(chaseX),
      nextKnock: _r3(nextKnock),
      over: over,
      racers: racers.map(exportAuthState).toList(growable: false),
      events: eventsOut,
    );
  }

  void applySnapshot(SnapshotMsg snap, double arrivalMs) {
    if (snap.tick < _lastAppliedSnapTick) return;
    if (snap.tick == 0 && _lastAppliedSnapTick == 0 && tick > 0) return;
    _lastAppliedSnapTick = snap.tick;
    chaseX = snap.chaseX;
    nextKnock = snap.nextKnock;
    _latestRemoteTick = snap.tick;
    _estHostTickAt = arrivalMs;

    if (snap.events != null) {
      for (final ev in snap.events!) {
        switch (ev) {
          case CastSnapshotEvent():
            final caster = racers.where((r) => r.id == ev.id).firstOrNull;
            if (caster != null && caster.id != player.id) {
              final targets = ev.targets
                  .map((tid) => racers.where((r) => r.id == tid).firstOrNull)
                  .whereType<Racer>()
                  .toList(growable: false);
              events.add(CastEvent(caster, ev.skill, targets));
            }
            break;
          case KnockupSnapshotEvent():
            final target = racers.where((r) => r.id == ev.id).firstOrNull;
            if (target != null) {
              events.add(KnockupEvent(target, by: ev.by, skill: ev.skill));
            }
            break;
          case BumpSnapshotEvent():
            final bumper = racers.where((r) => r.id == ev.id).firstOrNull;
            final target = racers.where((r) => r.id == ev.target).firstOrNull;
            if (bumper != null && target != null) {
              events.add(BumpEvent(bumper, target));
            }
            break;
          case KnockoutSnapshotEvent():
            final target = racers.where((r) => r.id == ev.id).firstOrNull;
            if (target != null) {
              events.add(KnockoutEvent(target));
            }
            break;
        }
      }
    }

    for (final rs in snap.racers) {
      final r = racers.where((x) => x.id == rs.id).firstOrNull;
      if (r == null) continue;

      if (r.id != player.id) {
        final wasDead = r.body.dead;
        final wasFin = r.finished;
        final wasElim = r.eliminated;
        final prevEmoteN = r.emoteN;
        final prevG = r.body.g;

        final buf = _interpBuf.putIfAbsent(r.id, () => <_InterpSample>[]);
        final first = buf.isEmpty;
        if (buf.isNotEmpty && buf.last.tick == snap.tick) {
          buf[buf.length - 1] = _InterpSample(
            tick: snap.tick,
            at: arrivalMs,
            state: rs,
          );
        } else {
          buf.add(_InterpSample(tick: snap.tick, at: arrivalMs, state: rs));
          if (buf.length > 24) buf.removeAt(0);
        }

        _applyAuthStateToRacer(r, rs, preserveBody: !first);
        if (rs.g != prevG) r.flipAge = 0;
        if (rs.dead && !wasDead && !rs.finished) {
          events.add(DeathEvent(r));
        } else if (!rs.dead && wasDead && !rs.eliminated) {
          r.flipAge = 99;
          events.add(RespawnEvent(r));
        }
        if (rs.emoteN != prevEmoteN && rs.emote >= 0) {
          events.add(EmoteEvent(r, rs.emote));
        }
        if (rs.finished && !wasFin) {
          if (!finishOrder.contains(r)) {
            finishOrder.add(r);
            finishOrder.sort(
              (a, b) => (a.finishTime ?? 0.0).compareTo(b.finishTime ?? 0.0),
            );
          }
          events.add(FinishEvent(r, finishOrder.indexOf(r) + 1));
        }
        if (rs.eliminated && !wasElim) {
          if (!eliminationOrder.contains(r)) eliminationOrder.add(r);
          events.add(EliminatedEvent(r));
        }
        continue;
      }

      // Local player reconciliation
      final ackSeq = snap.ack[player.id] ?? 0;
      if (ackSeq > 0 && _pendingInputs.isNotEmpty) {
        _pendingInputs.removeWhere((inp) => inp.seq <= ackSeq);
      }

      if (!running && snap.tick == 0) {
        if (rs.emoteN != r.emoteN && rs.emote >= 0) {
          r.emoteN = rs.emoteN;
          r.emote = rs.emote;
          events.add(EmoteEvent(r, rs.emote));
        }
        continue;
      }

      final wasDead = r.body.dead;
      final wasFin = r.finished;
      final wasElim = r.eliminated;

      if (snap.tick > tick) {
        _applyAuthStateToRacer(r, rs, preserveBody: false);
        tick = snap.tick;
        time = snap.tick * GameConstants.dt;
        _predHistory.clear();
        _predHistory[snap.tick] = rs;
        _pendingInputs.clear();
      } else {
        final pred = _predHistory[snap.tick];
        if (_authDiverged(pred, rs)) {
          final targetTick = tick;
          final savedAnim = r.anim;
          final savedFlipAge = r.flipAge;
          _applyAuthStateToRacer(r, rs, preserveBody: false);
          r.lastSwitchTick = -1;
          tick = snap.tick;
          time = snap.tick * GameConstants.dt;
          replaying = true;
          final used = <int>{};
          for (var t = snap.tick + 1; t <= targetTick; t++) {
            tick = t;
            time = t * GameConstants.dt;
            for (final inp in _pendingInputs) {
              if (!used.contains(inp.seq) && inp.tick <= t) {
                used.add(inp.seq);
                applyAction(r, inp.action, inp.emote);
              }
            }
            _stepSingleRacer(r, time);
            _predHistory[t] = exportAuthState(r);
          }
          for (final inp in _pendingInputs) {
            if (!used.contains(inp.seq) && inp.tick <= targetTick) {
              applyAction(r, inp.action, inp.emote);
            }
          }
          tick = targetTick;
          time = targetTick * GameConstants.dt;
          replaying = false;
          r.anim = savedAnim;
          r.flipAge = savedFlipAge;
          _predHistory[targetTick] = exportAuthState(r);
        }
        _predHistory.removeWhere((k, _) => k < snap.tick - 10);
      }

      if (rs.dead && !wasDead && !rs.finished) {
        events.add(DeathEvent(r));
      } else if (!rs.dead && wasDead && !rs.eliminated) {
        events.add(RespawnEvent(r));
      }
      if (rs.finished && !wasFin) {
        if (!finishOrder.contains(r)) {
          finishOrder.add(r);
          finishOrder.sort(
            (a, b) => (a.finishTime ?? 0.0).compareTo(b.finishTime ?? 0.0),
          );
        }
        events.add(FinishEvent(r, finishOrder.indexOf(r) + 1));
      }
      if (rs.eliminated && !wasElim) {
        if (!eliminationOrder.contains(r)) eliminationOrder.add(r);
        events.add(EliminatedEvent(r));
      }
    }

    if (snap.over && !over) {
      over = true;
      running = false;
    }
  }

  void interpolateRemotes(double nowMs) {
    if (!predMode || _estHostTickAt == 0.0) return;
    final elapsedTicks = math.max(
      0.0,
      (nowMs - _estHostTickAt) / (GameConstants.dt * 1000.0),
    );
    final renderTick = math.max(
      0.0,
      _latestRemoteTick + elapsedTicks - interpTicks,
    );

    for (final r in racers) {
      if (!r.remote) continue;
      final buf = _interpBuf[r.id];
      if (buf == null || buf.isEmpty) continue;

      final first = buf.first;
      final last = buf.last;
      if (renderTick <= first.tick) {
        r.body.x = first.state.x;
        r.body.y = first.state.y;
        r.body.vy = first.state.vy;
        r.body.g = first.state.g;
        r.body.grounded = first.state.grounded;
        continue;
      }

      if (renderTick >= last.tick) {
        final extraTicks = math.min(
          maxExtrapTicks.toDouble(),
          renderTick - last.tick,
        );
        if (!last.state.dead &&
            !last.state.finished &&
            !last.state.eliminated &&
            extraTicks > 0) {
          final sp = speedAt(level, last.state.x);
          r.body.x = last.state.x + sp * extraTicks * GameConstants.dt;
          r.body.y = last.state.grounded
              ? last.state.y
              : last.state.y + last.state.vy * extraTicks * GameConstants.dt;
        } else {
          r.body.x = last.state.x;
          r.body.y = last.state.y;
        }
        r.body.vy = last.state.vy;
        r.body.g = last.state.g;
        r.body.grounded = last.state.grounded;
        continue;
      }

      for (var i = 0; i < buf.length - 1; i++) {
        final a = buf[i];
        final b = buf[i + 1];
        if (renderTick >= a.tick && renderTick <= b.tick) {
          if (a.state.dead != b.state.dead ||
              (b.state.x - a.state.x).abs() > 120.0) {
            r.body.x = b.state.x;
            r.body.y = b.state.y;
            r.body.vy = b.state.vy;
            r.body.g = b.state.g;
            r.body.grounded = b.state.grounded;
          } else {
            final span = math.max(1, b.tick - a.tick);
            final alpha = (renderTick - a.tick) / span;
            r.body.x = a.state.x + (b.state.x - a.state.x) * alpha;
            r.body.y = a.state.y + (b.state.y - a.state.y) * alpha;
            r.body.vy = a.state.vy + (b.state.vy - a.state.vy) * alpha;
            r.body.g = alpha >= 0.5 ? b.state.g : a.state.g;
            r.body.grounded = alpha >= 0.5
                ? b.state.grounded
                : a.state.grounded;
          }
          break;
        }
      }
    }
  }

  void dropRemote(String id) {
    final r = racers.where((x) => x.id == id).firstOrNull;
    if (r == null || r.left) return;
    r.left = true;
    if (r.finished || r.eliminated) return;
    r.eliminated = true;
    r.eliminatedAt = time;
    r.body.dead = true;
    if (!eliminationOrder.contains(r)) eliminationOrder.add(r);
    _emitNetEvent(KnockoutSnapshotEvent(id: r.id));
  }

  // ---------------------------------------------------------------------------
  // Combat, Skills & Actions
  // ---------------------------------------------------------------------------

  bool _canBeHit(Racer o) =>
      !o.eliminated && !o.finished && !o.body.dead && !o.left;

  Racer? skillTarget(Racer r) {
    Racer? best;
    for (final o in racers) {
      if (o == r || !_canBeHit(o)) continue;
      final dx = o.body.x - r.body.x;
      if (dx > 0 &&
          dx <= uppercutRange &&
          (best == null || dx < best.body.x - r.body.x)) {
        best = o;
      }
    }
    return best;
  }

  List<Racer> quakeTargets(Racer r) => racers
      .where(
        (o) =>
            o != r && _canBeHit(o) && (o.body.x - r.body.x).abs() <= quakeRange,
      )
      .toList();

  bool cast(Racer r) {
    if (!running ||
        r.skill == null ||
        r.finished ||
        r.eliminated ||
        r.body.dead ||
        r.knock > 0) {
      return false;
    }
    final sk = r.skill!;
    final List<Racer> targets;
    if (sk == SkillKind.uppercut) {
      final t = skillTarget(r);
      if (t == null) return false;
      targets = <Racer>[t];
    } else {
      targets = quakeTargets(r);
    }
    r.skill = null;
    _emit(CastEvent(r, sk, targets));
    _emitNetEvent(
      CastSnapshotEvent(
        id: r.id,
        skill: sk,
        targets: targets.map((t) => t.id).toList(growable: false),
      ),
    );
    for (final t in targets) {
      if (!t.remote) knockUp(t, r.name, sk);
    }
    return true;
  }

  bool castPlayer() => cast(player);

  bool knockUp(Racer r, String by, SkillKind skill) {
    if (!_canBeHit(r) ||
        r.remote ||
        r.protect > 0 ||
        r.knock > 0 ||
        (r.sprint > 0 && r.overdrive)) {
      return false;
    }
    r.knock = knockTime;
    r.body.grounded = false;
    r.body.airSwitch = false;
    r.body.vy = -r.body.g * knockVy;
    r.boost = 0;
    r.sprint = 0;
    r.overdrive = false;
    r.stumble = 0;
    r.flipAge = 0;
    if (r.brain != null) {
      r.brain!.pendingAt = null;
      r.brain!.wanted = false;
    }
    _emit(KnockupEvent(r, by: by, skill: skill));
    _emitNetEvent(KnockupSnapshotEvent(id: r.id, by: by, skill: skill));
    return true;
  }

  double _rankScore(Racer r) {
    if (r.finished) return 1e9 - (r.finishTime ?? 0.0) * 1000.0;
    if (r.eliminated) {
      return (r.eliminatedAt ?? 0.0) * 0.001 + r.bestX * 0.000001 - 1e6;
    }
    return r.body.dead ? r.lastCheckpoint : r.body.x;
  }

  bool _isFirstPlace(Racer r) {
    final myScore = _rankScore(r);
    var seenSelf = false;
    for (var i = 0; i < racers.length; i++) {
      final o = racers[i];
      if (identical(o, r)) {
        seenSelf = true;
        continue;
      }
      final oScore = _rankScore(o);
      if (oScore > myScore || (oScore == myScore && !seenSelf)) {
        return false;
      }
    }
    return true;
  }

  void _pickOrb(Racer r) {
    final ch = level.chunkAt((r.body.x / GameConstants.chunkW).floor());
    if (ch == null || r.skill != null) return;
    for (final o in ch.orbs) {
      if (o.x == r.orbX) continue;
      final hit =
          r.body.x + GameConstants.runnerW > o.x - orbRadius &&
          r.body.x < o.x + orbRadius &&
          r.body.y + GameConstants.runnerH > o.y - orbRadius &&
          r.body.y < o.y + orbRadius;
      if (!hit) continue;
      r.orbX = o.x;
      final isFirst = _isFirstPlace(r);
      final quakeChance = tutorial ? 0.0 : (isFirst ? 0.7 : 0.35);
      final orbRng = DeterministicRng(
        hashSeed(<Object>[level.seed, 'orb', jsRound(o.x), isFirst ? 1 : 0]),
      );
      r.skill = orbRng.next() < quakeChance
          ? SkillKind.quake
          : SkillKind.uppercut;
      _emit(OrbEvent(r, r.skill!));
    }
  }

  void _aiSkill(Racer r) {
    final b = r.brain;
    if (b == null || r.skill == null || r.knock > 0) return;
    if (r.skill == SkillKind.uppercut) {
      if (skillTarget(r) != null && b.rng.chance(1.4 * GameConstants.dt)) {
        cast(r);
      }
    } else {
      final n = quakeTargets(r).length;
      if (n > 0 && b.rng.chance((n > 1 ? 3.0 : 1.2) * GameConstants.dt)) {
        cast(r);
      }
    }
  }

  bool emote(Racer r, int i) {
    final racing = running && !r.finished && !r.eliminated;
    if (racing || r.remote) return false;
    r.emote = i;
    r.emoteN++;
    _emit(EmoteEvent(r, i));
    return true;
  }

  Racer _makeRacer(
    String id,
    String name,
    String charId,
    Color color,
    Brain? brain,
  ) => Racer(
    id: id,
    name: name,
    charId: charId,
    color: color,
    isPlayer: brain == null,
    ai: brain != null,
    brain: brain,
    body: makeBody(
      GameConstants.startX,
      GameConstants.floorY - GameConstants.runnerH,
      1,
    ),
  );

  void _fill(Racer r, double amount) {
    final late = !level.endless && progressOf(r) > 0.9 ? 2.0 : 1.0;
    r.meter = math.min(1.0, r.meter + amount * late);
  }

  bool sprint(Racer r) {
    if (!arcade ||
        !running ||
        r.finished ||
        r.eliminated ||
        r.body.dead ||
        r.knock > 0 ||
        r.sprint > 0 ||
        r.meter < sprintCost) {
      return false;
    }
    final isOverdrive = r.meter >= 1.0;
    r.meter -= isOverdrive ? 1.0 : sprintCost;
    r.sprint = isOverdrive ? overdriveTime : sprintTime;
    r.overdrive = isOverdrive;
    final sling = r.slip;
    if (sling) r.boost = math.max(r.boost, slingBoost);
    _emit(SprintEvent(r, overdrive: isOverdrive, sling: sling));
    return true;
  }

  bool sprintPlayer() => sprint(player);

  void _chain(Racer r) {
    if (!arcade || r.sprint <= 0) return;
    r.sprint = math.min(chainMax, r.sprint + chainAdd);
    _emit(ChainEvent(r));
  }

  void _eliminate(Racer r, [bool knockout = false]) {
    if (r.eliminated) return;
    // Rule-based KO (knockout timer / chase) must not fire before GO.
    if (!running && knockout) return;
    r.eliminated = true;
    r.eliminatedAt = time;
    r.body.dead = true;
    if (!eliminationOrder.contains(r)) eliminationOrder.add(r);
    if (r.brain != null) r.brain!.state = AIState.eliminated;
    _emit(knockout ? KnockoutEvent(r) : EliminatedEvent(r));
    if (knockout) _emitNetEvent(KnockoutSnapshotEvent(id: r.id));
    if (r.isPlayer) playerDoneAt = time;
  }

  /// Grant start-line i-frames to every active racer when the race officially
  /// begins so countdown/init hazards cannot consume lives.
  void grantStartProtect() {
    for (final r in racers) {
      if (r.eliminated || r.finished) continue;
      if (r.protect < GameConstants.startProtect) {
        r.protect = GameConstants.startProtect;
      }
    }
  }

  void _aiSprint(Racer r) {
    final b = r.brain;
    if (b == null || r.meter < sprintCost || r.sprint > 0 || !r.body.grounded) {
      return;
    }
    final prog = level.endless ? 0.0 : progressOf(r);
    final skill = b.base.wrongPerSec == 0
        ? Difficulty.expert
        : b.base.miss <= 0.03
        ? Difficulty.hard
        : b.base.miss <= 0.08
        ? Difficulty.normal
        : Difficulty.easy;
    var go = false;
    switch (skill) {
      case Difficulty.expert:
        go = r.meter >= 1.0 || prog > 0.94;
        break;
      case Difficulty.hard:
        go =
            (prog > 0.82 && r.meter >= 1.0) ||
            prog > 0.94 ||
            (r.slip && r.meter >= 1.0);
        break;
      case Difficulty.normal:
        go =
            prog > 0.7 ||
            r.meter >= 1.0 ||
            (r.slip && b.rng.chance(0.4 * GameConstants.dt));
        break;
      case Difficulty.easy:
        go = b.rng.chance(0.5 * GameConstants.dt);
        break;
    }
    if (go) sprint(r);
  }

  bool closeCall(Racer r) {
    final b = r.body;
    if (!b.grounded || b.dead) return false;
    final geo = geoAt(level, b.x);
    final win = speedAt(level, b.x) * speedMult(r) * perfectWindow;
    final front = b.x + GameConstants.runnerW;
    final feet = b.g == 1 ? b.y + GameConstants.runnerH : b.y;

    for (final s in geo.spikes) {
      if (s.period != null && s.period != 0 && !spikeCycle(s, time).out) {
        continue;
      }
      final d = s.x - front;
      if (d >= 0 &&
          d <= win &&
          s.y < b.y + GameConstants.runnerH &&
          s.y + s.h > b.y) {
        return true;
      }
    }

    var hasSupport = false;
    var supportEndX = double.negativeInfinity;
    var supportSolidIdx = -1;
    var supportMoverIdx = -1;

    for (var i = 0; i < geo.solids.length; i++) {
      final s = geo.solids[i];
      final surf = b.g == 1 ? s.y : s.y + s.h;
      if ((surf - feet).abs() < 1.5 && s.x < front && s.x + s.w > b.x) {
        final endX = s.x + s.w;
        if (!hasSupport || endX > supportEndX) {
          hasSupport = true;
          supportEndX = endX;
          supportSolidIdx = i;
          supportMoverIdx = -1;
        }
        continue;
      }
      final d = s.x - front;
      if (d >= 0 &&
          d <= win &&
          s.y < b.y + GameConstants.runnerH - 1 &&
          s.y + s.h > b.y + 1) {
        return true;
      }
    }

    for (var i = 0; i < geo.movers.length; i++) {
      final m = geo.movers[i];
      final my = moverY(m, time);
      final surf = b.g == 1 ? my : my + m.h;
      if ((surf - feet).abs() < 1.5 && m.x < front && m.x + m.w > b.x) {
        final endX = m.x + m.w;
        if (!hasSupport || endX > supportEndX) {
          hasSupport = true;
          supportEndX = endX;
          supportSolidIdx = -1;
          supportMoverIdx = i;
        }
        continue;
      }
      final d = m.x - front;
      if (d >= 0 &&
          d <= win &&
          my < b.y + GameConstants.runnerH - 1 &&
          my + m.h > b.y + 1) {
        return true;
      }
    }

    if (hasSupport) {
      final edge = supportEndX;
      final d = edge - b.x;
      if (d >= 0 && d <= win) {
        var continues = false;
        for (var i = 0; i < geo.solids.length; i++) {
          if (i == supportSolidIdx) continue;
          final s = geo.solids[i];
          if (((b.g == 1 ? s.y : s.y + s.h) - feet).abs() < 1.5 &&
              s.x <= edge + 2 &&
              s.x + s.w > edge) {
            continues = true;
            break;
          }
        }
        if (!continues) {
          for (var i = 0; i < geo.movers.length; i++) {
            if (i == supportMoverIdx) continue;
            final m = geo.movers[i];
            final my = moverY(m, time);
            if (((b.g == 1 ? my : my + m.h) - feet).abs() < 1.5 &&
                m.x <= edge + 2 &&
                m.x + m.w > edge) {
              continues = true;
              break;
            }
          }
        }
        if (!continues) return true;
      }
    }
    return false;
  }

  double keepFromX() {
    var back = double.infinity;
    for (final r in racers) {
      if (!r.eliminated) {
        back = math.min(back, math.min(r.body.x, r.lastCheckpoint));
      }
    }
    return back;
  }

  /// Subtract [dx] from all absolute X state after Endless origin compaction.
  void shiftWorldX(double dx) {
    if (dx == 0) return;
    for (final r in racers) {
      r.body.x -= dx;
      r.lastCheckpoint -= dx;
      r.bestX -= dx;
      if (r.orbX >= 0) r.orbX -= dx;
    }
    chaseX -= dx;
    if (plannedFinishX != null) plannedFinishX = plannedFinishX! - dx;
  }

  bool switchRacer(Racer r) {
    if (!running || r.finished || r.eliminated || r.body.dead || r.knock > 0) {
      return false;
    }
    if (r.lastSwitchTick == tick) return false;
    final close = closeCall(r);
    final air = !r.body.grounded;
    if (doSwitch(r.body)) {
      r.lastSwitchTick = tick;
      r.switches++;
      r.flipAge = 0;
      _emit(SwitchEvent(r, air: air));
      if (close) {
        r.perfects++;
        if (arcade) {
          r.boost = perfectBoost;
          _fill(r, fillPerfect);
        }
        _emit(PerfectEvent(r));
        _chain(r);
      }
      return true;
    }
    return false;
  }

  bool switchPlayer() => switchRacer(player);

  /// True when the local runner is alive and racing but cannot flip *yet*
  /// (airborne with the air-switch spent, knocked up, or already flipped on
  /// this physics tick). Such a press is worth buffering for a few frames.
  bool get playerFlipTemporarilyBlocked {
    final r = player;
    if (!running || r.finished || r.eliminated || r.body.dead) return false;
    return r.knock > 0 || r.lastSwitchTick == tick || !canSwitch(r.body);
  }

  void _stepSingleRacer(Racer r, double t) {
    if (r.eliminated) return;
    if (r.finished) {
      // Stay parked on the finish line — no physics, AI, or chunk-pulling.
      if (level.finishX != null) r.body.x = level.finishX!;
      return;
    }
    if (r.body.dead) {
      r.respawnTimer -= GameConstants.dt;
      if (r.respawnTimer <= 0) _respawn(r);
      return;
    }
    if (r.knock > 0) r.knock = math.max(0.0, r.knock - GameConstants.dt);
    if (r.brain != null && r.knock <= 0) {
      final due = r.brain!.pendingAt != null && t >= r.brain!.pendingAt!;
      final close = due && arcade && closeCall(r);
      if (updateBrain(r.brain!, r.body, level, t, speedMult(r), thinkBudget)) {
        r.switches++;
        r.flipAge = 0;
        _emit(SwitchEvent(r));
        if (close) {
          r.boost = perfectBoost;
          _fill(r, fillPerfect);
          _chain(r);
        }
      }
      if (arcade) _aiSprint(r);
      if (skillsOn && !tutorial) _aiSkill(r);
    }
    if (skillsOn && !(tutorial && r.ai)) _pickOrb(r);
    if (r.protect > 0) r.protect -= GameConstants.dt;
    if (r.boost > 0) r.boost = math.max(0.0, r.boost - GameConstants.dt);
    if (r.sprint > 0) {
      r.sprint = math.max(0.0, r.sprint - GameConstants.dt);
      if (r.sprint == 0) r.overdrive = false;
    }
    if (r.stumble > 0) {
      r.stumble = math.max(0.0, r.stumble - GameConstants.dt);
    }

    // slipstream
    r.slip = false;
    if (arcade) {
      for (final o in racers) {
        if (o == r || o.eliminated || o.body.dead || o.body.g != r.body.g) {
          continue;
        }
        final dx = o.body.x - r.body.x;
        if (dx > 14 && dx < 72 && (o.body.y - r.body.y).abs() < 12) {
          r.slip = true;
          break;
        }
      }
    }
    if (r.slip) _fill(r, fillSlip * GameConstants.dt);

    // shoulder bump (authoritative / local offline only)
    if (!predMode && arcade && r.sprint > 0) {
      for (final o in racers) {
        if (o == r ||
            o.remote ||
            o.eliminated ||
            o.finished ||
            o.body.dead ||
            o.body.g != r.body.g) {
          continue;
        }
        if (o.sprint > 0 || o.stumble > 0 || o.protect > 0) continue;
        if ((o.body.x - r.body.x).abs() < GameConstants.runnerW &&
            (o.body.y - r.body.y).abs() < 12) {
          o.stumble = stumbleTime;
          o.boost = 0;
          _emit(BumpEvent(r, o));
          _emitNetEvent(BumpSnapshotEvent(id: r.id, target: o.id));
        }
      }
    }

    // boost pads
    final ch = level.chunkAt((r.body.x / GameConstants.chunkW).floor());
    if (arcade && ch != null && r.body.grounded) {
      final feet = r.body.g == 1 ? r.body.y + GameConstants.runnerH : r.body.y;
      for (final pad in ch.pads) {
        if (pad.x != r.padX &&
            pad.g == r.body.g &&
            (feet - pad.y).abs() < 1.5 &&
            r.body.x + GameConstants.runnerW > pad.x &&
            r.body.x < pad.x + pad.w) {
          r.padX = pad.x;
          r.boost = math.max(r.boost, padBoost);
          _fill(r, fillPad);
          _emit(PadEvent(r));
        }
      }
    }

    final invincible = config.mode == GameMode.practice && config.invincible;
    final protected = r.protect > 0 || invincible;
    final wasDead = r.body.dead;
    final speed = speedAt(level, r.body.x) * speedMult(r);
    stepBody(
      r.body,
      geoAt(level, r.body.x),
      t,
      speed,
      protected,
    );
    if (r.body.zoned) {
      r.flipAge = 0;
      _emit(SwitchEvent(r));
    }
    if (r.body.landed && r.isPlayer) _emit(LandEvent(r));
    // Trap deaths also respect respawn protect so one wipeout ≠ multi-life loss.
    if (!protected &&
        !r.body.dead &&
        r.body.blockedTime > GameConstants.trapTime) {
      r.body.dead = true;
      r.body.cause = DeathCause.trapped;
    }
    if (r.body.dead && !wasDead) _onDeath(r);
    if (r.body.x > r.bestX) r.bestX = r.body.x;

    // checkpoints
    final cps = level.checkpoints;
    for (var i = cps.length - 1; i >= 0; i--) {
      if (r.body.x >= cps[i]) {
        if (cps[i] > r.lastCheckpoint) {
          r.lastCheckpoint = cps[i];
          if (r.brain != null && r.brain!.stuck > 0) {
            r.brain!.stuck = 0;
            r.brain!.profile = r.brain!.base;
          }
          if (i > 0 && r.deaths == r.cpDeaths) _fill(r, fillClean);
          r.cpDeaths = r.deaths;
          if (r.isPlayer && config.checkpoints && i > 0) {
            _emit(CheckpointEvent(r));
          }
        }
        break;
      }
    }

    // finish — record once, pin at the line (no overshoot that stalls others)
    if (level.finishX != null && r.body.x >= level.finishX! && !r.finished) {
      r.finished = true;
      r.finishTime = t;
      r.body.x = level.finishX!;
      r.boost = 0;
      r.sprint = 0;
      r.overdrive = false;
      if (!finishOrder.contains(r)) finishOrder.add(r);
      if (r.brain != null) r.brain!.state = AIState.finished;
      final pos = finishOrder.indexOf(r) + 1;
      _emit(FinishEvent(r, pos));
      if (r.isPlayer) playerDoneAt = t;
      debugFinishLog?.call(
        'FINISH id=${r.id} name=${r.name} pos=$pos '
        'tick=$tick t=${t.toStringAsFixed(3)} '
        'active=${racers.where((x) => !x.finished && !x.eliminated).length} '
        'over=$over running=$running',
      );
    }
  }

  void step() {
    if (!running || over) return;
    tick++;
    time += GameConstants.dt;
    final t = time;
    // Scale AI think budget down with packed lobbies so host frames stay smooth.
    final aiN = racers.where((r) => r.ai && !r.remote && !r.eliminated).length;
    thinkBudget.left = aiN >= 5
        ? (GameConstants.aiStepBudget * 0.55).round()
        : aiN >= 3
        ? (GameConstants.aiStepBudget * 0.75).round()
        : GameConstants.aiStepBudget;
    if (tutorial) _lessonSetup();

    // Host: apply queued guest inputs scheduled at or before this simulation tick
    if (!predMode && _guestInputs.isNotEmpty) {
      for (final entry in _guestInputs.entries) {
        final q = entry.value;
        if (q.isEmpty) continue;
        final id = entry.key;
        final r = racers.where((x) => x.id == id).firstOrNull;
        if (r == null || r.remote || r.left) {
          q.clear();
          continue;
        }
        while (q.isNotEmpty && q.first.tick <= tick) {
          final inp = q.removeAt(0);
          applyAction(r, inp.action, inp.emote);
          _lastAck[id] = math.max(_lastAck[id] ?? 0, inp.seq);
        }
      }
    }

    for (final r in racers) {
      if (!decoupledVisuals) {
        r.anim += GameConstants.dt;
        r.flipAge += 1;
      }
      // Finished/eliminated: skip entirely (finish pin happens at the line).
      if (r.eliminated || r.finished) continue;
      if (r.remote) {
        if (r.protect > 0) r.protect -= GameConstants.dt;
        if (r.knock > 0) r.knock = math.max(0.0, r.knock - GameConstants.dt);
        continue;
      }
      _stepSingleRacer(r, t);
    }

    // Guest: record prediction history for reconciliation
    if (predMode) {
      _predHistory[tick] = exportAuthState(player);
      if (_predHistory.length > 240) {
        final oldest = tick - 200;
        _predHistory.removeWhere((k, _) => k < oldest);
      }
    }

    // Authoritative knockout / chase rules run on host & offline only
    if (!predMode) {
      if (config.rules == RuleSet.knockout &&
          !level.endless &&
          t >= nextKnock) {
        nextKnock += GameConstants.knockEverySeconds;
        final active = ranking()
            .where((r) => !r.finished && !r.eliminated)
            .toList();
        if (active.length > 1) _eliminate(active.last, true);
      }
      if (config.rules == RuleSet.chase && t > 2.0) {
        final stop = level.finishX ?? double.infinity;
        chaseX = math.min(
          stop,
          chaseX +
              speedAt(level, math.max(GameConstants.startX, chaseX)) *
                  0.96 *
                  GameConstants.dt,
        );
        for (final r in racers) {
          if (r.finished || r.eliminated || r.remote) continue;
          final at = r.body.dead ? r.lastCheckpoint : r.body.x;
          if (at + GameConstants.runnerW < chaseX) _eliminate(r, true);
        }
      }
      _checkOver();
    }
  }

  double speedMult(Racer r) {
    if (!arcade) return 1.0;
    final sprintMult = r.sprint > 0
        ? (r.overdrive ? overdriveSpeed : sprintSpeed)
        : 1.0;
    return math.min(
          r.overdrive ? 1.6 : 1.4,
          (r.boost > 0 ? boostSpeed : 1.0) *
              sprintMult *
              (r.slip ? slipSpeed : 1.0),
        ) *
        (r.stumble > 0 ? stumbleSpeed : 1.0) *
        (r.knock > 0 ? knockSpeed : 1.0) *
        (tutorial && r.ai ? _pace(r) : 1.0);
  }

  void _lessonSetup() {
    final p = player;
    if (p.body.dead) return;
    final k = lessonAt(level, p.body.x);
    if (k <= lesson) return;
    lesson = k;
    final l = TutorialLessons.all[k];
    if (l.meter != null && l.meter! > 0) {
      p.meter = math.max(p.meter, l.meter!);
    }
  }

  double _pace(Racer r) {
    if (lesson < 0 || lesson >= TutorialLessons.all.length - 1) return 1.0;
    final l = TutorialLessons.all[lesson];
    final p = player;
    if (p.body.dead) return 0.9;
    final want = l.goal == LessonGoal.slip ? 42.0 : 150.0;
    final dx = r.body.x - p.body.x;
    return (1.0 + (want - dx) / 260.0).clamp(0.78, 1.3);
  }

  void _onDeath(Racer r) {
    // No life loss / KO during countdown, loading, or any non-running phase.
    if (!running || over) return;
    // Idempotent: never deduct twice for the same corpse / already-KO runner.
    if (r.eliminated || r.finished) return;
    // One deduction per death transition (caller only fires on !wasDead → dead).
    r.deaths += 1;
    r.boost = 0;
    r.sprint = 0;
    r.overdrive = false;
    r.stumble = 0;
    r.knock = 0;
    _emit(DeathEvent(r));
    if (!respawns) {
      _eliminate(r, true);
      return;
    }
    // Exactly three competitive lives: KO only when remaining lives hit 0.
    // Never eliminate while livesLeft would still be > 0.
    if (limitedLives) {
      final remaining = GameConstants.lives - r.deaths;
      if (remaining <= 0) {
        _eliminate(r, true);
        return;
      }
    }
    final instant = config.mode == GameMode.practice && config.invincible;
    r.respawnTimer = instant
        ? GameConstants.respawnDelayInstant
        : GameConstants.respawnDelay;
    if (r.brain != null) r.brain!.state = AIState.respawning;
  }

  void _respawn(Racer r) {
    if (r.eliminated || r.finished) return;
    final x = config.checkpoints ? r.lastCheckpoint : GameConstants.startX;
    r.body = makeBody(x, GameConstants.floorY - GameConstants.runnerH, 1);
    // Full i-frames (spikes + falls + traps) so one hazard cannot chain-kill.
    r.protect = GameConstants.respawnProtect;
    r.flipAge = 99;
    r.respawnTimer = 0;
    if (r.brain != null) {
      final b = r.brain!;
      b.stuck = r.lastDeathCp == r.lastCheckpoint ? b.stuck + 1 : 0;
      r.lastDeathCp = r.lastCheckpoint;
      // With a 3-life KO, only two respawns occur — escalate after the first
      // same-checkpoint repeat (stuck >= 1) so bots can still recover before
      // the third death eliminates them.
      if (b.stuck >= 1) {
        b.profile = AIProfiles.profiles[Difficulty.expert]!.copyWith(
          miss: b.base.miss,
          wrongPerSec: 0,
        );
      }
      b.state = AIState.running;
      b.pendingAt = null;
      b.thinkTimer = 0;
    }
    _emit(RespawnEvent(r));
  }

  /// Overall match state — spectator is a local UI concern only.
  RaceMatchState get matchState {
    if (over) return RaceMatchState.completed;
    if (!running) return RaceMatchState.countdown;
    return RaceMatchState.running;
  }

  int get activeRacerCount =>
      racers.where((r) => !r.finished && !r.eliminated).length;

  void _checkOver() {
    final active = racers.where((r) => !r.finished && !r.eliminated).toList();
    if (level.endless) {
      final alive = racers.where((r) => !r.eliminated).toList();
      if (alive.isEmpty) {
        end();
      } else if (config.online != null && alive.length <= 1) {
        end();
      } else if (player.eliminated && alive.length <= 1) {
        end();
      }
      return;
    }
    if (active.isEmpty) {
      debugFinishLog?.call(
        'COMPLETE all_done tick=$tick t=${time.toStringAsFixed(3)} '
        'finishers=${finishOrder.length}',
      );
      end();
      return;
    }

    final activeHumans = racers.any(
      (r) => !r.ai && !r.finished && !r.eliminated,
    );

    // Anchor: when the local player is done (offline), or when every human is
    // done (online). Until then the race must keep running — a finish by one
    // racer never ends the match.
    double? doneAnchor;
    if (config.online != null) {
      if (activeHumans) {
        _resetPostDoneStall();
        return;
      }
      for (final r in racers) {
        if (r.ai) continue;
        final t = r.finished
            ? (r.finishTime ?? time)
            : (r.eliminatedAt ?? time);
        if (doneAnchor == null || t > doneAnchor) doneAnchor = t;
      }
    } else {
      doneAnchor = playerDoneAt;
    }

    if (doneAnchor == null) {
      _resetPostDoneStall();
      return;
    }

    // Absolute ceiling so a permanently stuck AI cannot block Final Standings.
    if (time - doneAnchor > postDoneMaxWait) {
      debugFinishLog?.call(
        'COMPLETE max_wait tick=$tick t=${time.toStringAsFixed(3)} '
        'active=${active.length} wait=${(time - doneAnchor).toStringAsFixed(2)}',
      );
      _dnfRemaining(active);
      end();
      return;
    }

    // Progress-based stuck detection: while any active racer advances, wait.
    var leadBest = 0.0;
    for (final r in active) {
      if (r.bestX > leadBest) leadBest = r.bestX;
    }
    if (_postDoneLeadBestX == null || leadBest > _postDoneLeadBestX! + 8.0) {
      _postDoneLeadBestX = leadBest;
      _postDoneStallSince = time;
      return;
    }
    if (_postDoneStallSince != null &&
        time - _postDoneStallSince! > postDoneStallLimit) {
      debugFinishLog?.call(
        'COMPLETE stall tick=$tick t=${time.toStringAsFixed(3)} '
        'active=${active.length} stalled=${(time - _postDoneStallSince!).toStringAsFixed(2)} '
        'leadBest=${leadBest.toStringAsFixed(1)}',
      );
      _dnfRemaining(active);
      end();
    }
  }

  void _resetPostDoneStall() {
    _postDoneLeadBestX = null;
    _postDoneStallSince = null;
  }

  /// Mark unfinished active racers eliminated so Final Standings always close.
  void _dnfRemaining(List<Racer> active) {
    for (final r in active) {
      if (r.finished || r.eliminated) continue;
      _eliminate(r, false);
    }
  }

  void end() {
    if (over) return;
    over = true;
    running = false;
    debugFinishLog?.call(
      'END tick=$tick t=${time.toStringAsFixed(3)} '
      'finishOrder=${finishOrder.map((r) => r.id).join(",")} '
      'elim=${eliminationOrder.map((r) => r.id).join(",")}',
    );
  }

  List<Racer> ranking() {
    final n = racers.length;
    if (n <= 1) return List<Racer>.of(racers, growable: false);
    final scores = List<double>.generate(
      n,
      (i) => _rankScore(racers[i]),
      growable: false,
    );
    final order = List<int>.generate(n, (i) => i, growable: false);
    order.sort((a, b) {
      final c = scores[b].compareTo(scores[a]);
      return c != 0 ? c : a.compareTo(b);
    });
    return List<Racer>.generate(n, (i) => racers[order[i]], growable: false);
  }

  List<StandingRow> standings([List<int>? pointsTable]) {
    final ranked = ranking();
    return <StandingRow>[
      for (var i = 0; i < ranked.length; i++)
        StandingRow(
          id: ranked[i].id,
          name: ranked[i].name,
          charId: ranked[i].charId,
          isPlayer: ranked[i].isPlayer,
          isAi: ranked[i].ai,
          position: i + 1,
          finished: ranked[i].finished,
          finishTime: ranked[i].finishTime,
          eliminated: ranked[i].eliminated,
          distance: math.max(
            0,
            jsRound(
              (ranked[i].bestX + level.worldShiftX - GameConstants.startX) /
                  GameConstants.tile,
            ),
          ),
          switches: ranked[i].switches,
          deaths: ranked[i].deaths,
          points: pointsTable != null && i < pointsTable.length
              ? pointsTable[i]
              : 0,
          perfects: ranked[i].perfects,
        ),
    ];
  }

  double progressOf(Racer r) {
    final finish = level.finishX ?? plannedFinishX;
    if (finish == null) return 0.0;
    final x = r.body.dead ? r.lastCheckpoint : r.body.x;
    return ((x - GameConstants.startX) / (finish - GameConstants.startX)).clamp(
      0.0,
      1.0,
    );
  }
}
