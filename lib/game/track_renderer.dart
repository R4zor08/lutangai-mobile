import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../core/theme.dart';
import '../maps/level.dart';
import '../models/enums.dart';
import '../models/map_model.dart';
import '../physics/physics.dart';
import '../services/sprite_cache.dart';

const Color _ink = Color(0xFF11151B);
const Color _yellow = Color(0xFFFFC928);

// Pre-allocated reusable Paint / Path / TextPainter objects to eliminate
// per-frame GC allocations during 60 Hz rendering.
final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
final Paint _fillPaint2 = Paint()..style = PaintingStyle.fill;
final Paint _hiPaint = Paint()..style = PaintingStyle.fill;
final Paint _inkPaint = Paint()..color = _ink;
final Paint _yellowPaint = Paint()..color = _yellow;
final Paint _whitePaint = Paint()..color = const Color(0xFFFFFFFF);
final Paint _imgPaint = Paint()..filterQuality = FilterQuality.low;
final Paint _spikeFillPaint = Paint()..color = const Color(0xFFDDE3EA);
final Paint _spikeStrokePaint = Paint()
  ..color = _ink
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1;
final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;
final Paint _scafPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2;

final Path _scratchPath = Path();
final Path _farPath = Path();
final Path _scafPath = Path();

TextPainter? _startTextPainter;
TextPainter? _finishTextPainter;
final Map<String, TextPainter> _emoteTextCache = <String, TextPainter>{};

TextPainter _cachedLabelPainter(String text, TextStyle style) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
  )..layout();
  return tp;
}

TextPainter _getStartTextPainter() => _startTextPainter ??= _cachedLabelPainter(
  'START',
  const TextStyle(
    fontFamily: LutangaiFonts.display,
    fontSize: 11,
    fontWeight: FontWeight.w800,
    fontStyle: FontStyle.italic,
    color: _ink,
  ),
);

TextPainter _getFinishTextPainter() =>
    _finishTextPainter ??= _cachedLabelPainter(
      'FINISH',
      const TextStyle(
        fontFamily: LutangaiFonts.display,
        fontSize: 18,
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
        color: _ink,
      ),
    );

TextPainter _getEmoteTextPainter(String label, double alpha) {
  final step = (alpha * 16).round().clamp(0, 16);
  final key = '$label|$step';
  final existing = _emoteTextCache[key];
  if (existing != null) return existing;
  if (_emoteTextCache.length >= 96) _emoteTextCache.clear();
  final tp = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: LutangaiFonts.mono,
        fontSize: 9,
        fontWeight: FontWeight.w700,
        color: const Color(0xFFFFFFFF).withValues(alpha: step / 16.0),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  _emoteTextCache[key] = tp;
  return tp;
}

double _noise(num i, num salt) {
  final s = math.sin(i * 127.1 + salt * 311.7) * 43758.5453;
  return s - s.floorToDouble();
}

class LevelDrawOptions {
  const LevelDrawOptions({
    required this.t,
    this.lights,
    this.showCheckpoints = true,
    this.quality = Quality.high,
    this.pads = true,
    this.colourAssist = false,
  });

  final double t;
  final int? lights;
  final bool showCheckpoints;
  final Quality quality;
  final bool pads;
  final bool colourAssist;
}

class _CachedChunkPic {
  _CachedChunkPic({
    required this.picture,
    required this.chunk,
    required this.joinSig,
    required this.showCheckpoints,
    required this.quality,
  });

  final ui.Picture picture;
  final Chunk chunk;
  final int joinSig;
  final bool showCheckpoints;
  final Quality quality;
}

/// Caches static chunk geometry (solids, textures, static spikes, checkpoints)
/// into `ui.Picture` display lists keyed per chunk & quality. Automatically
/// disposes native Skia/Impeller pictures when chunks are recycled in Endless
/// mode or evicted outside the visible window.
class TrackPictureCache {
  static const int maxCachedChunks = 24;

  final Map<int, _CachedChunkPic> _entries = <int, _CachedChunkPic>{};
  int _lastRecycledTo = 0;
  int recordings = 0;
  int hits = 0;

  int get length => _entries.length;

  void pruneBefore(int recycledTo) {
    if (recycledTo <= _lastRecycledTo && _entries.isEmpty) return;
    _lastRecycledTo = recycledTo;
    if (_entries.isEmpty) return;
    final toRemove = <int>[];
    for (final entry in _entries.entries) {
      if (entry.key < recycledTo) {
        entry.value.picture.dispose();
        toRemove.add(entry.key);
      }
    }
    for (final k in toRemove) {
      _entries.remove(k);
    }
  }

  void _evictOutside(int i0, int i1) {
    if (_entries.length <= maxCachedChunks) return;
    final keys = _entries.keys.toList()..sort();
    for (final k in keys) {
      if (_entries.length <= maxCachedChunks) break;
      if (k < i0 - 2 || k > i1 + 2) {
        _entries.remove(k)?.picture.dispose();
      }
    }
  }

  ui.Picture getOrRecord(
    Level level,
    Chunk c,
    Chunk? prev,
    Chunk? next,
    LevelDrawOptions o,
    int i0,
    int i1,
  ) {
    if (level.recycledTo > _lastRecycledTo) {
      pruneBefore(level.recycledTo);
    }

    var joinSig = 0;
    for (var sIdx = 0; sIdx < c.solids.length; sIdx++) {
      final s = c.solids[sIdx];
      final floater = _isFloater(c, s);
      final joinL =
          !floater &&
          s.x == c.x &&
          prev != null &&
          prev.solids.any((p) => p.x + p.w == s.x && p.y == s.y && p.h == s.h);
      final joinR =
          !floater &&
          s.x + s.w == c.x + GameConstants.chunkW &&
          next != null &&
          next.solids.any((p) => p.x == s.x + s.w && p.y == s.y && p.h == s.h);
      final bits = (floater ? 4 : 0) | (joinL ? 1 : 0) | (joinR ? 2 : 0);
      joinSig = (joinSig * 31) ^ (sIdx * 7 + bits);
    }

    final hasCp =
        o.showCheckpoints &&
        (c.kind == ChunkKind.track || c.kind == ChunkKind.safe) &&
        c.index > 1 &&
        level.checkpoints.contains(c.x + GameConstants.respawnDx);

    final existing = _entries[c.index];
    if (existing != null &&
        identical(existing.chunk, c) &&
        existing.joinSig == joinSig &&
        existing.showCheckpoints == hasCp &&
        existing.quality == o.quality) {
      hits++;
      return existing.picture;
    }

    existing?.picture.dispose();
    final recorder = ui.PictureRecorder();
    final recCanvas = Canvas(
      recorder,
      const Rect.fromLTWH(
        -32,
        -96,
        GameConstants.chunkW + 64,
        GameConstants.viewH + 192,
      ),
    );
    _drawChunkStatic(
      recCanvas,
      c,
      prev,
      next,
      level.map.theme,
      o.quality,
      hasCp: hasCp,
      sx: c.x,
    );
    final pic = recorder.endRecording();
    recordings++;
    _entries[c.index] = _CachedChunkPic(
      picture: pic,
      chunk: c,
      joinSig: joinSig,
      showCheckpoints: hasCp,
      quality: o.quality,
    );
    _evictOutside(i0, i1);
    return pic;
  }

  void clear() {
    for (final entry in _entries.values) {
      entry.picture.dispose();
    }
    _entries.clear();
    _lastRecycledTo = 0;
    recordings = 0;
    hits = 0;
  }

  void dispose() {
    clear();
  }
}

bool _isFloater(Chunk c, Rect2D s) {
  for (var i = 0; i < c.floaters.length; i++) {
    final f = c.floaters[i];
    if (identical(f, s) ||
        (f.x == s.x && f.y == s.y && f.w == s.w && f.h == s.h)) {
      return true;
    }
  }
  return false;
}

void _drawChunkStatic(
  Canvas canvas,
  Chunk c,
  Chunk? prev,
  Chunk? next,
  MapTheme theme,
  Quality quality, {
  required bool hasCp,
  required double sx,
}) {
  for (final s in c.solids) {
    final floater = _isFloater(c, s);
    final joinL =
        !floater &&
        s.x == c.x &&
        prev != null &&
        prev.solids.any((p) => p.x + p.w == s.x && p.y == s.y && p.h == s.h);
    final joinR =
        !floater &&
        s.x + s.w == c.x + GameConstants.chunkW &&
        next != null &&
        next.solids.any((p) => p.x == s.x + s.w && p.y == s.y && p.h == s.h);
    _drawSolid(canvas, s, sx, theme, floater, joinL, joinR, quality);
  }

  for (final s in c.spikes) {
    if (s.period == null || s.period == 0) {
      _drawSpikes(canvas, (s.x - sx).roundToDouble(), s.y, s.w, s.h, s.dir);
    }
  }

  if (hasCp) {
    final fx = (c.x + GameConstants.respawnDx - sx).roundToDouble();
    canvas.drawRect(
      Rect.fromLTWH(fx, GameConstants.floorY - 26, 2, 26),
      _inkPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(fx + 2, GameConstants.floorY - 26, 9, 6),
      _yellowPaint,
    );
  }
}

void drawBackground(
  Canvas canvas,
  double camX,
  MapTheme theme,
  Quality quality, {
  ui.Image? bgImage,
  double viewW = GameConstants.viewW,
}) {
  _fillPaint.color = theme.sky;
  canvas.drawRect(
    Rect.fromLTWH(0, 0, viewW, GameConstants.viewH),
    _fillPaint,
  );
  final img =
      bgImage ??
      SpriteAssetCache.instance.ensureLoaded(
        LutangaiAssets.mapBackground(theme.bgFile),
      );
  if (img != null) {
    _drawPainted(canvas, img, camX, quality, viewW: viewW);
    _fillPaint.color = theme.haze;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, viewW, GameConstants.viewH),
      _fillPaint,
    );
    return;
  }
  if (quality == Quality.low) return;
  _drawProcedural(canvas, camX, theme, quality, viewW: viewW);
}

void _drawPainted(
  Canvas canvas,
  ui.Image img,
  double camX,
  Quality quality, {
  double viewW = GameConstants.viewW,
}) {
  const h = GameConstants.viewH;
  final w = ((img.width / img.height) * h).roundToDouble();
  final p = camX * (quality == Quality.low ? 0.0 : 0.14);
  final first = (p / w).floor();
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());

  for (var i = first; i * w - p < viewW; i++) {
    final x = (i * w - p).roundToDouble();
    if (i.isEven) {
      canvas.drawImageRect(img, src, Rect.fromLTWH(x, 0, w + 1, h), _imgPaint);
    } else {
      canvas.save();
      canvas.translate(x + w, 0);
      canvas.scale(-1, 1);
      canvas.drawImageRect(img, src, Rect.fromLTWH(0, 0, w + 1, h), _imgPaint);
      canvas.restore();
    }
  }
}

void _drawProcedural(
  Canvas canvas,
  double camX,
  MapTheme theme,
  Quality quality, {
  double viewW = GameConstants.viewW,
}) {
  _fillPaint.color = theme.far;
  final p1 = camX * 0.12;
  const step = 24.0;
  final start = (p1 / step).floor() - 1;
  final end = start + (viewW / step).ceil() + 3;
  _farPath
    ..reset()
    ..moveTo(0, GameConstants.viewH);
  for (var i = start; i < end; i++) {
    final h = 120 + _noise(i, 1) * 70 + math.sin(i * 0.35) * 30;
    _farPath.lineTo(i * step - p1, GameConstants.viewH - h);
  }
  _farPath
    ..lineTo(viewW, GameConstants.viewH)
    ..close();
  canvas.drawPath(_farPath, _fillPaint);

  final p2 = camX * 0.3;
  const bw = 40.0;
  final s2 = (p2 / bw).floor() - 1;
  final e2 = s2 + (viewW / bw).ceil() + 3;
  _fillPaint.color = theme.mid;
  _scafPaint.color = theme.mid;
  _fillPaint2.color = theme.sky;

  for (var i = s2; i < e2; i++) {
    final n = _noise(i, 7);
    if (n < 0.25) continue;
    final h = 60 + n * 110;
    final x = i * bw - p2;
    canvas.drawRect(
      Rect.fromLTWH(x, GameConstants.viewH - h - 40, bw - 6, h + 40),
      _fillPaint,
    );
    if (quality == Quality.high && n > 0.7) {
      final tx = x + bw / 2;
      final top = GameConstants.viewH - h - 70;
      final bottom = GameConstants.viewH - h - 40;
      _scafPath
        ..reset()
        ..moveTo(tx - 6, bottom)
        ..lineTo(tx - 6, top)
        ..moveTo(tx + 6, bottom)
        ..lineTo(tx + 6, top);
      for (var k = top; k < bottom; k += 10) {
        _scafPath
          ..moveTo(tx - 6, k)
          ..lineTo(tx + 6, k + 10);
      }
      canvas.drawPath(_scafPath, _scafPaint);
    }
    if (quality == Quality.high && n > 0.5) {
      for (
        var wy = GameConstants.viewH - h - 30;
        wy < GameConstants.viewH - 60;
        wy += 14
      ) {
        canvas.drawRect(Rect.fromLTWH(x + 6, wy, 4, 4), _fillPaint2);
      }
    }
  }
}

void drawLevel(
  Canvas canvas,
  Level level,
  double camX,
  LevelDrawOptions o, {
  ui.Image? bgImage,
  bool includeBackground = true,
  bool worldSpace = false,
  TrackPictureCache? pictureCache,
  double viewW = GameConstants.viewW,
}) {
  final theme = level.map.theme;
  if (includeBackground) {
    drawBackground(
      canvas,
      camX,
      theme,
      o.quality,
      bgImage: bgImage,
      viewW: viewW,
    );
  }
  final sx = worldSpace ? 0.0 : camX;

  final i0 = math.max(0, (camX / GameConstants.chunkW).floor() - 1);
  final i1 = ((camX + viewW) / GameConstants.chunkW).floor() + 1;

  for (var i = i0; i <= i1; i++) {
    final c = level.chunkAt(i);
    if (c == null) continue;
    final prev = level.chunkAt(i - 1);
    final next = level.chunkAt(i + 1);

    if (pictureCache != null) {
      final pic = pictureCache.getOrRecord(level, c, prev, next, o, i0, i1);
      canvas.save();
      canvas.translate((c.x - sx).roundToDouble(), 0);
      canvas.drawPicture(pic);
      canvas.restore();
    } else {
      for (final s in c.solids) {
        if (s.x + s.w < camX || s.x > camX + viewW) continue;
        final floater = _isFloater(c, s);
        final joinL =
            !floater &&
            s.x == c.x &&
            prev != null &&
            prev.solids.any(
              (p) => p.x + p.w == s.x && p.y == s.y && p.h == s.h,
            );
        final joinR =
            !floater &&
            s.x + s.w == c.x + GameConstants.chunkW &&
            next != null &&
            next.solids.any(
              (p) => p.x == s.x + s.w && p.y == s.y && p.h == s.h,
            );
        _drawSolid(
          canvas,
          s,
          sx,
          theme,
          floater,
          joinL,
          joinR,
          o.quality,
        );
      }
    }

    _fillPaint.color = theme.platDark;
    for (final m in c.movers) {
      if (m.x + m.w < camX || m.x > camX + viewW) continue;
      final r = Rect2D(m.x, moverY(m, o.t), m.w, m.h);
      canvas.drawRect(
        Rect.fromLTWH(
          (m.x - sx + m.w / 2).roundToDouble() - 1,
          GameConstants.ceilY,
          2,
          GameConstants.floorY - GameConstants.ceilY,
        ),
        _fillPaint,
      );
      _drawSolid(canvas, r, sx, theme, true, false, false, o.quality);
    }

    for (final s in c.spikes) {
      if (s.x + s.w < camX || s.x > camX + viewW) continue;
      if (s.period != null && s.period != 0) {
        _drawPopSpikes(
          canvas,
          s,
          (s.x - sx).roundToDouble(),
          o.t,
          colourAssist: o.colourAssist,
        );
      } else if (pictureCache == null) {
        _drawSpikes(canvas, (s.x - sx).roundToDouble(), s.y, s.w, s.h, s.dir);
      }
    }

    if (o.pads) {
      for (final p in c.pads) {
        if (p.x + p.w < camX || p.x > camX + viewW) continue;
        _drawPad(canvas, (p.x - sx).roundToDouble(), p.y, p.w, p.g, o.t);
      }
    }

    for (final z in c.zones) {
      if (z.x + z.w < camX || z.x > camX + viewW) continue;
      _drawZone(canvas, (z.x - sx).roundToDouble(), z.w, o.t);
    }

    if (pictureCache == null &&
        o.showCheckpoints &&
        (c.kind == ChunkKind.track || c.kind == ChunkKind.safe) &&
        i > 1 &&
        level.checkpoints.contains(c.x + GameConstants.respawnDx)) {
      final fx = (c.x + GameConstants.respawnDx - sx).roundToDouble();
      canvas.drawRect(
        Rect.fromLTWH(fx, GameConstants.floorY - 26, 2, 26),
        _inkPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(fx + 2, GameConstants.floorY - 26, 9, 6),
        _yellowPaint,
      );
    }
  }

  _drawStart(canvas, sx, o, viewW: viewW);
  if (level.finishX != null) {
    // Cull in camera/screen space. Draw in world space when the Flame camera
    // owns the transform (sx == 0); otherwise draw screen-relative.
    final screenX = level.finishX! - camX;
    if (screenX >= -160 && screenX <= viewW + 220) {
      _drawFinish(
        canvas,
        worldSpace ? level.finishX! : screenX,
        o.t,
      );
    }
  }
}

void _drawSolid(
  Canvas canvas,
  Rect2D r,
  double sx,
  MapTheme theme,
  bool hazard, [
  bool joinL = false,
  bool joinR = false,
  Quality quality = Quality.high,
]) {
  final x = (r.x - sx).roundToDouble();
  final y = r.y.roundToDouble();
  final w = r.w;
  final h = r.h;

  _fillPaint.color = theme.platDark;
  canvas.drawRect(Rect.fromLTWH(x, y, w, h), _fillPaint);
  _fillPaint.color = theme.plat;
  canvas.drawRect(
    Rect.fromLTWH(
      x + (joinL ? 0 : 1),
      y + 1,
      w - (joinL ? 0 : 1) - (joinR ? 0 : 1),
      h - 2,
    ),
    _fillPaint,
  );
  _drawTexture(canvas, x, y, w, h, r.x.round(), theme, joinL, joinR, quality);

  final isFloor = y > 150;
  final isCeil = y + h < 210 && y < 0;
  final showTop = hazard || isFloor || !isCeil;
  final showBot = hazard || isCeil || !isFloor;

  _hiPaint.color = theme.platHi;
  if (showTop) {
    canvas.drawRect(Rect.fromLTWH(x, y, w, 2), _hiPaint);
    canvas.drawRect(Rect.fromLTWH(x, y + 2, w, 1), _inkPaint);
  }
  if (showBot) {
    canvas.drawRect(Rect.fromLTWH(x, y + h - 2, w, 2), _hiPaint);
    canvas.drawRect(Rect.fromLTWH(x, y + h - 3, w, 1), _inkPaint);
  }
  if (!joinL) canvas.drawRect(Rect.fromLTWH(x, y, 1, h), _inkPaint);
  if (!joinR) canvas.drawRect(Rect.fromLTWH(x + w - 1, y, 1, h), _inkPaint);

  if (hazard) {
    final band = y + 4;
    for (var k = 0; k < w; k += 8) {
      canvas.drawRect(
        Rect.fromLTWH(x + k, band, math.min(8.0, w - k), 4),
        (k ~/ 8).isEven ? _yellowPaint : _inkPaint,
      );
    }
  }

  _fillPaint.color = theme.platDark;
  final startBolt = (((8 - r.x.round()) % 32) + 32) % 32;
  for (var k = startBolt; k < w; k += 32) {
    if (showTop && !hazard) {
      canvas.drawRect(Rect.fromLTWH(x + k, y + 6, 2, 2), _fillPaint);
    }
    if (showBot) {
      canvas.drawRect(Rect.fromLTWH(x + k, y + h - 8, 2, 2), _fillPaint);
    }
  }
}

void _drawTexture(
  Canvas canvas,
  double x,
  double y,
  double w,
  double h,
  int wx,
  MapTheme theme,
  bool joinL,
  bool joinR,
  Quality quality,
) {
  final inner = Rect.fromLTWH(
    x + (joinL ? 0 : 1),
    y + 3,
    w - (joinL ? 0 : 1) - (joinR ? 0 : 1),
    h - 6,
  );
  if (inner.width <= 0 || inner.height <= 0) return;

  canvas.save();
  canvas.clipRect(inner);
  final t0 = (wx / 8).floor();
  final t1 = ((wx + w) / 8).ceil();
  final seam32 = (((-wx) % 32) + 32) % 32;
  final lowQ = quality == Quality.low;

  switch (theme.style) {
    case MapStyle.concrete:
      _fillPaint.color = theme.seam;
      for (var k = seam32; k < w; k += 32) {
        canvas.drawRect(Rect.fromLTWH(x + k, y + 2, 1, h - 4), _fillPaint);
      }
      if (!lowQ) {
        _fillPaint.color = theme.platDark;
        for (var i = t0; i < t1; i++) {
          for (var j = 0; j < h; j += 6) {
            final n = _noise(i * 31 + j, 2);
            if (n > 0.72) {
              canvas.drawRect(
                Rect.fromLTWH(
                  x + i * 8 - wx + (n * 7).floor(),
                  y + j + 3,
                  1,
                  1,
                ),
                _fillPaint,
              );
            }
          }
        }
      }
      break;
    case MapStyle.rust:
      _fillPaint.color = theme.seam;
      _fillPaint2.color = theme.platDark.withValues(alpha: 0.55);
      _hiPaint.color = theme.platHi.withValues(alpha: 0.35);
      for (var i = (wx / 24).floor(); i * 24 < wx + w; i++) {
        final px = x + i * 24 - wx;
        canvas.drawRect(Rect.fromLTWH(px, y, 1, h), _fillPaint);
        if (!lowQ) {
          final n = _noise(i, 4);
          canvas.drawRect(
            Rect.fromLTWH(
              px + 2 + (n * 14).floor(),
              y + 3,
              2,
              math.min(h - 6, 4 + (n * 14).floorToDouble()),
            ),
            _fillPaint2,
          );
          canvas.drawRect(Rect.fromLTWH(px + 1, y + 3, 1, h - 6), _hiPaint);
        }
      }
      break;
    case MapStyle.stone:
      _fillPaint.color = theme.seam;
      var row = 0;
      for (var j = 3.0; j < h; j += 7.0, row++) {
        canvas.drawRect(Rect.fromLTWH(x, y + j, w, 1), _fillPaint);
        if (!lowQ) {
          final off = row.isOdd ? 8 : 0;
          final startK = (((-(wx + off)) % 16) + 16) % 16;
          for (var k = startK; k < w; k += 16) {
            canvas.drawRect(Rect.fromLTWH(x + k, y + j, 1, 7), _fillPaint);
          }
        }
      }
      break;
    case MapStyle.ruins:
      _fillPaint.color = theme.seam;
      for (var k = seam32; k < w; k += 32) {
        canvas.drawRect(Rect.fromLTWH(x + k, y + 2, 1, h - 4), _fillPaint);
      }
      if (!lowQ) {
        _fillPaint.color = theme.platDark;
        for (var i = (wx / 20).floor(); i * 20 < wx + w; i++) {
          final n = _noise(i, 6);
          if (n < 0.45) continue;
          var cx = x + i * 20 - wx + (n * 10).floor();
          var cy = y + 3;
          for (var s = 0; s < 6 + n * 6 && cy < y + h - 3; s++) {
            canvas.drawRect(Rect.fromLTWH(cx, cy, 1, 2), _fillPaint);
            cx += _noise(i * 7 + s, 8) > 0.5 ? 1 : -1;
            cy += 2;
          }
        }
      }
      break;
    case MapStyle.steel:
      if (!lowQ) {
        _fillPaint.color = theme.platHi.withValues(alpha: 0.35);
        for (var i = t0; i < t1; i++) {
          for (var j = 4, r = 0; j < h - 2; j += 5, r++) {
            final px = x + i * 8 - wx + (r.isOdd ? 4 : 0);
            canvas.drawRect(
              Rect.fromLTWH(px, y + j.toDouble(), 2, 1),
              _fillPaint,
            );
            canvas.drawRect(
              Rect.fromLTWH(px + 1, y + j + 1.0, 2, 1),
              _fillPaint,
            );
          }
        }
      }
      _fillPaint.color = theme.seam;
      for (var k = seam32; k < w; k += 32) {
        canvas.drawRect(Rect.fromLTWH(x + k, y + 2, 1, h - 4), _fillPaint);
      }
      break;
    case MapStyle.violet:
      _fillPaint.color = theme.seam;
      for (var k = seam32; k < w; k += 32) {
        canvas.drawRect(Rect.fromLTWH(x + k, y + 2, 1, h - 4), _fillPaint);
      }
      final mid = y + (h / 2).floorToDouble();
      _fillPaint.color = const Color(0xFFC9B8FF).withValues(alpha: 0.5);
      canvas.drawRect(Rect.fromLTWH(x, mid, w, 1), _fillPaint);
      _fillPaint.color = const Color(0xFFC9B8FF).withValues(alpha: 0.18);
      canvas.drawRect(Rect.fromLTWH(x, mid - 1, w, 3), _fillPaint);
      break;
  }
  canvas.restore();
}

void _drawSpikes(
  Canvas canvas,
  double x,
  double y,
  double w,
  double h,
  SpikeDir dir,
) {
  final n = math.max(1, (w / 8).round());
  final sw = w / n;

  for (var i = 0; i < n; i++) {
    final bx = x + i * sw;
    _scratchPath.reset();
    if (dir == SpikeDir.up) {
      _scratchPath
        ..moveTo(bx, y + h)
        ..lineTo(bx + sw / 2, y)
        ..lineTo(bx + sw, y + h);
    } else {
      _scratchPath
        ..moveTo(bx, y)
        ..lineTo(bx + sw / 2, y + h)
        ..lineTo(bx + sw, y);
    }
    _scratchPath.close();
    canvas.drawPath(_scratchPath, _spikeFillPaint);
    canvas.drawPath(_scratchPath, _spikeStrokePaint);
  }
}

void _drawPopSpikes(
  Canvas canvas,
  SpikeDef s,
  double x,
  double t, {
  bool colourAssist = false,
}) {
  final (:u, :out) = spikeCycle(s, t);
  final on = s.onRatio ?? 0.5;
  final base = s.dir == SpikeDir.up ? s.y + s.h : s.y;

  canvas.drawRect(
    Rect.fromLTWH(x, s.dir == SpikeDir.up ? base - 2 : base, s.w, 2),
    _inkPaint,
  );
  if (out) {
    final k = math.min(1.0, u / math.max(0.01, on * 0.15));
    final h = math.max(2, (s.h * k).round()).toDouble();
    _drawSpikes(
      canvas,
      x,
      s.dir == SpikeDir.up ? base - h : base,
      s.w,
      h,
      s.dir,
    );
    return;
  }

  final warn = u > 0.75 && (t * 14).floor().isEven;
  _fillPaint.color = warn ? const Color(0xFFE84B4B) : const Color(0xFF5A2A2A);
  for (var k = 2.0; k < s.w - 2; k += 8) {
    canvas.drawRect(
      Rect.fromLTWH(
        x + k + 1,
        s.dir == SpikeDir.up ? base - 3 : base + 1,
        4,
        2,
      ),
      _fillPaint,
    );
  }
  if (colourAssist && u > 0.5) {
    final peek = math.max(1, (3 * ((u - 0.5) / 0.5)).round()).toDouble();
    _drawSpikes(
      canvas,
      x,
      s.dir == SpikeDir.up ? base - peek : base,
      s.w,
      peek,
      s.dir,
    );
    final cx = (x + s.w / 2).roundToDouble();
    final sy = s.dir == SpikeDir.up ? base - 20 : base + 8;
    _scratchPath
      ..reset()
      ..moveTo(cx, sy)
      ..lineTo(cx + 6, sy + 11)
      ..lineTo(cx - 6, sy + 11)
      ..close();
    canvas.drawPath(_scratchPath, _inkPaint);
    canvas.drawRect(Rect.fromLTWH(cx - 1, sy + 3, 2, 4), _whitePaint);
    canvas.drawRect(Rect.fromLTWH(cx - 1, sy + 8, 2, 2), _whitePaint);
  }
}

void _drawPad(Canvas canvas, double x, double y, double w, int g, double t) {
  final top = g == 1 ? y - 1 : y - 3;
  canvas.drawRect(Rect.fromLTWH(x, top, w, 4), _inkPaint);
  final lit = (t * 10).floor() % 4;
  for (var i = 0; i < 4; i++) {
    final paint = i == lit ? _whitePaint : _yellowPaint;
    final cx = x + 6 + i * 14;
    canvas.drawRect(Rect.fromLTWH(cx, top + 1, 3, 2), paint);
    canvas.drawRect(Rect.fromLTWH(cx + 3, top + 1, 2, 2), paint);
    canvas.drawRect(Rect.fromLTWH(cx + 5, top + 1, 2, 2), paint);
  }
}

void drawOrb(Canvas canvas, double x, double y, double t) {
  final cx = x.roundToDouble();
  final cy = (y + math.sin(t * 5 + x * 0.01) * 1.5).roundToDouble();
  final pulse = (t * 6).floor().isEven;

  _drawDiamond(canvas, cx, cy, 8.0, _inkPaint);
  _fillPaint.color = const Color(0xFF5FE1FF);
  _drawDiamond(canvas, cx, cy, 6.0, _fillPaint);
  _fillPaint.color = pulse ? const Color(0xFFFFFFFF) : const Color(0xFFC8F6FF);
  _drawDiamond(canvas, cx, cy, 3.0, _fillPaint);
}

void _drawDiamond(
  Canvas canvas,
  double cx,
  double cy,
  double r,
  Paint paint,
) {
  _scratchPath
    ..reset()
    ..moveTo(cx, cy - r)
    ..lineTo(cx + r, cy)
    ..lineTo(cx, cy + r)
    ..lineTo(cx - r, cy)
    ..close();
  canvas.drawPath(_scratchPath, paint);
}

void drawUppercut(
  Canvas canvas,
  double x0,
  double y0,
  double x1,
  double y1,
  int g,
  double age,
  Color color,
) {
  final k = age / 0.3;
  if (k >= 1) return;
  final alpha = (1 - k).clamp(0.0, 1.0);
  _strokePaint
    ..color = color.withValues(alpha: alpha)
    ..strokeWidth = 2;
  final frac = math.min(1.0, k * 3);
  canvas.drawLine(
    Offset(x0, y0),
    Offset(x0 + (x1 - x0) * frac, y0 + (y1 - y0) * frac),
    _strokePaint,
  );
  _fillPaint.color = const Color(0xFFFFFFFF).withValues(alpha: alpha);
  for (var i = 0; i < 3; i++) {
    final cy = y1 - g * (6 + i * 7 + k * 14);
    _scratchPath
      ..reset()
      ..moveTo(x1 - 5, cy + g * 3)
      ..lineTo(x1, cy - g * 2)
      ..lineTo(x1 + 5, cy + g * 3)
      ..lineTo(x1, cy)
      ..close();
    canvas.drawPath(_scratchPath, _fillPaint);
  }
}

void drawQuake(
  Canvas canvas,
  double x,
  double y,
  double range,
  double age,
  Color color,
) {
  final k = age / 0.3;
  if (k >= 1) return;
  final ease = 1 - math.pow(1 - k, 3).toDouble();
  final alpha = (1 - k).clamp(0.0, 1.0);
  final rx = math.max(1.0, range * ease);
  final ry = 6.0 + 10.0 * ease;
  final rect = Rect.fromCenter(
    center: Offset(x, y),
    width: rx * 2,
    height: ry * 2,
  );

  _strokePaint
    ..color = color.withValues(alpha: alpha)
    ..strokeWidth = 3;
  canvas.drawOval(rect, _strokePaint);
  _strokePaint
    ..color = const Color(0xFFFFFFFF).withValues(alpha: alpha)
    ..strokeWidth = 1;
  canvas.drawOval(rect, _strokePaint);
}

void drawDizzy(Canvas canvas, double cx, double headY, double t) {
  for (var i = 0; i < 3; i++) {
    final a = t * 9 + (i * math.pi * 2) / 3;
    final sx = (cx + math.cos(a) * 8).roundToDouble() - 1;
    final sy = (headY + math.sin(a) * 2.5).roundToDouble() - 1;
    canvas.drawRect(
      Rect.fromLTWH(sx, sy, 3, 3),
      i == 0 ? _yellowPaint : _whitePaint,
    );
  }
}

void _drawZone(Canvas canvas, double x, double w, double t) {
  _fillPaint.color = const Color(0xFFC9B8FF).withValues(alpha: 0.22);
  canvas.drawRect(
    Rect.fromLTWH(
      x,
      GameConstants.ceilY,
      w,
      GameConstants.floorY - GameConstants.ceilY,
    ),
    _fillPaint,
  );
  _fillPaint.color = const Color(0xFFFFFFFF).withValues(alpha: 0.9);
  canvas.drawRect(
    Rect.fromLTWH(
      x,
      GameConstants.ceilY,
      1,
      GameConstants.floorY - GameConstants.ceilY,
    ),
    _fillPaint,
  );
  canvas.drawRect(
    Rect.fromLTWH(
      x + w - 1,
      GameConstants.ceilY,
      1,
      GameConstants.floorY - GameConstants.ceilY,
    ),
    _fillPaint,
  );
  final off = (t * 40) % 24;
  for (var y = GameConstants.ceilY + off; y < GameConstants.floorY; y += 24) {
    final up = ((y - GameConstants.ceilY) / 24).floor().isEven;
    final cx = x + w / 2;
    _scratchPath.reset();
    if (up) {
      _scratchPath
        ..moveTo(cx - 4, y + 4)
        ..lineTo(cx + 4, y + 4)
        ..lineTo(cx, y - 1);
    } else {
      _scratchPath
        ..moveTo(cx - 4, y - 1)
        ..lineTo(cx + 4, y - 1)
        ..lineTo(cx, y + 4);
    }
    _scratchPath.close();
    canvas.drawPath(_scratchPath, _fillPaint);
  }
}

void drawChaseWall(Canvas canvas, double sx, double t) {
  if (sx < -20) return;
  _fillPaint.color = const Color(0xFFE84B4B).withValues(alpha: 0.55);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, math.min(GameConstants.viewW, sx), GameConstants.viewH),
    _fillPaint,
  );
  final baseX = sx.roundToDouble();
  for (var y = 0.0; y < GameConstants.viewH; y += 12) {
    final jag = (((y / 12).floor() + (t * 12).floor()) % 2) * 5.0;
    canvas.drawRect(
      Rect.fromLTWH(baseX - 3 - jag, y, 3 + jag, 12),
      _inkPaint,
    );
  }
}

void _drawChecker(
  Canvas canvas,
  double x,
  double y,
  double w,
  double h,
  double size,
) {
  for (var yy = 0.0; yy < h; yy += size) {
    for (var xx = 0.0; xx < w; xx += size) {
      final even = (((xx + yy) / size).round()).isEven;
      canvas.drawRect(
        Rect.fromLTWH(
          x + xx,
          y + yy,
          math.min(size, w - xx),
          math.min(size, h - yy),
        ),
        even ? _whitePaint : _inkPaint,
      );
    }
  }
}

void _paintCentered(Canvas canvas, TextPainter tp, Offset center) {
  tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
}

void _drawStart(
  Canvas canvas,
  double camX,
  LevelDrawOptions o, {
  double viewW = GameConstants.viewW,
}) {
  final x = GameConstants.startLineX - camX;
  if (x < -120 || x > viewW + 40) return;

  for (var k = -96.0; k < 64.0; k += 8) {
    final p = (((k + 96) / 8).round()).isEven ? _yellowPaint : _inkPaint;
    canvas.drawRect(Rect.fromLTWH(x + k, GameConstants.floorY + 6, 8, 4), p);
    canvas.drawRect(Rect.fromLTWH(x + k, GameConstants.ceilY - 10, 8, 4), p);
  }
  _drawChecker(
    canvas,
    x,
    GameConstants.ceilY,
    8,
    GameConstants.floorY - GameConstants.ceilY,
    4,
  );
  canvas.drawRect(
    Rect.fromLTWH(x - 58, GameConstants.ceilY + 6, 46, 15),
    _inkPaint,
  );
  canvas.drawRect(
    Rect.fromLTWH(x - 57, GameConstants.ceilY + 7, 44, 13),
    _yellowPaint,
  );
  _paintCentered(
    canvas,
    _getStartTextPainter(),
    Offset(x - 35, GameConstants.ceilY + 13.5),
  );

  final lights = o.lights;
  if (lights != null) {
    final lx = x + 20;
    canvas.drawRect(
      Rect.fromLTWH(lx, GameConstants.ceilY + 2, 40, 13),
      _inkPaint,
    );
    for (var i = 0; i < 3; i++) {
      final on = lights > i;
      final go = lights >= 4;
      _fillPaint.color = go
          ? const Color(0xFF65C94D)
          : on
          ? const Color(0xFFE84B4B)
          : const Color(0xFF3A414C);
      canvas.drawRect(
        Rect.fromLTWH(lx + 4 + i * 12, GameConstants.ceilY + 5, 8, 7),
        _fillPaint,
      );
    }
  }
}

/// Official finish gate (Image 1): floor-to-ceiling checkered column, yellow
/// FINISH banner on the column, and checkered flags at the base.
void _drawFinish(Canvas canvas, double rawX, double t) {
  final x = rawX.roundToDouble();
  final corridorH = GameConstants.floorY - GameConstants.ceilY;
  const cell = 10.0;
  const bandW = cell * 2;

  // Vertical black/white checkered column through the playable corridor.
  _drawChecker(
    canvas,
    x,
    GameConstants.ceilY,
    bandW,
    corridorH,
    cell,
  );
  // Thin ink posts for silhouette against busy backgrounds.
  canvas.drawRect(
    Rect.fromLTWH(x - 3, GameConstants.ceilY, 3, corridorH),
    _inkPaint,
  );
  canvas.drawRect(
    Rect.fromLTWH(x + bandW, GameConstants.ceilY, 3, corridorH),
    _inkPaint,
  );

  // Yellow FINISH sign mounted on the column near the ceiling.
  final signY = GameConstants.ceilY + 8;
  canvas.drawRect(Rect.fromLTWH(x - 36, signY, 92, 26), _inkPaint);
  canvas.drawRect(Rect.fromLTWH(x - 34, signY + 2, 88, 22), _yellowPaint);
  _paintCentered(
    canvas,
    _getFinishTextPainter(),
    Offset(x + 10, signY + 13),
  );

  // Checkered flags flanking the base of the gate.
  for (final fx in <double>[x - 28, x + bandW + 14]) {
    canvas.drawRect(
      Rect.fromLTWH(fx, GameConstants.floorY - 40, 2.5, 40),
      _inkPaint,
    );
    final wave = math.sin(t * 8 + fx) * 1.5;
    _drawChecker(
      canvas,
      fx + 2.5,
      GameConstants.floorY - 40 + wave.roundToDouble(),
      14,
      10,
      5,
    );
  }
}

void drawEmoteBubble(
  Canvas canvas,
  String text,
  double cx,
  double bodyY,
  bool flipped,
  Color color,
  double age, [
  double extraY = 0.0,
]) {
  final a = age < 0.12
      ? age / 0.12
      : age > 1.5
      ? math.max(0.0, 1 - (age - 1.5) / 0.3)
      : 1.0;
  if (a <= 0) return;
  final rise = age < 0.12 ? (1 - age / 0.12) * 4 : 0.0;
  final label = text.toUpperCase();
  final tp = _getEmoteTextPainter(label, a);
  final w = tp.width.ceilToDouble() + 10;
  const h = 13.0;
  final y = flipped
      ? bodyY + GameConstants.runnerH + 22 + extraY + rise
      : bodyY - 24 - extraY - rise;
  final x = (cx - w / 2).roundToDouble();

  _scratchPath
    ..reset()
    ..moveTo(x + 3, y - h / 2)
    ..lineTo(x + w + 1, y - h / 2)
    ..lineTo(x + w - 3, y + h / 2)
    ..lineTo(x - 1, y + h / 2)
    ..close();
  _fillPaint.color = _ink.withValues(alpha: a);
  canvas.drawPath(_scratchPath, _fillPaint);
  _fillPaint.color = color.withValues(alpha: a);
  canvas.drawRect(
    Rect.fromLTWH(x + 1, flipped ? y - h / 2 : y + h / 2 - 2, w - 2, 2),
    _fillPaint,
  );
  tp.paint(
    canvas,
    Offset(
      cx.roundToDouble() - tp.width / 2,
      y.roundToDouble() - tp.height / 2,
    ),
  );
}
