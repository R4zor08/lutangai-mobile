import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../characters/character_atlas.dart';
import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../models/enums.dart';
import '../services/sprite_cache.dart';
import '../utilities/color_filters.dart';

class RunnerFrameSpec {
  const RunnerFrameSpec({
    this.frame = 0,
    this.invert = false,
    this.squashX = 1.0,
    this.squashY = 1.0,
    this.lift = 0.0,
    this.rot = 0.0,
  });

  final int frame;
  final bool invert;
  final double squashX;
  final double squashY;
  final double lift;
  final double rot;

  bool sameVisualAs(RunnerFrameSpec other) =>
      frame == other.frame &&
      invert == other.invert &&
      (squashX - other.squashX).abs() < 1e-4 &&
      (squashY - other.squashY).abs() < 1e-4 &&
      (lift - other.lift).abs() < 1e-4 &&
      (rot - other.rot).abs() < 1e-4;
}

/// Ported 1:1 from `frameFor()` in `src/shared/game/sprites.ts`.
RunnerFrameSpec runnerFrameFor(
  RunnerPose pose,
  double t, {
  double flipAge = 99,
  double rate = 1.0,
}) {
  switch (pose) {
    case RunnerPose.run:
      final i = (t * 14 * rate).floor() % 6;
      return RunnerFrameSpec(
        frame: 1 + i,
        lift: (i == 2 || i == 5) ? 0.6 : 0.0,
      );
    case RunnerPose.idle:
      final b = math.sin(t * 4.2);
      return RunnerFrameSpec(
        frame: 0,
        squashY: 1 + b * 0.015,
        squashX: 1 - b * 0.01,
      );
    case RunnerPose.ready:
      final k = (t * 4).floor() % 2;
      final sway = math.sin(t * 8) * 0.012;
      return RunnerFrameSpec(
        frame: k == 1 ? 4 : 0,
        squashY: (k == 1 ? 0.95 : 0.985) + sway,
        squashX: (k == 1 ? 1.04 : 1.01) - sway,
      );
    case RunnerPose.flip:
      if (flipAge < 6) {
        return RunnerFrameSpec(
          frame: 8,
          invert: true,
          rot: (1 - flipAge / 6) * 0.35,
        );
      }
      return RunnerFrameSpec(
        frame: 7,
        squashY: flipAge < 9 ? 1.06 : 1.0,
        squashX: flipAge < 9 ? 0.95 : 1.0,
      );
    case RunnerPose.fall:
      return RunnerFrameSpec(
        frame: flipAge < 22 ? 7 : 3,
        squashY: flipAge < 22 ? 1.0 : 1.03,
        squashX: flipAge < 22 ? 1.0 : 0.98,
      );
    case RunnerPose.land:
      final k = ((flipAge - 10) / 6).clamp(0.0, 1.0);
      return RunnerFrameSpec(
        frame: k < 0.5 ? 4 : 1,
        squashY: 0.88 + 0.12 * k,
        squashX: 1.1 - 0.1 * k,
      );
    case RunnerPose.hit:
      return RunnerFrameSpec(
        frame: 7,
        rot: -0.18 + math.sin(t * 40) * 0.12,
        squashX: 0.96,
      );
    case RunnerPose.dead:
      return RunnerFrameSpec(frame: 8, rot: t * 9);
    case RunnerPose.respawn:
      final s = math.sin(t * 22) * 0.05;
      return RunnerFrameSpec(frame: 0, squashY: 1.04 + s, squashX: 0.97 - s);
    case RunnerPose.victory:
      final hop = math.sin(t * 5.5).abs();
      return RunnerFrameSpec(
        frame: hop > 0.55 ? 7 : 0,
        lift: hop * 6,
        rot: hop > 0.55 ? math.sin(t * 11) * 0.08 : 0.0,
        squashY: hop < 0.15 ? 0.94 : 1.0,
        squashX: hop < 0.15 ? 1.05 : 1.0,
      );
  }
}

/// Official LUTANGAI chibi runner widget rendered directly from the 1152x128 sprite atlas.
///
/// Drives frame animation directly through a `ValueNotifier<double>` repaint
/// listenable on `CustomPainter` so zero `Widget.build()` rebuilds occur while
/// animating, and skips redundant repaints when the frame spec has not changed.
class RunnerSprite extends StatefulWidget {
  const RunnerSprite({
    super.key,
    required this.charId,
    this.pose = RunnerPose.idle,
    this.scale = 3.0,
    this.animate = true,
    this.flipped = false,
    this.alpha = 1.0,
    this.outfitId = 'classic',
    this.rate = 1.0,
  });

  final String charId;
  final RunnerPose pose;
  final double scale;
  final bool animate;
  final bool flipped;
  final double alpha;
  final String outfitId;
  final double rate;

  @override
  State<RunnerSprite> createState() => _RunnerSpriteState();
}

class _RunnerSpriteState extends State<RunnerSprite>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _animTime = ValueNotifier<double>(0.0);
  RunnerFrameSpec _lastSpec = const RunnerFrameSpec();
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    SpriteAssetCache.instance.ensureLoaded(
      LutangaiAssets.characterAtlas(widget.charId),
    );
    _lastSpec = runnerFrameFor(widget.pose, 0.0, rate: widget.rate);
    _ticker = createTicker((d) {
      if (!mounted || !widget.animate || _reduceMotion) return;
      final t = d.inMicroseconds / 1000000.0;
      final nextSpec = runnerFrameFor(widget.pose, t, rate: widget.rate);
      if (!nextSpec.sameVisualAs(_lastSpec)) {
        _lastSpec = nextSpec;
        _animTime.value = t;
      }
    });
    if (widget.animate) _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (nextReduce != _reduceMotion) {
      _reduceMotion = nextReduce;
      if (_reduceMotion) {
        if (_ticker.isActive) _ticker.stop();
        _animTime.value = 0.0;
      } else if (widget.animate && !_ticker.isActive) {
        _ticker.start();
      }
    }
  }

  @override
  void didUpdateWidget(covariant RunnerSprite oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.charId != widget.charId) {
      SpriteAssetCache.instance.ensureLoaded(
        LutangaiAssets.characterAtlas(widget.charId),
      );
    }
    if (oldWidget.pose != widget.pose || oldWidget.rate != widget.rate) {
      _lastSpec = runnerFrameFor(
        widget.pose,
        _animTime.value,
        rate: widget.rate,
      );
    }
    final shouldRun = widget.animate && !_reduceMotion;
    if (shouldRun && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
      if (!widget.animate) _animTime.value = 0.0;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _animTime.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = 20 * widget.scale;
    final h = 24 * widget.scale;
    final ch = CharacterCatalog.byId(widget.charId);

    return Semantics(
      image: true,
      label: ch.name,
      child: RepaintBoundary(
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: _RunnerSpritePainter(
              charId: widget.charId,
              pose: widget.pose,
              rate: widget.rate,
              animate: widget.animate && !_reduceMotion,
              animTime: _animTime,
              flipped: widget.flipped,
              alpha: widget.alpha,
              outfitId: widget.outfitId,
              fallbackColor: ch.color,
              repaint: Listenable.merge(<Listenable>[
                SpriteAssetCache.instance,
                _animTime,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RunnerSpritePainter extends CustomPainter {
  _RunnerSpritePainter({
    required this.charId,
    required this.pose,
    required this.rate,
    required this.animate,
    required this.animTime,
    required this.flipped,
    required this.alpha,
    required this.outfitId,
    required this.fallbackColor,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final String charId;
  final RunnerPose pose;
  final double rate;
  final bool animate;
  final ValueNotifier<double> animTime;
  final bool flipped;
  final double alpha;
  final String outfitId;
  final Color fallbackColor;

  static final Paint _spritePaint = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;
  static final Paint _fallbackPaint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final atlasPath = LutangaiAssets.characterAtlas(charId);
    final ui.Image? img = SpriteAssetCache.instance.ensureLoaded(atlasPath);
    final spec = runnerFrameFor(
      pose,
      animate ? animTime.value : 0.0,
      rate: rate,
    );

    final logicalW = size.width;
    final footX =
        logicalW * (CharacterAtlasMeta.pivot.dx / CharacterAtlasMeta.frameSize);
    final footY = size.height - 3 * (size.height / 120);
    final s = logicalW / CharacterAtlasMeta.frameSize;

    canvas.save();
    canvas.translate(footX, flipped ? size.height - footY : footY);
    final upsideDown = flipped != spec.invert;
    if (upsideDown) canvas.scale(1, -1);
    canvas.translate(0, -spec.lift * s * 4);
    if (spec.rot != 0) {
      canvas.translate(0, -logicalW * 0.38);
      canvas.rotate(spec.rot);
      canvas.translate(0, logicalW * 0.38);
    }
    canvas.scale(spec.squashX, spec.squashY);

    if (img != null) {
      final src = CharacterAtlasMeta.frameSrcRect(spec.frame);
      final dst = Rect.fromLTWH(
        -CharacterAtlasMeta.pivot.dx * s,
        -CharacterAtlasMeta.pivot.dy * s,
        CharacterAtlasMeta.frameSize * s,
        CharacterAtlasMeta.frameSize * s,
      );
      _spritePaint
        ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0))
        ..colorFilter = LutangaiColorFilters.forOutfitId(outfitId);
      canvas.drawImageRect(img, src, dst, _spritePaint);
    } else {
      // Soft silhouette strictly while async atlas decoding completes
      _fallbackPaint.color = fallbackColor.withValues(alpha: 0.5 * alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, -logicalW * 0.52),
          width: logicalW * 0.4,
          height: logicalW * 0.4,
        ),
        _fallbackPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          -logicalW * 0.12,
          -logicalW * 0.36,
          logicalW * 0.24,
          logicalW * 0.34,
        ),
        _fallbackPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RunnerSpritePainter oldDelegate) =>
      oldDelegate.charId != charId ||
      oldDelegate.pose != pose ||
      oldDelegate.rate != rate ||
      oldDelegate.animate != animate ||
      oldDelegate.flipped != flipped ||
      oldDelegate.alpha != alpha ||
      oldDelegate.outfitId != outfitId;
}
