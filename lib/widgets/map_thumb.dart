import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/game_constants.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../services/sprite_cache.dart';
import '../utilities/rng.dart';

/// Authentic 16:9 thumbnail of an official LUTANGAI map, combining its painted
/// JPG backdrop with deterministic floor/ceiling geometry and hazard striping.
class MapThumb extends StatelessWidget {
  const MapThumb({super.key, required this.mapId});

  final String mapId;

  @override
  Widget build(BuildContext context) {
    final map = MapCatalog.byId(mapId);
    SpriteAssetCache.instance.ensureLoaded(map.theme.bgAsset);
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRect(
        child: CustomPaint(
          painter: _MapThumbPainter(
            mapId: mapId,
            repaint: SpriteAssetCache.instance,
          ),
        ),
      ),
    );
  }
}

class _MapThumbPainter extends CustomPainter {
  _MapThumbPainter({required this.mapId, required Listenable repaint})
    : super(repaint: repaint);

  final String mapId;

  @override
  void paint(Canvas canvas, Size size) {
    final map = MapCatalog.byId(mapId);
    final t = map.theme;
    final sx = size.width / GameConstants.viewW;
    final sy = size.height / GameConstants.viewH;

    canvas.save();
    canvas.scale(sx, sy);

    // Sky fill
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
      Paint()..color = t.sky,
    );

    final rng = DeterministicRng(hashSeed(<Object>['thumb', mapId]));
    final camX = rng.nextInt(0, 4000).toDouble();

    final ui.Image? bg = SpriteAssetCache.instance.ensureLoaded(t.bgAsset);
    if (bg != null) {
      final h = GameConstants.viewH;
      final w = (bg.width / bg.height) * h;
      final p = camX * 0.14;
      final first = (p / w).floor();
      for (var i = first; i * w - p < GameConstants.viewW; i++) {
        final x = (i * w - p).roundToDouble();
        final src = Rect.fromLTWH(
          0,
          0,
          bg.width.toDouble(),
          bg.height.toDouble(),
        );
        final dst = Rect.fromLTWH(0, 0, w + 1, h);
        canvas.save();
        if (i.isEven) {
          canvas.translate(x, 0);
        } else {
          canvas.translate(x + w, 0);
          canvas.scale(-1, 1);
        }
        canvas.drawImageRect(
          bg,
          src,
          dst,
          Paint()..filterQuality = FilterQuality.medium,
        );
        canvas.restore();
      }
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
        Paint()..color = t.haze,
      );
    }

    void drawBlock(double x, double y, double w, double h) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = t.platDark);
      canvas.drawRect(
        Rect.fromLTWH(x + 1, y + 1, w - 2, h - 2),
        Paint()..color = t.plat,
      );
      final hi = Paint()..color = t.platHi;
      canvas.drawRect(Rect.fromLTWH(x, y, w, 2), hi);
      canvas.drawRect(Rect.fromLTWH(x, y + h - 2, w, 2), hi);
      final seam = Paint()..color = t.seam;
      for (var k = 32.0; k < w; k += 32.0) {
        canvas.drawRect(Rect.fromLTWH(x + k, y + 2, 1, h - 4), seam);
      }
    }

    final gapChance = 0.15 + map.gen.density * 0.35;
    for (final side in const <String>['f', 'c']) {
      var x = 0.0;
      while (x < GameConstants.viewW) {
        final run = rng.nextInt(3, 7) * 32.0;
        if (side == 'f') {
          drawBlock(
            x,
            GameConstants.floorY,
            run,
            GameConstants.viewH - GameConstants.floorY,
          );
        } else {
          drawBlock(x, 0, run, GameConstants.ceilY);
        }
        x += run;
        if (rng.chance(gapChance)) {
          x += rng.nextInt(2, 3) * 32.0;
        }
      }
    }

    if ((map.gen.weights[FeatureKind.island] ?? 0) > 0 ||
        (map.gen.weights[FeatureKind.mover] ?? 0) > 0) {
      drawBlock(rng.nextInt(6, 12) * 32.0, 168, 128, 24);
    }

    for (var k = 0.0; k < GameConstants.viewW; k += 16.0) {
      final isYellow = ((k / 16.0).floor()).isEven;
      canvas.drawRect(
        Rect.fromLTWH(k, GameConstants.floorY + 8, 16, 4),
        Paint()..color = isYellow ? LutangaiColors.accent : LutangaiColors.ink,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MapThumbPainter oldDelegate) =>
      oldDelegate.mapId != mapId;
}
