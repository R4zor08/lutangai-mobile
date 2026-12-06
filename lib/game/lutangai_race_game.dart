import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../core/theme.dart';
import '../maps/level.dart';
import '../models/enums.dart';
import '../services/sprite_cache.dart';
import 'particles.dart';
import 'race_controller.dart';
import 'race_engine.dart';
import 'runner_component.dart';
import 'track_renderer.dart';

/// Full Flame race engine hosting a fill-screen camera (logical height 360),
/// world track, pooled particle emitters, character atlas runners, and VFX.
class LutangaiRaceGame extends FlameGame with TapCallbacks {
  LutangaiRaceGame({required this.controller}) : super(camera: CameraComponent()) {
    // Multiplayer races must never freeze the authoritative match when this
    // device is backgrounded; single-player races pause with the app.
    pauseWhenBackgrounded = !controller.isOnline;
  }

  final RaceController controller;
  final math.Random _shakeRng = math.Random();
  final Vector2 _camPos = Vector2.zero();

  ui.Image? _bgImage;
  final Map<String, ui.Image> _atlases = <String, ui.Image>{};
  final List<RunnerWorldComponent> _runnerComponents = <RunnerWorldComponent>[];
  final TrackPictureCache _pictureCache = TrackPictureCache();
  bool _engineReady = false;
  int _originEpochSeen = 0;
  _TrackBackdropComponent? _backdrop;

  TrackPictureCache get debugPictureCache => _pictureCache;

  void _applyFillViewport(Vector2 canvasSize) {
    if (canvasSize.y <= 0 || canvasSize.x <= 0) return;
    final aspect = canvasSize.x / canvasSize.y;
    // Lock world height to the design floor/ceiling band; expand width on
    // ultra-wide phones so the Flame view fills the screen (no black bars)
    // while collision geometry stays unchanged.
    final worldH = GameConstants.viewH;
    final worldW = (worldH * aspect).clamp(
      GameConstants.viewW,
      GameConstants.viewW * 1.5,
    );
    camera.viewfinder.visibleGameSize = Vector2(worldW, worldH);
    controller.viewWidth = worldW;
    _backdrop?.size = Vector2(worldW, worldH);
  }

  @override
  Color backgroundColor() => LutangaiColors.ink;

  Future<ui.Image?> _loadSharedAsset(
    String cachePath,
    String flamePath,
  ) async {
    final shared =
        SpriteAssetCache.instance.imageOf(cachePath) ??
        await SpriteAssetCache.instance.load(cachePath);
    if (shared != null) return shared;
    try {
      return await images.load(flamePath);
    } catch (_) {
      return null;
    }
  }

  void _syncEnginePause() {
    if (!_engineReady || controller.isOnline) return;
    if (controller.paused) {
      if (!paused) pauseEngine();
    } else {
      if (paused) resumeEngine();
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _applyFillViewport(size);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewfinder.position = Vector2(controller.camX, 0);
    _applyFillViewport(size);

    final bgFile = controller.level.map.theme.bgFile;
    _bgImage = await _loadSharedAsset(
      LutangaiAssets.mapBackground(bgFile),
      LutangaiAssets.mapBackgroundFlame(bgFile),
    );

    final loadedChars = <String>{};
    for (final r in controller.race.racers) {
      if (!loadedChars.add(r.charId)) continue;
      final atlas = await _loadSharedAsset(
        LutangaiAssets.characterAtlas(r.charId),
        LutangaiAssets.characterAtlasFlame(r.charId),
      );
      if (atlas != null) _atlases[r.charId] = atlas;
    }

    _backdrop = _TrackBackdropComponent(
      controller: controller,
      bgImage: _bgImage,
    )..size = Vector2(controller.viewWidth, GameConstants.viewH);
    camera.backdrop.add(_backdrop!);

    world.add(
      _TrackWorldComponent(
        controller: controller,
        pictureCache: _pictureCache,
      ),
    );
    world.add(_GhostWorldComponent(controller: controller, atlases: _atlases));

    for (final r in controller.race.racers.reversed) {
      final comp = RunnerWorldComponent(
        racer: r,
        outfitId: r.isPlayer ? controller.outfitId : 'classic',
        atlasImage: _atlases[r.charId],
        isDemo: controller.demo,
        isOnline: controller.isOnline,
      );
      _runnerComponents.add(comp);
      world.add(comp);
    }

    world.add(_EffectsWorldComponent(controller: controller));
    camera.viewport.add(_ViewportFxComponent(controller: controller));

    _engineReady = true;
    controller.pauseNotifier.addListener(_syncEnginePause);
    _syncEnginePause();
  }

  @override
  void onRemove() {
    controller.pauseNotifier.removeListener(_syncEnginePause);
    _pictureCache.dispose();
    super.onRemove();
  }

  @override
  void onTapDown(TapDownEvent event) {
    controller.switchGravity();
  }

  @override
  void update(double dt) {
    final epoch = controller.level.originEpoch;
    if (epoch != _originEpochSeen) {
      _originEpochSeen = epoch;
      _pictureCache.clear();
    }

    // Flame's GameWidget calls `update(0)` synchronously inside LayoutBuilder's
    // persistentCallbacks phase during initial layout/resize. Deferring or
    // skipping controller tick notifications prevents `setState/markNeedsBuild
    // called during build` on ValueListenableBuilder / RaceProgressBar overlays.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      super.update(dt);
      return;
    }

    controller.update(dt);

    for (final comp in _runnerComponents) {
      final em = controller.emotes[comp.racer.id];
      final emoting = em != null && controller.wall - em.at < 1.8 ? em : null;
      comp.wallTime = controller.wall;
      comp.raceTime = controller.race.time;
      comp.started = controller.started;
      comp.quality = controller.quality;
      comp.emoteIndex = emoting?.i;
      comp.emoteAge = emoting != null ? (controller.wall - emoting.at) : null;
      comp.afterimages =
          controller.afterimages[comp.racer.id] ??
          const <({double x, double y, int g})>[];
    }

    final sx = controller.shake > 0 && !controller.reducedMotion
        ? (_shakeRng.nextDouble() - 0.5) * 6.0 * controller.shake
        : 0.0;
    _camPos.setValues(controller.camX + sx, 0);
    camera.viewfinder.position = _camPos;

    super.update(dt);
  }
}

class _TrackBackdropComponent extends PositionComponent {
  _TrackBackdropComponent({required this.controller, required this.bgImage})
    : super(size: Vector2(GameConstants.viewW, GameConstants.viewH));

  final RaceController controller;
  final ui.Image? bgImage;

  @override
  void render(Canvas canvas) {
    drawBackground(
      canvas,
      controller.camX,
      controller.level.map.theme,
      controller.quality,
      bgImage: bgImage,
      viewW: controller.viewWidth,
    );
  }
}

class _TrackWorldComponent extends Component {
  _TrackWorldComponent({
    required this.controller,
    required this.pictureCache,
  }) : super(priority: 0);

  final RaceController controller;
  final TrackPictureCache pictureCache;

  @override
  void render(Canvas canvas) {
    final race = controller.race;
    final showLights =
        !controller.demo && (!controller.started || race.time < 1.1);
    drawLevel(
      canvas,
      controller.level,
      controller.camX,
      LevelDrawOptions(
        t: race.time,
        lights: showLights ? controller.lights : null,
        showCheckpoints: controller.config.checkpoints && !controller.demo,
        quality: controller.quality,
        pads: race.arcade,
        colourAssist: controller.colourAssist,
      ),
      includeBackground: false,
      worldSpace: true,
      pictureCache: pictureCache,
      viewW: controller.viewWidth,
    );

    if (race.skillsOn && !controller.demo) {
      final i0 = math.max(
        0,
        (controller.camX / GameConstants.chunkW).floor() - 1,
      );
      for (var i = i0; i <= i0 + 2; i++) {
        final c = controller.level.chunkAt(i);
        if (c == null) continue;
        for (final o in c.orbs) {
          if (o.x == race.player.orbX ||
              o.x < controller.camX - 10 ||
              o.x > controller.camX + controller.viewWidth + 10) {
            continue;
          }
          drawOrb(canvas, o.x, o.y, controller.wall);
        }
      }
    }
  }
}

class _GhostWorldComponent extends Component {
  _GhostWorldComponent({required this.controller, required this.atlases})
    : super(priority: 5);

  final RaceController controller;
  final Map<String, ui.Image> atlases;

  @override
  void render(Canvas canvas) {
    if (!controller.started) return;
    final gh = controller.ghostAt(controller.race.time);
    if (gh == null) return;
    drawRunnerOnCanvas(
      canvas,
      charId: controller.race.player.charId,
      x: gh.x,
      y: gh.y,
      animTime: controller.race.time,
      pose: gh.done ? RunnerPose.victory : RunnerPose.run,
      flipped: gh.g == -1,
      alpha: 0.32,
      flipAge: 99,
      atlasOverride: atlases[controller.race.player.charId],
    );
  }
}

class _EffectsWorldComponent extends Component {
  _EffectsWorldComponent({required this.controller}) : super(priority: 30);

  final RaceController controller;

  @override
  void render(Canvas canvas) {
    final fx = controller.skillFx;
    for (var i = fx.length - 1; i >= 0; i--) {
      final f = fx[i];
      final age = controller.wall - f.at;
      if (age > 0.3) {
        fx.removeAt(i);
        continue;
      }
      if (f.skill == SkillKind.quake) {
        drawQuake(canvas, f.x, f.y, quakeRange, age, f.color);
      } else {
        drawUppercut(canvas, f.x, f.y, f.tx, f.ty, f.g, age, f.color);
      }
    }
    controller.particles.draw(canvas, 0.0);
  }
}

class _ViewportFxComponent extends PositionComponent {
  _ViewportFxComponent({required this.controller})
    : super(
        size: Vector2(GameConstants.viewW, GameConstants.viewH),
        priority: 50,
      );

  final RaceController controller;
  final Paint _borderPaint = Paint();
  final Paint _tintPaint = Paint();
  final Paint _barPaint = Paint()..color = LutangaiColors.ink;
  final Paint _flashPaint = Paint();

  @override
  void render(Canvas canvas) {
    final race = controller.race;
    if (controller.config.rules == RuleSet.chase && controller.started) {
      drawChaseWall(canvas, race.chaseX - controller.camX, controller.wall);
    }

    if (controller.quality != Quality.low && controller.started) {
      final sp = speedAt(controller.level, race.player.body.x);
      final boosted = race.player.sprint > 0
          ? 1.0
          : race.player.boost > 0
          ? 0.9
          : race.player.slip
          ? 0.4
          : 0.0;
      drawSpeedLines(
        canvas,
        controller.wall,
        math.max(boosted, ((sp - 140) / 120).clamp(0.0, 1.0)),
      );
    }

    if (!controller.demo && race.player.overdrive && race.player.sprint > 0) {
      final c = CharacterCatalog.byId(race.player.charId).color;
      final borderAlpha = (0.22 + 0.06 * math.sin(controller.wall * 18)).clamp(
        0.0,
        1.0,
      );
      _borderPaint.color = c.withValues(alpha: borderAlpha);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, GameConstants.viewW, 6),
        _borderPaint,
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, GameConstants.viewH - 6, GameConstants.viewW, 6),
        _borderPaint,
      );
      _tintPaint.color = c.withValues(alpha: 0.07);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
        _tintPaint,
      );
    }

    if (controller.photoActive) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, GameConstants.viewW, 22),
        _barPaint,
      );
      canvas.drawRect(
        const Rect.fromLTWH(
          0,
          GameConstants.viewH - 22,
          GameConstants.viewW,
          22,
        ),
        _barPaint,
      );
    }

    if (controller.flashWhite > 0) {
      _flashPaint.color = const Color(
        0xFFFFFFFF,
      ).withValues(alpha: (controller.flashWhite * 0.7).clamp(0.0, 1.0));
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
        _flashPaint,
      );
    }
  }
}
