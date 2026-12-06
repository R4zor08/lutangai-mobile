import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../characters/character_atlas.dart';
import '../characters/character_catalog.dart';
import '../characters/emotes.dart';
import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../models/enums.dart';
import '../services/sprite_cache.dart';
import '../utilities/color_filters.dart';
import '../widgets/runner_sprite.dart';
import 'race_engine.dart';
import 'track_renderer.dart';

const double runnerSpriteSize = 34.0;

final Paint _shadowPaint = Paint();
// Nearest-neighbor keeps chibi atlases sharp on mobile after world→screen scale.
final Paint _spritePaint = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false;
final Paint _fallbackPaint = Paint();
final Paint _playerMarkerPaint = Paint()..color = const Color(0xFFFFC928);
final Paint _tagBgPaint = Paint()..color = const Color(0xCC11151B);
final Path _playerMarkerPath = Path();
final Map<String, TextPainter> _nametagCache = <String, TextPainter>{};

TextPainter _cachedNametag(String name, Color color) {
  final key = '$name|${color.toARGB32()}';
  final existing = _nametagCache[key];
  if (existing != null) return existing;
  if (_nametagCache.length >= 64) _nametagCache.clear();
  final tp = TextPainter(
    text: TextSpan(
      text: name,
      style: TextStyle(
        fontSize: 6.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  _nametagCache[key] = tp;
  return tp;
}

RunnerPose runnerPoseFor(
  Racer r,
  double raceTime,
  bool started, {
  int? emoteIndex,
}) {
  if (r.body.dead) return RunnerPose.dead;
  if (!started) {
    return emoteIndex != null
        ? EmoteCatalog.all[emoteIndex].pose
        : RunnerPose.ready;
  }
  if (r.finished && raceTime - (r.finishTime ?? 0) > 0.9) {
    return emoteIndex != null
        ? EmoteCatalog.all[emoteIndex].pose
        : RunnerPose.victory;
  }
  if (r.knock > 0 || r.stumble > 0) return RunnerPose.hit;
  if (!r.body.grounded) {
    return r.flipAge < 10 ? RunnerPose.flip : RunnerPose.fall;
  }
  if (r.flipAge < 16) return RunnerPose.land;
  if (r.protect > 0.95) return RunnerPose.respawn;
  return RunnerPose.run;
}

void drawRunnerOnCanvas(
  Canvas canvas, {
  required String charId,
  required double x,
  required double y,
  required double animTime,
  required RunnerPose pose,
  required bool flipped,
  double alpha = 1.0,
  double flipAge = 99.0,
  Color fallbackColor = const Color(0xFFFFFFFF),
  String outfitId = 'classic',
  ui.Image? atlasOverride,
}) {
  final footX = x + GameConstants.runnerW / 2;
  final footY = flipped ? y : y + GameConstants.runnerH;

  if (pose == RunnerPose.run ||
      pose == RunnerPose.idle ||
      pose == RunnerPose.ready ||
      pose == RunnerPose.land) {
    _shadowPaint.color = const Color(0xFF11151B).withValues(alpha: 0.28 * alpha);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(footX, footY), width: 16, height: 3.2),
      _shadowPaint,
    );
  }

  final spec = runnerFrameFor(pose, animTime, flipAge: flipAge);
  final atlas =
      atlasOverride ??
      SpriteAssetCache.instance.ensureLoaded(
        LutangaiAssets.characterAtlas(charId),
      );
  final framePx = CharacterAtlasMeta.frameSize.toDouble();
  final s = runnerSpriteSize / framePx;

  canvas.save();
  canvas.translate(footX, footY);
  final upsideDown = flipped != spec.invert;
  if (upsideDown) canvas.scale(1, -1);
  canvas.translate(0, -spec.lift * s * 4);
  if (spec.rot != 0) {
    canvas.translate(0, -runnerSpriteSize * 0.38);
    canvas.rotate(spec.rot);
    canvas.translate(0, runnerSpriteSize * 0.38);
  }
  canvas.scale(spec.squashX, spec.squashY);

  if (atlas != null) {
    final src = CharacterAtlasMeta.frameSrcRect(spec.frame);
    final dst = Rect.fromLTWH(
      -CharacterAtlasMeta.pivot.dx * s,
      -CharacterAtlasMeta.pivot.dy * s,
      framePx * s,
      framePx * s,
    );
    _spritePaint
      ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0))
      ..colorFilter = LutangaiColorFilters.forOutfitId(outfitId);
    canvas.drawImageRect(atlas, src, dst, _spritePaint);
  } else {
    _fallbackPaint.color = fallbackColor.withValues(alpha: 0.5 * alpha);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, -runnerSpriteSize * 0.52),
        width: runnerSpriteSize * 0.4,
        height: runnerSpriteSize * 0.4,
      ),
      _fallbackPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        -runnerSpriteSize * 0.12,
        -runnerSpriteSize * 0.36,
        runnerSpriteSize * 0.24,
        runnerSpriteSize * 0.34,
      ),
      _fallbackPaint,
    );
  }

  canvas.restore();
}

/// Flame world component for an individual racer, synchronizing its visual
/// transform strictly from the simulation `Racer.body` (`12x18` hitbox) without
/// mutating collision boundaries.
class RunnerWorldComponent extends PositionComponent {
  RunnerWorldComponent({
    required this.racer,
    this.outfitId = 'classic',
    this.atlasImage,
    this.isDemo = false,
    this.isOnline = false,
  }) : super(
         size: Vector2(GameConstants.runnerW, GameConstants.runnerH),
         priority: racer.isPlayer ? 20 : 10,
       );

  final Racer racer;
  final String outfitId;
  ui.Image? atlasImage;
  final bool isDemo;
  final bool isOnline;

  double wallTime = 0.0;
  double raceTime = 0.0;
  bool started = false;
  int? emoteIndex;
  double? emoteAge;
  Quality quality = Quality.high;
  List<({double x, double y, int g})> afterimages =
      const <({double x, double y, int g})>[];

  RunnerPose get currentPose =>
      runnerPoseFor(racer, raceTime, started, emoteIndex: emoteIndex);

  @override
  void update(double dt) {
    super.update(dt);
    position.setValues(racer.body.x, racer.body.y);
  }

  @override
  void render(Canvas canvas) {
    if (racer.eliminated || racer.body.dead) return;
    final ch = CharacterCatalog.byId(racer.charId);
    final wornOutfit = racer.isPlayer ? outfitId : 'classic';

    // Sprint afterimages rendered relative to component local origin (racer.body.x, racer.body.y)
    if (quality != Quality.low &&
        started &&
        racer.sprint > 0 &&
        afterimages.isNotEmpty) {
      final n = racer.overdrive ? 4 : 2;
      for (var k = n; k >= 1; k--) {
        final idx = (k * 2).clamp(0, afterimages.length - 1);
        final h = afterimages[idx];
        drawRunnerOnCanvas(
          canvas,
          charId: racer.charId,
          x: h.x - racer.body.x,
          y: h.y - racer.body.y,
          animTime: racer.anim,
          pose: RunnerPose.run,
          flipped: h.g == -1,
          alpha: (racer.overdrive ? 0.34 : 0.24) * (1 - k / (n + 1)),
          flipAge: 99,
          fallbackColor: ch.color,
          outfitId: wornOutfit,
          atlasOverride: atlasImage,
        );
      }
    }

    final pose = currentPose;
    final blink = racer.protect > 0 && (wallTime * 12).floor().isEven;
    final alpha = blink ? 0.35 : (racer.isPlayer || isDemo ? 1.0 : 0.92);

    drawRunnerOnCanvas(
      canvas,
      charId: racer.charId,
      x: 0,
      y: 0,
      animTime: racer.anim,
      pose: pose,
      flipped: racer.body.g == -1,
      alpha: alpha,
      flipAge: racer.flipAge,
      fallbackColor: ch.color,
      outfitId: wornOutfit,
      atlasOverride: atlasImage,
    );

    if (racer.knock > 0) {
      drawDizzy(
        canvas,
        GameConstants.runnerW / 2,
        racer.body.g == -1 ? GameConstants.runnerH + 14 : -14,
        wallTime,
      );
    }

    if (emoteIndex != null &&
        emoteAge != null &&
        (!started || racer.finished || racer.isPlayer)) {
      drawEmoteBubble(
        canvas,
        EmoteCatalog.textFor(racer.charId, emoteIndex!),
        GameConstants.runnerW / 2,
        0,
        racer.body.g == -1,
        ch.color,
        emoteAge!,
      );
    }

    if (racer.isPlayer && !isDemo) {
      final mx = (GameConstants.runnerW / 2).roundToDouble();
      final flipped = racer.body.g == -1;
      final my = flipped ? (GameConstants.runnerH + 15).roundToDouble() : -15.0;
      _playerMarkerPath.reset();
      if (flipped) {
        _playerMarkerPath
          ..moveTo(mx - 4, my + 4)
          ..lineTo(mx + 4, my + 4)
          ..lineTo(mx, my - 1);
      } else {
        _playerMarkerPath
          ..moveTo(mx - 4, my - 4)
          ..lineTo(mx + 4, my - 4)
          ..lineTo(mx, my + 1);
      }
      _playerMarkerPath.close();
      canvas.drawPath(_playerMarkerPath, _playerMarkerPaint);
    } else if (isOnline && !racer.ai && !isDemo) {
      final tp = _cachedNametag(
        racer.name,
        racer.left ? const Color(0xFF9EA7B3) : ch.color,
      );
      final cx = GameConstants.runnerW / 2;
      final tagY = racer.body.g == -1 ? GameConstants.runnerH + 10.0 : -16.0;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(cx, tagY + tp.height / 2),
          width: tp.width + 6,
          height: tp.height + 2,
        ),
        _tagBgPaint,
      );
      tp.paint(canvas, Offset(cx - tp.width / 2, tagY));
    }
  }
}
