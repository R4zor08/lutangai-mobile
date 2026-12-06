import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../ai/ai.dart';
import '../characters/character_catalog.dart';
import '../characters/emotes.dart';
import '../config/game_constants.dart';
import '../maps/level.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../models/race_config_model.dart';
import '../models/race_ui_models.dart';
import '../networking/protocol.dart';
import '../networking/room_controller.dart';
import '../services/audio_service.dart';
import '../utilities/formatters.dart';
import '../utilities/rng.dart';
import '../utilities/tutorial_lessons.dart';
import 'input_gate.dart';
import 'particles.dart';
import 'race_engine.dart';

class SkillFxItem {
  SkillFxItem({
    required this.skill,
    required this.x,
    required this.y,
    required this.g,
    required this.tx,
    required this.ty,
    required this.color,
    required this.at,
  });

  final SkillKind skill;
  double x;
  double y;
  final int g;
  double tx;
  double ty;
  final Color color;
  final double at;
}

class RaceSummary {
  const RaceSummary({
    required this.standings,
    required this.mapId,
    required this.mode,
    required this.time,
    required this.seed,
    required this.length,
    required this.track,
    required this.rules,
    required this.perfects,
    this.samples,
    this.lessons,
  });

  final List<StandingRow> standings;
  final String mapId;
  final GameMode mode;
  final double time;
  final int seed;
  final RaceLength length;
  final TrackLevel track;
  final RuleSet rules;
  final int perfects;
  final List<GhostSample>? samples;
  final ({int done, int total, List<String> missed})? lessons;
}

class _BotEmote {
  _BotEmote(this.racer, this.at, this.emoteIndex);
  final Racer racer;
  double at;
  final int emoteIndex;
}

class _FlashNotice {
  const _FlashNotice({
    required this.kind,
    required this.at,
    this.name,
    this.skill,
    this.n,
  });

  final String kind;
  final double at;
  final String? name;
  final SkillKind? skill;
  final int? n;
}

class RuntimePerfSnapshot {
  const RuntimePerfSnapshot({
    required this.fps,
    required this.avgFrameMs,
    required this.maxFrameMs,
    required this.particles,
    required this.skillFx,
    required this.afterimages,
    required this.netSnapshotQueue,
    required this.netInputQueue,
    required this.audioLiveSfx,
  });

  final int fps;
  final double avgFrameMs;
  final double maxFrameMs;
  final int particles;
  final int skillFx;
  final int afterimages;
  final int netSnapshotQueue;
  final int netInputQueue;
  final int audioLiveSfx;
}

class RaceController {
  RaceController({
    required this.config,
    required this.seed,
    this.demo = false,
    this.quality = Quality.high,
    this.colourAssist = false,
    this.reducedMotion = false,
    this.outfitId = 'classic',
    this.ghost,
    this.audio,
    this.room,
    this.onOver,
    this.onQualityDrop,
    RacePhase? initialPhaseOverride,
    int? initialLightsOverride,
    bool startPaused = false,
    AuthoritativeLevelGeometry? authoritativeGeometry,
  }) : _rng = math.Random(seed),
       _paused = config.online != null ? false : startPaused,
       _authoritativeOnly =
           authoritativeGeometry != null ||
           (room?.snapshot.remoteGenMismatch ?? false) {
    if (config.online != null) {
      menuOpen = startPaused;
    }

    mapId = config.mode == GameMode.endless
        ? 'endless-run'
        : config.mode == GameMode.tutorial
        ? 'first-run'
        : config.mapId;

    if (authoritativeGeometry != null) {
      level = createAuthoritativeLevel(
        authoritativeGeometry,
        mapOverride: MapCatalog.byId(mapId),
      );
      total = level.endless ? 999999 : totalChunks(level, config.length.scale);
      _built = !level.endless;
    } else {
      level = createLevel(
        LevelOptions(
          map: MapCatalog.byId(mapId),
          seed: seed,
          speedScale: config.mode == GameMode.practice
              ? config.practiceSpeed
              : 1.0,
          tutorial: config.mode == GameMode.tutorial,
          track: config.track,
        ),
      );
      total = totalChunks(level, config.length.scale);
      if (!_authoritativeOnly) {
        // Prebuild the full finite track up front so crossing the finish never
        // stalls on a synchronous chunk-generation hitch mid-race.
        if (!level.endless) {
          while (generateNext(level, total)) {}
          _built = true;
        } else {
          for (var i = 0; i < 3; i++) {
            generateNext(level, total);
          }
        }
      }
    }

    race = RaceEngine(level, config);
    race.decoupledVisuals = true;
    if (!level.endless) {
      // Prefer the real finishX from the prebuilt finish chunk.
      race.plannedFinishX =
          level.finishX ??
          (total * GameConstants.chunkW + GameConstants.finishLineOffset);
    }

    if (demo) {
      race.racers[0].brain = createBrain(Difficulty.hard, seed ^ 0x5f3759df);
      race.running = true;
      race.grantStartProtect();
    }

    lineupTime =
        (demo || config.mode == GameMode.tutorial || race.racers.length < 2)
        ? 0.0
        : GameConstants.lineupTime;

    if (initialPhaseOverride == RacePhase.countdown) {
      phaseT = lineupTime + 0.6;
      lights = initialLightsOverride ?? 1;
      started = false;
    } else if (initialPhaseOverride == RacePhase.racing || demo) {
      phaseT = lineupTime + GameConstants.goAfter;
      lights = 4;
      started = true;
      race.running = true;
      race.grantStartProtect();
    } else {
      phaseT = 0.0;
      lights = initialLightsOverride ?? 0;
      started = false;
    }

    _rivalGhost =
        (!demo &&
            !isOnline &&
            ghost != null &&
            ghost!.seed == seed &&
            ghost!.mapId == mapId &&
            ghost!.length == config.length &&
            ghost!.track == config.track)
        ? ghost
        : null;

    var k = 0;
    for (final r in race.racers) {
      if (r.ai && !r.remote && (!isOnline || isOnlineHost)) {
        _botEmotes.add(
          _BotEmote(
            r,
            0.5 + k * 0.35 + _rng.nextDouble() * 0.6,
            _rng.nextInt(4),
          ),
        );
        k++;
      }
    }

    pauseNotifier = ValueNotifier<bool>(_paused);
    liveTickNotifier = ValueNotifier<LiveTick>(buildLiveTick());
    final initialHud = buildHud();
    hudNotifier = ValueNotifier<HudState>(initialHud);
    perfNotifier = ValueNotifier<RuntimePerfSnapshot>(
      const RuntimePerfSnapshot(
        fps: 0,
        avgFrameMs: 0.0,
        maxFrameMs: 0.0,
        particles: 0,
        skillFx: 0,
        afterimages: 0,
        netSnapshotQueue: 0,
        netInputQueue: 0,
        audioLiveSfx: 0,
      ),
    );
    _lastHudSig = _hudSignatureFor(initialHud);
  }

  final RaceConfig config;
  final int seed;
  final bool demo;
  final bool _authoritativeOnly;
  Quality quality;
  bool colourAssist;
  bool reducedMotion;
  String outfitId;
  final GhostSummary? ghost;
  final AudioService? audio;
  final RoomController? room;
  final void Function(RaceSummary summary)? onOver;
  final void Function(Quality next)? onQualityDrop;

  late final String mapId;
  late final Level level;
  late final int total;
  late final RaceEngine race;
  late final double lineupTime;
  late final ValueNotifier<bool> pauseNotifier;
  late final ValueNotifier<LiveTick> liveTickNotifier;
  late final ValueNotifier<HudState> hudNotifier;
  late final ValueNotifier<RuntimePerfSnapshot> perfNotifier;

  final ParticlePool particles = ParticlePool();
  final List<SkillFxItem> skillFx = <SkillFxItem>[];
  final Map<String, ({int i, double at})> emotes =
      <String, ({int i, double at})>{};
  final Map<String, List<({double x, double y, int g})>> afterimages =
      <String, List<({double x, double y, int g})>>{};
  final List<GhostSample> samples = <GhostSample>[];

  final math.Random _rng;
  final Stopwatch _mono = Stopwatch()..start();
  final List<_BotEmote> _botEmotes = <_BotEmote>[];
  final Map<String, double> _trailT = <String, double>{};
  final Set<LessonGoal> _goalsDone = <LessonGoal>{};
  final Set<int> _warned = <int>{};
  late final GhostSummary? _rivalGhost;

  bool _paused;
  bool get paused => _paused;
  bool _disposed = false;

  bool menuOpen = false;
  String? watchId;

  bool get isOnline => config.online != null;
  bool get isOnlineHost => config.online?.isHost ?? false;
  bool get isOnlineGuest => config.online != null && !(config.online!.isHost);

  double camX = GameConstants.startX - 170;

  /// Visible world width used by the Flame camera (at least [GameConstants.viewW]).
  /// Wider handheld aspects expand this to fill the screen without letterboxing.
  double viewWidth = GameConstants.viewW;
  double shake = 0.0;
  double flashWhite = 0.0;
  double wall = 0.0;
  double phaseT = 0.0;
  int lights = 0;
  bool started = false;

  String? _followId;
  double _panT = 0.0;
  double _lead = 170.0;
  double _acc = 0.0;
  double? _overAt;
  double? _finishCelebrateAt;
  final Set<String> _finishCelebrated = <String>{};
  double? _localKoAt;
  bool _reported = false;
  double _hudT = 0.0;
  double _liveSpeed = 0.0;
  double? _lastX;
  double _dustT = 0.0;
  double _hitstop = 0.0;
  double _ceilT = 0.0;
  double _slipT = 0.0;
  double _photoUntil = 0.0;
  bool _photoDone = false;
  bool _danger = false;
  bool _built = false;

  // Net sync tracking
  double _netT = 0.0;
  String _lastImpSig = '';
  bool _sentOverSnap = false;
  int _sentGeometryUpTo = 0;
  String _lastHudSig = '';

  double _fpsT = 0.0;
  int _fpsN = 0;
  int _lowFpsStreak = 0;
  double _lastDrop = 0.0;
  double _perfWindow = 0.0;
  int _perfFrames = 0;
  double _perfFrameTotalMs = 0.0;
  double _perfFrameMaxMs = 0.0;
  double _particleStepCarry = 0.0;

  ({String name, double at, bool you})? _knocked;
  _FlashNotice? _flash;

  bool get photoActive => _photoUntil > wall;

  void setPaused(bool value) {
    if (isOnline) {
      if (menuOpen == value) return;
      menuOpen = value;
      pauseNotifier.value = value;
      pushHudNow();
      return;
    }
    if (_paused == value) return;
    _paused = value;
    inputGate.clear();
    if (_paused) {
      _fpsT = 0;
      _fpsN = 0;
      _lowFpsStreak = 0;
      audio?.pauseMusic();
    } else {
      audio?.resumeMusic();
    }
    pauseNotifier.value = _paused;
    pushHudNow();
  }

  void togglePause() => setPaused(isOnline ? !menuOpen : !_paused);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    audio?.stopMusic();
    pauseNotifier.dispose();
    liveTickNotifier.dispose();
    hudNotifier.dispose();
    perfNotifier.dispose();
  }

  void applyAuthoritativeChunks(AuthoritativeLevelGeometry geometry) {
    applyAuthoritativeGeometry(level, geometry);
    if (!level.endless && level.finishX != null) {
      race.plannedFinishX = level.finishX;
    }
  }

  /// Shared touch / keyboard / mouse input conditioning (dedupe + flip buffer).
  final InputGate inputGate = InputGate();

  /// Called by every control surface (tap-anywhere, FLIP button, keyboard).
  void switchGravity() {
    if (demo || _paused || menuOpen || !started) return;
    if (!inputGate.accept(InputAction.switchGravity, wall)) return;
    if (_applyFlip()) return;
    // Too early for the physics (mid-air with air-switch spent, same tick,
    // knocked up): keep the press for a few frames so it fires on landing.
    if (race.playerFlipTemporarilyBlocked) inputGate.bufferFlip(wall);
  }

  bool _applyFlip() {
    if (isOnlineGuest) {
      final inp = race.queuePlayerAction(InputAction.switchGravity);
      if (inp == null) return false;
      room?.sendInput(
        seed: seed,
        seq: inp.seq,
        tick: inp.tick,
        action: inp.action,
      );
      return true;
    }
    return race.switchPlayer();
  }

  /// Replays a buffered flip as soon as the runner can flip. Called before
  /// every fixed physics step.
  void _flushBufferedFlip() {
    if (!inputGate.hasPendingFlip) return;
    if (inputGate.expireStale(wall)) return;
    if (race.player.body.dead ||
        race.player.finished ||
        race.player.eliminated) {
      inputGate.clear();
      return;
    }
    if (_applyFlip()) inputGate.consumeFlip();
  }

  /// Application interruption (backgrounded, screen locked, notification
  /// shade, window focus lost).
  ///
  /// * Offline / solo races pause (and the music pauses with them).
  /// * Online races are **never** paused: the authoritative match keeps
  ///   simulating and syncing; only the local input buffer is flushed.
  ///
  /// Returns `true` when the race was paused by this call.
  bool handleAppInterrupted() {
    inputGate.clear();
    if (demo || isOnline) return false;
    if (race.over || _paused) return false;
    setPaused(true);
    return true;
  }

  /// Application back in the foreground. Offline races stay paused behind the
  /// pause menu until the player resumes; online races ask the room layer to
  /// verify the connection and re-sync the clock.
  void handleAppResumed() {
    inputGate.clear();
    if (isOnline) room?.onAppResumed();
  }

  void activateSprint() {
    if (demo || _paused || menuOpen || !started) return;
    if (!inputGate.accept(InputAction.sprint, wall)) return;
    if (isOnlineGuest) {
      final inp = race.queuePlayerAction(InputAction.sprint);
      if (inp != null) {
        room?.sendInput(
          seed: seed,
          seq: inp.seq,
          tick: inp.tick,
          action: inp.action,
        );
      }
    } else {
      race.sprintPlayer();
    }
  }

  void activateSkill() {
    if (demo || _paused || menuOpen || !started) return;
    if (!inputGate.accept(InputAction.skill, wall)) return;
    final p = race.player;
    if (p.skill == SkillKind.uppercut &&
        race.skillTarget(p) == null &&
        p.knock <= 0) {
      _flash = _FlashNotice(
        kind: 'whiff',
        at: race.time,
        skill: SkillKind.uppercut,
      );
      pushHudNow();
      return;
    }
    if (isOnlineGuest) {
      final inp = race.queuePlayerAction(InputAction.skill);
      if (inp != null) {
        room?.sendInput(
          seed: seed,
          seq: inp.seq,
          tick: inp.tick,
          action: inp.action,
        );
      }
    } else {
      race.castPlayer();
    }
  }

  void sendEmote(int i) {
    if (demo || menuOpen || i < 0 || i >= EmoteCatalog.all.length) return;
    final last = emotes[race.player.id];
    if (last != null && wall - last.at < 0.8) return;
    if (isOnlineGuest) {
      final inp = race.queuePlayerAction(InputAction.emote, i);
      if (inp != null) {
        room?.sendInput(
          seed: seed,
          seq: inp.seq,
          tick: inp.tick,
          action: inp.action,
          emote: inp.emote,
        );
      }
    } else {
      race.emote(race.player, i);
    }
    pushHudNow();
  }

  void endNow() {
    if (!demo && !race.over) {
      race.end();
      _reportIfDone(immediate: true);
    }
  }

  /// Test-only: inject visual hitstop without skipping simulation.
  @visibleForTesting
  void debugSetHitstop(double seconds) {
    _hitstop = seconds;
  }

  void advanceTutorialLesson(int delta) {
    if (config.mode != GameMode.tutorial) return;
    final nextIdx =
        (race.lesson.clamp(0, TutorialLessons.all.length - 1) + delta).clamp(
          0,
          TutorialLessons.all.length - 1,
        );
    var targetChunk = 1;
    for (var k = 0; k < nextIdx; k++) {
      targetChunk += TutorialLessons.all[k].sections.length;
    }
    while (level.chunks.length <= targetChunk) {
      if (!generateNext(level, total)) break;
    }
    final targetX =
        targetChunk * GameConstants.chunkW + GameConstants.respawnDx;
    race.player.body.x = targetX;
    race.player.body.y = GameConstants.floorY - GameConstants.runnerH;
    race.player.body.g = 1;
    race.player.body.vy = 0;
    race.player.body.grounded = true;
    race.player.lastCheckpoint = targetX;
    race.lesson = nextIdx;
    final l = TutorialLessons.all[nextIdx];
    if (l.meter != null && l.meter! > 0) {
      race.player.meter = math.max(race.player.meter, l.meter!);
    }
    pushHudNow();
  }

  ({double x, double y, int g, bool done})? ghostAt(double t) {
    final rival = _rivalGhost;
    if (rival == null || rival.samples.isEmpty) return null;
    final s = rival.samples;
    final f = t / GhostSummary.step;
    final i = f.floor();
    if (i >= s.length - 1) {
      final last = s.last;
      return (x: last.x, y: last.y, g: last.g, done: true);
    }
    final a = s[i];
    final b = s[i + 1];
    final k = f - i;
    return (
      x: a.x + (b.x - a.x) * k,
      y: a.y + (b.y - a.y) * k,
      g: b.g,
      done: false,
    );
  }

  double _leadX() {
    // Finished racers must not pull chunk generation past the finish line —
    // that hitch was a major source of freeze/lag when someone else finished first.
    var lead = 0.0;
    for (final r in race.racers) {
      if (r.eliminated || r.finished) continue;
      if (r.body.x > lead) lead = r.body.x;
    }
    if (lead <= 0) {
      for (final r in race.racers) {
        if (!r.eliminated && r.body.x > lead) lead = r.body.x;
      }
    }
    return lead;
  }

  void _recycle() {
    if (!level.endless) return;
    recycleChunks(level, math.min(camX, race.keepFromX()));
    _warned.removeWhere((ci) => ci < level.recycledTo);
    // Offline Endless only: compact world origin so coordinates stay near zero
    // across multi-hour sessions. Never rebase during LAN multiplayer.
    if (!isOnline) {
      final dx = compactEndlessOrigin(level);
      if (dx > 0) _applyWorldShift(dx);
    }
  }

  void _applyWorldShift(double dx) {
    race.shiftWorldX(dx);
    camX -= dx;
    for (final p in particles.live) {
      p.x -= dx;
    }
    for (final fx in skillFx) {
      fx.x -= dx;
      fx.tx -= dx;
    }
    for (final entry in afterimages.entries) {
      final list = entry.value;
      for (var i = 0; i < list.length; i++) {
        final s = list[i];
        list[i] = (x: s.x - dx, y: s.y, g: s.g);
      }
    }
    if (samples.isNotEmpty) {
      for (var i = 0; i < samples.length; i++) {
        final s = samples[i];
        samples[i] = GhostSample(s.x - dx, s.y, s.g);
      }
    }
    _warned.clear();
  }

  void _ensureAhead(int margin, int budget) {
    if (_authoritativeOnly) {
      _recycle();
      return;
    }
    final lead = _leadX();
    var made = 0;
    while (level.chunks.length * GameConstants.chunkW <
            lead + GameConstants.chunkW * margin &&
        made < budget) {
      if (!generateNext(level, total)) break;
      made++;
    }
    if (made > 0) _recycle();
  }

  void _buildAhead(double ms) {
    if (_built || _authoritativeOnly) return;
    final want = level.endless
        ? _leadX() + GameConstants.chunkW * 6
        : double.infinity;
    if (level.chunks.length * GameConstants.chunkW >= want) return;
    final before = level.chunks.length;
    if (!generateFor(level, total, ms) && !level.endless) _built = true;
    if (level.chunks.length > before) _recycle();
  }

  String _importantSig() {
    final buf = StringBuffer(race.over ? '1' : '0');
    for (final r in race.racers) {
      buf.write(
        '|${r.finished ? 1 : 0}${r.eliminated ? 1 : 0}${r.body.dead ? 1 : 0}${r.emoteN}',
      );
    }
    return buf.toString();
  }

  void _pullNet() {
    final r = room;
    if (!isOnline || r == null) return;

    for (final id in r.departedIds) {
      race.dropRemote(id);
    }

    if (isOnlineHost) {
      for (final inp in r.takeGuestInputs()) {
        race.enqueueInput(inp.id, inp.toBuffered());
      }
      return;
    }

    for (final gm in r.takeGeometryMessages()) {
      applyAuthoritativeChunks(gm.geometry);
    }

    final snaps = r.takeSnapshots();
    if (snaps.isEmpty) return;

    if (!started && snaps.any((s) => s.msg.tick > 0)) {
      lights = 4;
      if (!demo) audio?.playSfx('go');
      started = true;
      race.running = true;
      race.grantStartProtect();
      _fpsT = 0;
      _fpsN = 0;
      _lowFpsStreak = 0;
    }

    var maxX = _leadX();
    for (final s in snaps) {
      for (final rs in s.msg.racers) {
        if (rs.x > maxX) maxX = rs.x;
      }
    }
    if (!_authoritativeOnly) {
      while (level.chunks.length * GameConstants.chunkW <
          maxX + GameConstants.chunkW * 2) {
        if (!generateNext(level, total)) break;
      }
    }

    for (final s in snaps) {
      race.applySnapshot(s.msg, s.receivedAtMs);
    }
    _handleEvents();
  }

  void _pushNet(double dt) {
    final r = room;
    if (!isOnlineHost || r == null) return;

    if (r.snapshot.anyGuestGenMismatch) {
      _streamPendingGeometry(r);
    }

    r.setHostTick(race.tick);
    _netT += dt;
    final sig = _importantSig();
    final urgent = sig != _lastImpSig || race.hasPendingSnapEvents();
    if (race.over && _sentOverSnap && !urgent) return;
    // Non-urgent cadence: ~20 Hz base, ~16 Hz with crowded lobbies to cut
    // JSON encode/broadcast cost while keeping controls responsive.
    final racerN = race.racers.length;
    final interval = !started
        ? 0.5
        : (urgent ? 0.033 : (racerN >= 6 ? 0.06 : 0.05));
    if (!urgent && _netT < interval) return;
    _netT = 0.0;
    _lastImpSig = sig;
    if (race.over) _sentOverSnap = true;
    r.sendSnapshot(race.exportSnapshot(seed));
  }

  void _streamPendingGeometry(RoomController r) {
    if (_sentGeometryUpTo >= level.chunks.length) return;
    // Send small batches (3 chunks max) to keep payloads safely under 64 KB.
    var cursor = _sentGeometryUpTo;
    while (cursor < level.chunks.length) {
      final batch = <Chunk>[];
      while (cursor < level.chunks.length && batch.length < 3) {
        final c = level.chunks[cursor];
        cursor++;
        if (c != null) batch.add(c);
      }
      if (batch.isNotEmpty) {
        r.sendGeometry(
          GeometryMsg(
            seed: seed,
            geometry: AuthoritativeLevelGeometry(
              genVersion: GameConstants.genVersion,
              mapId: level.map.id,
              seed: level.seed,
              track: level.track,
              endless: level.endless,
              speedBase: level.speedBase,
              speedGain: level.speedGain,
              speedMax: level.speedMax,
              finishX: level.finishX,
              checkpoints: List<double>.from(level.checkpoints),
              chunks: batch,
            ),
          ),
        );
      }
    }
    _sentGeometryUpTo = cursor;
  }

  void _completeGoal(LessonGoal goal) {
    if (!race.tutorial || _goalsDone.contains(goal)) return;
    final li = race.lesson.clamp(0, TutorialLessons.all.length - 1);
    if (TutorialLessons.all[li].goal != goal) return;
    _goalsDone.add(goal);
    _flash = _FlashNotice(kind: 'lesson', at: race.time);
    audio?.playSfx('lesson');
    audio?.buzz();
  }

  /// Last race-time a local switch FX burst was spawned (particle spam guard).
  double _lastSwitchFxAt = -99.0;

  void _handleEvents() {
    if (race.events.isEmpty) return;
    // Snapshot first — finish celebrations can emit EmoteEvents mid-loop.
    final batch = List<RaceEvent>.from(race.events);
    race.events.clear();
    for (final e in batch) {
      final b = e.racer.body;
      final feetY = b.g == 1 ? b.y + GameConstants.runnerH : b.y;
      final ch = CharacterCatalog.byId(e.racer.charId);

      switch (e) {
        case SwitchEvent():
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx('switch');
            _completeGoal(LessonGoal.flip);
            if (e.air) _completeGoal(LessonGoal.airflip);
          }
          if (quality != Quality.low) {
            final leftY = b.g == 1 ? b.y : b.y + GameConstants.runnerH;
            // Rapid FLIP taps must not flood the particle pool — keep a small
            // burst so the game stays at 60 FPS under button mash.
            var count = e.racer.isPlayer ? 8 : 3;
            if (e.racer.isPlayer) {
              final dtFx = race.time - _lastSwitchFxAt;
              if (dtFx < 0.08) {
                count = quality == Quality.high ? 3 : 0;
              }
              _lastSwitchFxAt = race.time;
            }
            if (count > 0) {
              particles.spawnSwitchBurst(
                ch.fx,
                ch.fxColors,
                b.x + GameConstants.runnerW / 2,
                leftY,
                b.g,
                count,
              );
            }
          }
          break;
        case SprintEvent():
          if (!demo && e.racer.isPlayer) {
            _completeGoal(LessonGoal.sprint);
            audio?.playSfx(e.overdrive ? 'overdrive' : 'sprint');
            if (e.sling) audio?.playSfx('sling');
            if (e.overdrive) {
              _flash = _FlashNotice(kind: 'overdrive', at: race.time);
            } else if (e.sling) {
              _flash = _FlashNotice(kind: 'sling', at: race.time);
            }
            shake = math.max(shake, e.overdrive ? 0.14 : 0.06);
          }
          if (quality != Quality.low) {
            final n = (e.racer.isPlayer ? 12 : 5) * (e.overdrive ? 2 : 1);
            particles.spawnSwitchBurst(
              ch.fx,
              ch.fxColors,
              b.x,
              b.y + GameConstants.runnerH / 2,
              b.g,
              n,
            );
            if (e.overdrive) {
              particles.spawnPerfect(
                b.x + GameConstants.runnerW / 2,
                b.y + GameConstants.runnerH / 2,
                ch.color,
              );
            }
          }
          break;
        case ChainEvent():
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx('chain');
            _flash = _FlashNotice(kind: 'chain', at: race.time);
          }
          break;
        case BumpEvent():
          final you = e.racer.isPlayer;
          final hit = e.target.isPlayer;
          if (!demo && (you || hit)) {
            audio?.playSfx('bump');
            _flash = you
                ? _FlashNotice(kind: 'bump', at: race.time, name: e.target.name)
                : _FlashNotice(
                    kind: 'bumped',
                    at: race.time,
                    name: e.racer.name,
                  );
            if (hit) shake = math.max(shake, 0.12);
          }
          final tb = e.target.body;
          if (quality != Quality.low) {
            particles.spawnDust(
              tb.x + GameConstants.runnerW / 2,
              tb.g == 1 ? tb.y + GameConstants.runnerH : tb.y,
              tb.g,
              6,
              const Color(0xFFFFFFFF),
            );
          }
          break;
        case OrbEvent():
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx('orb');
            _flash = _FlashNotice(kind: 'orb', at: race.time, skill: e.skill);
          }
          if (quality != Quality.low && (e.racer.isPlayer || !demo)) {
            particles.spawnBurst(
              b.x + GameConstants.runnerW / 2,
              b.y + GameConstants.runnerH / 2,
              const Color(0xFF5FE1FF),
              e.racer.isPlayer ? 10 : 4,
            );
          }
          break;
        case CastEvent():
          final cy = b.y + GameConstants.runnerH / 2;
          if (e.skill == SkillKind.quake) {
            skillFx.add(
              SkillFxItem(
                skill: SkillKind.quake,
                x: b.x + GameConstants.runnerW / 2,
                y: feetY,
                g: b.g,
                tx: 0,
                ty: 0,
                color: ch.color,
                at: wall,
              ),
            );
          }
          for (final t in e.targets) {
            final tb = t.body;
            if (e.skill == SkillKind.uppercut) {
              skillFx.add(
                SkillFxItem(
                  skill: SkillKind.uppercut,
                  x: b.x + GameConstants.runnerW,
                  y: cy,
                  g: tb.g,
                  tx: tb.x + GameConstants.runnerW / 2,
                  ty: tb.g == 1 ? tb.y + GameConstants.runnerH : tb.y,
                  color: ch.color,
                  at: wall,
                ),
              );
            }
          }
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx(e.skill == SkillKind.quake ? 'quake' : 'uppercut');
            _flash = e.targets.isNotEmpty
                ? _FlashNotice(
                    kind: 'hit',
                    at: race.time,
                    skill: e.skill,
                    name: e.targets.first.name,
                    n: e.targets.length,
                  )
                : _FlashNotice(kind: 'whiff', at: race.time, skill: e.skill);
            shake = math.max(shake, e.skill == SkillKind.quake ? 0.16 : 0.08);
            if (e.targets.isNotEmpty) {
              _hitstop = 0.06;
              audio?.buzz();
              _completeGoal(LessonGoal.hit);
            }
          }
          break;
        case KnockupEvent():
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx('knocked');
            _flash = _FlashNotice(
              kind: 'knocked',
              at: race.time,
              name: e.by,
              skill: e.skill,
            );
            shake = math.max(shake, 0.22);
            _hitstop = 0.09;
            audio?.buzz(true);
          }
          if (quality != Quality.low) {
            particles.spawnPerfect(
              b.x + GameConstants.runnerW / 2,
              b.y + GameConstants.runnerH / 2,
              const Color(0xFF5FE1FF),
            );
            particles.spawnDust(
              b.x + GameConstants.runnerW / 2,
              b.g == 1 ? b.y + GameConstants.runnerH : b.y,
              b.g,
              8,
              const Color(0xFFFFFFFF),
            );
          }
          break;
        case EmoteEvent():
          emotes[e.racer.id] = (i: e.emoteIndex, at: wall);
          if (!demo) audio?.playSfx('emote');
          break;
        case PadEvent():
          if (!demo && e.racer.isPlayer) {
            audio?.playSfx('pad');
            _completeGoal(LessonGoal.pad);
          }
          if (quality != Quality.low) {
            particles.spawnDust(
              b.x + 4,
              feetY,
              b.g,
              6,
              const Color(0xFFFFC928),
            );
          }
          break;
        case KnockoutEvent():
          _knocked = (name: e.racer.name, at: race.time, you: e.racer.isPlayer);
          particles.spawnBurst(
            b.x + GameConstants.runnerW / 2,
            b.y + GameConstants.runnerH / 2,
            e.racer.color,
            14,
          );
          if (!demo) audio?.playSfx('knockout');
          if (e.racer.isPlayer) {
            shake = 0.3;
            _localKoAt ??= wall;
          }
          break;
        case EliminatedEvent():
          particles.spawnBurst(
            b.x + GameConstants.runnerW / 2,
            b.y + GameConstants.runnerH / 2,
            e.racer.color,
            14,
          );
          if (e.racer.isPlayer) _localKoAt ??= wall;
          break;
        case PerfectEvent():
          if (!demo) audio?.playSfx('perfect');
          _flash = _FlashNotice(kind: 'perfect', at: race.time);
          _completeGoal(LessonGoal.perfect);
          if (quality != Quality.low) {
            particles.spawnPerfect(
              b.x + GameConstants.runnerW / 2,
              b.y + GameConstants.runnerH / 2,
              e.racer.color,
            );
          }
          shake = math.max(shake, 0.08);
          break;
        case LandEvent():
          // Land SFX/dust only for the local runner — AI land spam during
          // multi-racer races was a measurable hitch under rapid flips.
          if (!demo && e.racer.isPlayer) audio?.playSfx('land');
          if (quality != Quality.low && e.racer.isPlayer) {
            final landCount = (race.time - _lastSwitchFxAt) < 0.1 ? 2 : 5;
            particles.spawnDust(b.x + 4, feetY, b.g, landCount);
          }
          break;
        case DeathEvent():
          particles.spawnBurst(
            b.x + GameConstants.runnerW / 2,
            b.y + GameConstants.runnerH / 2,
            e.racer.color,
            e.racer.isPlayer ? 18 : 8,
          );
          if (e.racer.isPlayer && !demo) {
            audio?.playSfx('death');
            shake = 0.25;
            audio?.buzz(true);
          }
          break;
        case RespawnEvent():
          break;
        case CheckpointEvent():
          if (!demo) audio?.playSfx('checkpoint');
          _flash = _FlashNotice(kind: 'checkpoint', at: race.time);
          _completeGoal(LessonGoal.checkpoint);
          break;
        case FinishEvent():
          // One celebration per racer — ignore duplicate finish events.
          if (!_finishCelebrated.add(e.racer.id)) break;
          if (e.racer.isPlayer && !demo) {
            audio?.playSfx('finish');
            if (photoActive) flashWhite = 1.0;
          }
          if (e.racer.ai &&
              !e.racer.remote &&
              !demo &&
              _rng.nextDouble() < 0.45) {
            final idx = e.position == 1
                ? (_rng.nextBool() ? 0 : 1)
                : (_rng.nextBool() ? 2 : 3);
            race.emote(e.racer, idx);
          }
          break;
      }
    }
    // Emotes emitted during finish handling stay queued for the next drain.
  }

  void update(double rawDt) {
    if (_disposed) return;
    final dt = rawDt.clamp(0.0, 0.1);
    _trackPerfFrame(dt);
    if (_paused && !isOnline) {
      _fpsT = 0;
      _fpsN = 0;
      _lowFpsStreak = 0;
      return;
    }

    wall += dt;
    _pullNet();

    final startAt = config.online?.startAt;
    final synced = (startAt != null && room != null)
        ? racePhase(room!.netNowMs, startAt, lineupTime)
        : null;

    if (!started) {
      phaseT = synced != null ? synced.phaseT : (phaseT + dt);
      if (!isOnline || isOnlineHost) {
        for (final be in _botEmotes) {
          if (be.at >= 0 && phaseT >= be.at && phaseT < lineupTime) {
            be.at = -1;
            if (_rng.nextDouble() < 0.6) {
              race.emote(be.racer, be.emoteIndex);
            }
          }
        }
      }
      final lp = phaseT - lineupTime;
      final next = synced != null
          ? synced.lights
          : (lp < 0.6 ? 0 : math.min(4, ((lp - 0.6) / 0.7).floor() + 1));
      if (next != lights) {
        lights = next;
        if (!demo && lights >= 1 && lights <= 3) audio?.playSfx('beep');
        if (lights == 4) {
          if (!demo) audio?.playSfx('go');
          started = true;
          race.running = true;
          race.grantStartProtect();
          _fpsT = 0;
          _fpsN = 0;
          _lowFpsStreak = 0;
          pushHudNow();
        }
      }
    }

    // Frame pacing / thermal quality drop: sustained <30 FPS or heavy frame
    // times (thermal throttling) steps High→Medium→Low and stays there.
    if (started &&
        !demo &&
        !race.over &&
        quality != Quality.low &&
        race.time > 1.5 &&
        dt < 0.12) {
      _fpsT += dt;
      _fpsN++;
      if (dt >= 0.045) {
        // Count thermally heavy frames extra so phones drop quality sooner.
        _fpsN = math.max(0, _fpsN - 1);
      }
      if (_fpsT >= 3.0) {
        final fps = _fpsN / _fpsT;
        if (fps < 30.0) {
          _lowFpsStreak++;
          if (_lowFpsStreak >= 2 && wall - _lastDrop > 6.0) {
            _lastDrop = wall;
            _lowFpsStreak = 0;
            quality = quality == Quality.high ? Quality.medium : Quality.low;
            _flash = _FlashNotice(kind: 'gfx', at: race.time);
            onQualityDrop?.call(quality);
          }
        } else {
          _lowFpsStreak = 0;
        }
        _fpsT = 0;
        _fpsN = 0;
      }
    }

    // Hitstop is visual-only (camera shake / juice). Never skip simulation —
    // early-returning here froze every other racer when a knockup/skill landed
    // near the finish line.
    if (_hitstop > 0) {
      _hitstop -= dt;
    }

    // Photo finish is visual-only (letterbox). Never throttle the simulation —
    // slowing to 0.28x when a rival hit the line felt like a freeze and blocked
    // remaining racers from finishing cleanly.
    final photoFx = !isOnline && photoActive;
    if (started && !race.over) {
      final me = race.player;
      // Abort photo FX the moment anyone else finishes first.
      if (photoActive &&
          race.finishOrder.isNotEmpty &&
          !race.finishOrder.first.isPlayer) {
        _photoUntil = 0;
      }
      if (!demo &&
          !_photoDone &&
          level.finishX != null &&
          !me.finished &&
          !me.eliminated &&
          race.finishOrder.isEmpty) {
        final toLine = level.finishX! - me.body.x;
        final sp = speedAt(level, me.body.x);
        if (toLine > 0 && toLine < sp * 0.3) {
          final rivalNear = race.racers.any(
            (r) =>
                r != me &&
                !r.eliminated &&
                !r.finished &&
                !r.body.dead &&
                (r.body.x - me.body.x).abs() < sp * 0.35,
          );
          if (rivalNear) {
            _photoUntil = wall + 0.85;
            _photoDone = true;
            audio?.playSfx('photo');
          }
        }
      }

      _acc += dt;
      final behind = synced != null ? (synced.raceTime - race.time) : 0.0;
      if (synced != null) {
        _acc = math.max(0.0, behind);
      }
      final cap = synced != null ? (behind > 1.0 ? 30 : 8) : 5;
      var steps = 0;
      while (_acc >= GameConstants.dt && steps < cap) {
        _ensureAhead(2, 3);
        _flushBufferedFlip();
        race.step();
        _handleEvents();
        if (!demo &&
            !isOnline &&
            !race.player.finished &&
            race.time >= samples.length * GhostSummary.step &&
            samples.length < GhostSummary.maxSamples) {
          final pb = race.player.body;
          samples.add(
            GhostSample(
              (pb.x * 10).round() / 10.0,
              (pb.y * 10).round() / 10.0,
              pb.g,
            ),
          );
        }
        _acc -= GameConstants.dt;
        steps++;
      }
      if (synced == null && steps == cap) _acc = 0.0;
    }

    race.tickVisuals(dt);
    if (isOnlineGuest) {
      race.interpolateRemotes(_mono.elapsedMicroseconds / 1000.0);
    }
    _buildAhead(4.0);
    _pushNet(dt);
    _handleEvents();
    _updateParticles(dt);
    if (shake > 0) shake = math.max(0.0, shake - dt);
    if (flashWhite > 0) flashWhite = math.max(0.0, flashWhite - dt * 2.5);

    if (!demo &&
        started &&
        !race.over &&
        !race.player.finished &&
        !race.player.eliminated) {
      final inPeak =
          level
              .chunkAt((race.player.body.x / GameConstants.chunkW).floor())
              ?.peak ??
          false;
      final intensity = race.player.sprint > 0
          ? (race.player.overdrive ? 2 : 1)
          : (inPeak ? 1 : 0);
      audio?.tickMusic(intensity, slow: photoFx);
    } else if (race.over) {
      audio?.stopMusic();
    }

    if (!demo && started && !race.over) {
      final pb = race.player.body;
      final reach = speedAt(level, pb.x) * 1.4;
      final ci = ((pb.x + reach) / GameConstants.chunkW).floor();
      final c = level.chunkAt(ci);
      _danger = (c?.peak ?? false) && c!.x > pb.x && !race.player.finished;
      if (_danger && !_warned.contains(ci)) {
        _warned.add(ci);
        audio?.playSfx('danger');
      }
    }

    if (race.tutorial && started && !race.over) {
      final pl = race.player;
      _ceilT = pl.body.grounded && pl.body.g == -1 && !pl.body.dead
          ? _ceilT + dt
          : 0.0;
      if (_ceilT > 0.4) _completeGoal(LessonGoal.ceiling);
      _slipT = pl.slip ? _slipT + dt : 0.0;
      if (_slipT > 0.5) _completeGoal(LessonGoal.slip);
    }

    // Prune expired skill effects even when running headless (without Flame render)
    if (skillFx.isNotEmpty) {
      for (var i = skillFx.length - 1; i >= 0; i--) {
        if (wall - skillFx[i].at > 0.3) {
          skillFx.removeAt(i);
        }
      }
    }

    // Afterimages (keep list instances pre-allocated per racer)
    for (final r in race.racers) {
      if (r.sprint <= 0) {
        afterimages[r.id]?.clear();
        continue;
      }
      final list = afterimages[r.id] ??= <({double x, double y, int g})>[];
      list.insert(0, (x: r.body.x, y: r.body.y, g: r.body.g));
      if (list.length > 10) list.length = 10;
    }

    // Dust & element trails
    final p = race.player;
    if (started &&
        !demo &&
        quality != Quality.low &&
        p.body.grounded &&
        !p.body.dead &&
        !p.finished) {
      _dustT += dt;
      if (_dustT > 0.1) {
        _dustT = 0.0;
        particles.spawnDust(
          p.body.x + 2,
          p.body.g == 1 ? p.body.y + GameConstants.runnerH : p.body.y,
          p.body.g,
          1,
        );
      }
    }

    if (started && quality != Quality.low) {
      for (final r in race.racers) {
        if (r.eliminated ||
            r.body.dead ||
            (quality == Quality.medium && !r.isPlayer)) {
          continue;
        }
        if ((r.body.x - camX - 320).abs() > 380) continue;
        final every = r.isPlayer ? (r.boost > 0 ? 0.02 : 0.045) : 0.1;
        final curT = (_trailT[r.id] ?? 0.0) + dt;
        if (curT < every) {
          _trailT[r.id] = curT;
          continue;
        }
        _trailT[r.id] = 0.0;
        final ch = CharacterCatalog.byId(r.charId);
        particles.spawnTrail(
          ch.fx,
          ch.fxColors,
          r.body.x + 1,
          r.body.y + GameConstants.runnerH * (0.35 + _rng.nextDouble() * 0.4),
          r.body.g,
        );
      }
    }

    // Smooth camera follow + subject pan + speed lead (frame-rate independent)
    var subject = p;
    final localDoneSpectating = !demo &&
        !level.endless &&
        (p.eliminated || p.finished) &&
        !race.over &&
        race.racers.any(
          (r) => !r.isPlayer && !r.eliminated && !r.finished,
        );
    if (demo || p.eliminated || localDoneSpectating) {
      // Auto-enter spectator follow when knocked out OR finished while others race.
      bool watchable(Racer r) =>
          !r.isPlayer && !r.eliminated && !r.finished && !r.body.dead;
      if (!demo &&
          (p.eliminated || p.finished) &&
          watchId == null) {
        Racer? lead;
        for (final r in race.racers) {
          if (!watchable(r)) continue;
          if (lead == null || r.body.x > lead.body.x) lead = r;
        }
        watchId = lead?.id;
      }
      Racer? picked;
      if (!demo && watchId != null) {
        for (final r in race.racers) {
          if (r.id == watchId && watchable(r)) {
            picked = r;
            break;
          }
        }
        // Spectated runner finished/KO → pick another active rival.
        if (picked == null) {
          Racer? lead;
          for (final r in race.racers) {
            if (!watchable(r)) continue;
            if (lead == null || r.body.x > lead.body.x) lead = r;
          }
          watchId = lead?.id;
          picked = lead;
        }
      }
      if (picked != null) {
        subject = picked;
      } else {
        Racer? held;
        if (_followId != null) {
          for (final r in race.racers) {
            if (r.id == _followId && watchable(r)) {
              held = r;
              break;
            }
          }
        }
        var best = held ?? subject;
        for (final r in race.racers) {
          if (watchable(r) &&
              r.body.x > best.body.x + (r == held || held == null ? 0 : 48)) {
            best = r;
          }
        }
        subject = best;
      }
    }
    if (subject.id != _followId) {
      if (_followId != null) _panT = 0.45;
      _followId = subject.id;
    }
    _panT = math.max(0.0, _panT - dt);
    final leadTarget = subject.sprint > 0 && !subject.finished
        ? (subject.overdrive ? 105.0 : 135.0)
        : 170.0;
    final leadK = 1.0 - math.exp(-5.0 * dt);
    _lead += (leadTarget - _lead) * leadK;
    final sxTarget =
        (subject.body.dead ? subject.lastCheckpoint : subject.body.x) - _lead;
    final camRate = (subject.body.dead || _panT > 0) ? 4.0 : 12.0;
    final k = 1.0 - math.exp(-camRate * dt);
    camX += (math.max(GameConstants.startX - 170, sxTarget) - camX) * k;

    // Live speedometer smoothing
    List<Racer>? rankedTick;
    if (!demo) {
      final x = p.body.x;
      if (started &&
          !race.over &&
          !p.finished &&
          !p.body.dead &&
          _lastX != null &&
          dt > 0) {
        final dx = x - _lastX!;
        final v = (dx >= 0 && dx < 200) ? dx / dt : _liveSpeed;
        _liveSpeed += (v - _liveSpeed) * (1.0 - math.exp(-10.0 * dt));
      } else if (p.body.dead || p.finished || !started) {
        _liveSpeed += (0.0 - _liveSpeed) * (1.0 - math.exp(-6.0 * dt));
      }
      _lastX = x;
      rankedTick = race.ranking();
      liveTickNotifier.value = buildLiveTick(rankedOverride: rankedTick);
    }

    if (race.over && _overAt == null) _overAt = wall;

    // Finished locals keep the placement banner; do NOT end the match early.
    // Rivals continue until _checkOver (all done / eliminated / waitLimit).
    // Eliminated locals stay in Spectator — never open Final Standings early.
    if (!demo &&
        !level.endless &&
        race.player.finished &&
        !race.player.eliminated) {
      _finishCelebrateAt ??= wall;
    }

    // Results only after the match is actually over (incl. KO spectator waits).
    _reportIfDone(immediate: false);

    _hudT += dt;
    // Online / crowded races: refresh HUD a bit less often to cut widget churn.
    final hudInterval = isOnline && race.racers.length >= 6 ? 0.08 : 0.05;
    if (_hudT >= hudInterval) {
      _hudT = 0.0;
      final nextHud = buildHud(rankedOverride: rankedTick);
      final sig = _hudSignatureFor(nextHud);
      final forceTick =
          nextHud.phase != RacePhase.racing ||
          nextHud.eliminated ||
          (!demo && nextHud.time < 0.8);
      if (forceTick || sig != _lastHudSig) {
        _lastHudSig = sig;
        hudNotifier.value = nextHud;
      }
    }
    _emitPerf();
  }

  void _trackPerfFrame(double dt) {
    _perfWindow += dt;
    _perfFrames++;
    final frameMs = dt * 1000.0;
    _perfFrameTotalMs += frameMs;
    if (frameMs > _perfFrameMaxMs) _perfFrameMaxMs = frameMs;
  }

  void _emitPerf() {
    if (_perfWindow < 1.0) return;
    var afterimagesCount = 0;
    for (final trail in afterimages.values) {
      afterimagesCount += trail.length;
    }
    perfNotifier.value = RuntimePerfSnapshot(
      fps: (_perfFrames / _perfWindow).round(),
      avgFrameMs: _perfFrameTotalMs / (_perfFrames <= 0 ? 1 : _perfFrames),
      maxFrameMs: _perfFrameMaxMs,
      particles: particles.live.length,
      skillFx: skillFx.length,
      afterimages: afterimagesCount,
      netSnapshotQueue: room?.debugPendingSnapshots ?? 0,
      netInputQueue: room?.debugPendingInputs ?? 0,
      audioLiveSfx: audio?.debugActiveSfxPlayers ?? 0,
    );
    _perfWindow = 0.0;
    _perfFrames = 0;
    _perfFrameTotalMs = 0.0;
    _perfFrameMaxMs = 0.0;
  }

  void _updateParticles(double dt) {
    // Under frame pressure we step particles at a fixed lower cadence to keep
    // gameplay simulation responsive while preserving visual continuity.
    final degraded = dt >= (1.0 / 40.0) || quality == Quality.low;
    if (!degraded) {
      particles.update(dt);
      return;
    }
    _particleStepCarry += dt;
    const step = 1.0 / 45.0;
    if (_particleStepCarry < step) return;
    particles.update(_particleStepCarry.clamp(step, 0.08));
    _particleStepCarry = 0.0;
  }

  void _reportIfDone({required bool immediate}) {
    if (_reported) return;
    // Never open Final Standings while the race is still running — eliminated
    // locals spectate until host/rules declare the race over.
    if (!race.over) return;
    // Auto-show Final Standings almost immediately — no button press required.
    if (!immediate &&
        (_overAt == null || wall - _overAt! <= (demo ? 0.05 : 0.12))) {
      return;
    }
    _reported = true;
    audio?.stopMusic();
    if (isOnlineHost) {
      room?.markRaceOver();
    }
    onOver?.call(
      RaceSummary(
        standings: race.standings(
          config.mode == GameMode.tournament ? CupState.tournamentPoints : null,
        ),
        mapId: mapId,
        mode: config.mode,
        time: race.player.finishTime ?? race.time,
        seed: seed,
        length: config.length,
        track: config.track,
        rules: config.rules,
        perfects: race.player.perfects,
        samples: !demo && !isOnline && race.player.finished
            ? List<GhostSample>.from(samples)
            : null,
        lessons: race.tutorial
            ? (() {
                final goals = TutorialLessons.all
                    .where((l) => l.goal != null)
                    .toList(growable: false);
                return (
                  done: goals.where((l) => _goalsDone.contains(l.goal)).length,
                  total: goals.length,
                  missed: goals
                      .where((l) => !_goalsDone.contains(l.goal))
                      .map((l) => l.title)
                      .toList(growable: false),
                );
              })()
            : null,
      ),
    );
  }

  LiveTick buildLiveTick({List<Racer>? rankedOverride}) {
    final p = race.player;
    final ranked = rankedOverride ?? race.ranking();
    final pAt = p.body.dead ? p.lastCheckpoint : p.body.x;
    return LiveTick(
      time: p.finished ? (p.finishTime ?? race.time) : race.time,
      kmh: math.max(0, (_liveSpeed / 1.5).round()),
      progress: race.progressOf(p),
      distance: math.max(
        0,
        jsRound(
          (p.bestX + level.worldShiftX - GameConstants.startX) /
              GameConstants.tile,
        ),
      ),
      position: ranked.indexOf(p) + 1,
      racers: race.racers.length,
      endless: level.endless,
      field: <LiveRunner>[
        for (final r in ranked)
          LiveRunner(
            id: r.id,
            name: r.name,
            charId: r.charId,
            color: r.color,
            isPlayer: r.isPlayer,
            isHuman: !r.ai,
            progress: race.progressOf(r),
            gapMeters: jsRound(
              ((r.body.dead ? r.lastCheckpoint : r.body.x) - pAt) /
                  GameConstants.tile,
            ),
            finished: r.finished,
            eliminated: r.eliminated,
            dead: r.body.dead,
          ),
      ],
    );
  }

  void pushHudNow() {
    if (_disposed) return;
    final ranked = race.ranking();
    liveTickNotifier.value = buildLiveTick(rankedOverride: ranked);
    final nextHud = buildHud(rankedOverride: ranked);
    _lastHudSig = _hudSignatureFor(nextHud);
    hudNotifier.value = nextHud;
  }

  String _hudSignatureFor(HudState h) =>
      '${h.phase.index}|${h.lights}|${h.lives}|${h.knockIn?.ceil()}|'
      '${h.chaseGap}|${h.ghostGap}|${h.shielded}|${h.dead}|'
      '${h.dead ? h.respawnIn.toStringAsFixed(1) : ''}|'
      '${(h.meter * 100).round()}|${h.sprintReady}|${h.overdriveReady}|'
      '${h.sprinting}|${h.overdrive}|${h.unlockedSprint}|${h.unlockedSkill}|'
      '${h.skill?.index}|${h.skillTarget}|${h.knockedUp}|${h.eliminated}|'
      '${h.finishedPos}|${h.sprintFinish}|${h.canEmote}|${h.endless}|'
      '${h.banner?.text}|${h.banner?.sub}|${h.callout?.text}|${h.callout?.tone}|'
      '${h.lesson?.index}|${h.lesson?.done}|${h.hintTitle}|${h.hintText}|'
      '${h.field.length}';

  HudCallout? _currentCallout() {
    final f = _flash;
    if (f == null || (race.time - f.at).abs() > 1.4) return null;
    switch (f.kind) {
      case 'overdrive':
        return const HudCallout(text: 'OVERDRIVE!', tone: 'accent');
      case 'sling':
        return const HudCallout(text: 'SLINGSHOT!', tone: 'good');
      case 'chain':
        return const HudCallout(text: 'CHAIN BOOST!', tone: 'accent');
      case 'perfect':
        return const HudCallout(text: 'PERFECT FLIP!', tone: 'accent');
      case 'checkpoint':
        return const HudCallout(text: 'CHECKPOINT!', tone: 'good');
      case 'bump':
        return HudCallout(
          text: 'BUMPED ${f.name?.toUpperCase() ?? ''}',
          tone: 'good',
        );
      case 'bumped':
        return HudCallout(
          text: 'CLIPPED BY ${f.name?.toUpperCase() ?? ''}',
          tone: 'bad',
        );
      case 'orb':
        return HudCallout(
          text: '${f.skill?.name.toUpperCase() ?? 'SKILL'} READY',
          tone: 'accent',
        );
      case 'hit':
        return HudCallout(
          text: f.skill == SkillKind.quake
              ? 'QUAKE ×${f.n ?? 1}'
              : 'HIT ${f.name?.toUpperCase() ?? ''}',
          tone: 'good',
        );
      case 'whiff':
        return const HudCallout(text: 'NO TARGET IN RANGE', tone: 'bad');
      case 'knocked':
        return HudCallout(
          text: 'LAUNCHED BY ${f.name?.toUpperCase() ?? ''}',
          tone: 'bad',
        );
      case 'lesson':
        return const HudCallout(text: 'GOAL CLEAR!', tone: 'good');
      case 'gfx':
        return HudCallout(
          text: 'GRAPHICS: ${quality.name.toUpperCase()}',
          tone: 'accent',
        );
      default:
        return null;
    }
  }

  HudBanner? _currentBanner(Racer p, int? finishedPos) {
    // Brief KO banner, then spectator chrome takes over (not permanent overlay).
    if (p.eliminated &&
        _localKoAt != null &&
        wall - _localKoAt! < 2.4) {
      return const HudBanner(
        text: 'KNOCKED OUT',
        sub: 'Spectating active runners',
        big: true,
        isDanger: true,
      );
    }
    if (p.finished && finishedPos != null) {
      return HudBanner(
        text: '$finishedPos${ordinal(finishedPos)} PLACE',
        sub: formatRaceTime(p.finishTime ?? race.time),
        big: true,
        isAccent: finishedPos == 1,
      );
    }
    if (_knocked != null && (race.time - _knocked!.at).abs() < 2.0) {
      return HudBanner(
        text: _knocked!.you
            ? 'ELIMINATED'
            : '${_knocked!.name.toUpperCase()} KNOCKED OUT',
        isDanger: true,
      );
    }
    if (_danger) {
      return const HudBanner(
        text: 'PEAK AHEAD',
        sub: 'Stay sharp',
        isDanger: true,
      );
    }
    return null;
  }

  HudState buildHud({List<Racer>? rankedOverride}) {
    final p = race.player;
    final ranked = rankedOverride ?? race.ranking();
    final li = race.tutorial ? math.max(0, race.lesson) : -1;
    final l = li >= 0 && li < TutorialLessons.all.length
        ? TutorialLessons.all[li]
        : null;

    bool taught(String u) {
      if (u == 'sprint' && !race.arcade) return false;
      if (!race.tutorial) return true;
      if (l == null) return false;
      return u == 'sprint' ? l.unlockSprint : l.unlockSkill;
    }

    final phase = race.over
        ? RacePhase.over
        : started
        ? RacePhase.racing
        : phaseT < lineupTime
        ? RacePhase.lineup
        : RacePhase.countdown;

    final finishedPos = p.finished ? race.finishOrder.indexOf(p) + 1 : null;
    final pAt = p.body.dead ? p.lastCheckpoint : p.body.x;
    final gh = ghostAt(race.time);

    final field = <HudRacer>[
      for (var i = 0; i < ranked.length; i++)
        HudRacer(
          id: ranked[i].id,
          name: ranked[i].name,
          charId: ranked[i].charId,
          color: ranked[i].color,
          isPlayer: ranked[i].isPlayer,
          isHuman: !ranked[i].ai,
          progress: race.progressOf(ranked[i]),
          gapMeters: jsRound(
            ((ranked[i].body.dead
                        ? ranked[i].lastCheckpoint
                        : ranked[i].body.x) -
                    pAt) /
                GameConstants.tile,
          ),
          dead: ranked[i].body.dead,
          finished: ranked[i].finished,
          finishTime: ranked[i].finishTime,
          eliminated: ranked[i].eliminated,
          lives: race.livesLeft(ranked[i]),
          place: i + 1,
          emoteText: () {
            final r = ranked[i];
            final em = emotes[r.id];
            if (em == null || wall - em.at >= 1.8) return null;
            return EmoteCatalog.textFor(r.charId, em.i);
          }(),
        ),
    ];

    final hint = level.hints
        .where((h) => p.body.x >= h.x0 && p.body.x < h.x1)
        .firstOrNull;

    return HudState(
      phase: phase,
      lights: lights,
      time: p.finished ? (p.finishTime ?? race.time) : race.time,
      position: ranked.indexOf(p) + 1,
      racers: race.racers.length,
      progress: race.progressOf(p),
      distance: math.max(
        0,
        jsRound(
          (p.bestX + level.worldShiftX - GameConstants.startX) /
              GameConstants.tile,
        ),
      ),
      kmh: math.max(0, (_liveSpeed / 1.5).round()),
      field: field,
      rules: config.rules,
      endless: level.endless,
      lives: race.livesLeft(p),
      maxLives: GameConstants.lives,
      meter: p.meter,
      sprintReady: p.meter >= sprintCost && p.sprint <= 0,
      overdriveReady: p.meter >= 1.0 && p.sprint <= 0,
      sprinting: p.sprint > 0,
      overdrive: p.sprint > 0 && p.overdrive,
      skills: race.skillsOn,
      unlockedSprint: taught('sprint'),
      unlockedSkill: taught('skill'),
      skill: p.skill,
      skillTarget: p.skill == SkillKind.uppercut
          ? race.skillTarget(p)?.name
          : null,
      knockedUp: p.knock > 0,
      dead: p.body.dead,
      respawnIn: math.max(0.0, p.respawnTimer),
      finishedPos: finishedPos,
      eliminated: p.eliminated,
      shielded: !p.body.dead && p.protect > 0 && p.deaths > 0,
      danger: _danger,
      sprintFinish: !level.endless && race.progressOf(p) > 0.9 && !p.finished,
      canEmote: !demo && (!started || p.finished || p.eliminated),
      perfects: p.perfects,
      knockIn: config.rules == RuleSet.knockout && !level.endless
          ? math.max(0.0, race.nextKnock - race.time)
          : null,
      chaseGap: config.rules == RuleSet.chase && !p.finished && !p.eliminated
          ? math.max(0, jsRound((p.body.x - race.chaseX) / GameConstants.tile))
          : null,
      ghostGap: gh != null && !p.finished
          ? jsRound((p.bestX - gh.x) / GameConstants.tile)
          : null,
      callout: _currentCallout(),
      banner: _currentBanner(p, finishedPos),
      lesson: l != null
          ? LessonInfo(
              index: li,
              total: TutorialLessons.all.length,
              title: l.title,
              text: l.text,
              goal: l.goalText,
              done: l.goal != null && _goalsDone.contains(l.goal),
            )
          : null,
      hintTitle: hint?.title,
      hintText: hint?.text,
    );
  }
}
