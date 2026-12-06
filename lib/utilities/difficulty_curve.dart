import 'dart:math' as math;

import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/map_model.dart';

class DifficultyPoint {
  const DifficultyPoint({required this.d, required this.peak});
  final double d;
  final bool peak;
}

/// Ported 1:1 from `difficultyCurve()` in `src/shared/game/level.ts`.
List<DifficultyPoint> buildDifficultyCurve(MapDef map, TrackLevel track) {
  const peakBonus = 0.25;
  final n = map.endless ? 60 : math.max(1, map.chunks - 1);
  final offset = MapCatalog.tracks[track]?.difficultyOffset ?? 0.0;
  final out = <DifficultyPoint>[];
  for (var i = 1; i <= n; i++) {
    final peak = i >= 3 && i % (map.endless ? 4 : 5) == 0;
    final t = map.endless
        ? math.min(1.0, i / 60.0)
        : math.min(1.0, i / math.max(1, map.chunks - 1));
    final (from, to) = map.ramp;
    final tierD = from + (to - from) * (t * (0.6 + 0.4 * t));
    final d = (tierD + offset + (peak ? peakBonus : 0.0)).clamp(0.0, 1.5);
    out.add(DifficultyPoint(d: d, peak: peak));
  }
  return out;
}
