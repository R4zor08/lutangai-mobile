import 'dart:math' as math;
import 'dart:ui';

import '../config/game_constants.dart';
import '../models/enums.dart';

enum ParticleShape {
  sq,
  flame,
  streak,
  leaf,
  spark,
  puff,
  chevron,
  heart,
  drop,
  ring,
}

class Particle {
  Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.max,
    required this.color,
    required this.size,
    this.shape = ParticleShape.sq,
    this.ay = 0.0,
    this.spin = 0.0,
  });

  double x;
  double y;
  double vx;
  double vy;
  double life;
  double max;
  Color color;
  double size;
  ParticleShape shape;
  double ay;
  double spin;
}

class ParticlePool {
  ParticlePool([math.Random? rng]) : _rng = rng ?? math.Random();

  static const int maxParts = 220;

  final List<Particle> live = <Particle>[];
  final List<Particle> _pool = <Particle>[];
  final math.Random _rng;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;

  ({int live, int pooled, int max}) stats() =>
      (live: live.length, pooled: _pool.length, max: maxParts);

  void clear() {
    while (live.isNotEmpty) {
      final p = live.removeLast();
      if (_pool.length < maxParts) _pool.add(p);
    }
  }

  void _spawn({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double max,
    required Color color,
    required double size,
    ParticleShape shape = ParticleShape.sq,
    double ay = 0.0,
    double spin = 0.0,
  }) {
    if (live.length >= maxParts) return;
    if (_pool.isEmpty) {
      live.add(
        Particle(
          x: x,
          y: y,
          vx: vx,
          vy: vy,
          life: 0.0,
          max: max,
          color: color,
          size: size,
          shape: shape,
          ay: ay,
          spin: spin,
        ),
      );
      return;
    }
    final q = _pool.removeLast();
    q.x = x;
    q.y = y;
    q.vx = vx;
    q.vy = vy;
    q.life = 0.0;
    q.max = max;
    q.color = color;
    q.size = size;
    q.shape = shape;
    q.ay = ay;
    q.spin = spin;
    live.add(q);
  }

  static ParticleShape shapeFor(FxKind fx) {
    switch (fx) {
      case FxKind.fire:
        return ParticleShape.flame;
      case FxKind.wind:
        return ParticleShape.streak;
      case FxKind.leaf:
        return ParticleShape.leaf;
      case FxKind.spark:
        return ParticleShape.spark;
      case FxKind.mist:
        return ParticleShape.puff;
      case FxKind.momentum:
        return ParticleShape.chevron;
      case FxKind.heart:
        return ParticleShape.heart;
      case FxKind.water:
        return ParticleShape.drop;
    }
  }

  Color _pickColor(List<Color> colors) => colors[_rng.nextInt(colors.length)];

  void spawnTrail(FxKind fx, List<Color> colors, double x, double y, int g) {
    if (live.length >= maxParts) return;
    final shape = shapeFor(fx);
    final up = -g.toDouble();
    var vx = -30.0 - _rng.nextDouble() * 30.0;
    var vy = up * (6.0 + _rng.nextDouble() * 14.0);
    var max = 0.35 + _rng.nextDouble() * 0.25;
    var size = 2.0;
    var ay = 0.0;
    var spin = 0.0;

    switch (fx) {
      case FxKind.fire:
        ay = up * 40.0;
        size = 3.0;
        break;
      case FxKind.wind:
        vx = -90.0 - _rng.nextDouble() * 60.0;
        vy = 0.0;
        max = 0.22;
        size = 6.0 + _rng.nextDouble() * 6.0;
        break;
      case FxKind.leaf:
        vy = up * 4.0;
        ay = g * 18.0;
        spin = _rng.nextDouble() * 6.0;
        max = 0.6;
        break;
      case FxKind.mist:
        vx = -14.0 - _rng.nextDouble() * 10.0;
        size = 4.0 + _rng.nextDouble() * 2.0;
        max = 0.6;
        break;
      case FxKind.momentum:
        vx = -70.0;
        vy = 0.0;
        max = 0.25;
        size = 4.0;
        break;
      case FxKind.heart:
        vy = up * 18.0;
        max = 0.55;
        break;
      case FxKind.water:
        vy = up * 22.0;
        ay = g * 160.0;
        max = 0.45;
        break;
      case FxKind.spark:
        break;
    }

    _spawn(
      x: x,
      y: y,
      vx: vx,
      vy: vy,
      max: max,
      color: _pickColor(colors),
      size: size,
      shape: shape,
      ay: ay,
      spin: spin,
    );
  }

  void spawnSwitchBurst(
    FxKind fx,
    List<Color> colors,
    double x,
    double y,
    int g, [
    int count = 9,
  ]) {
    final shape = shapeFor(fx);
    final size = shape == ParticleShape.streak
        ? 6.0
        : (shape == ParticleShape.puff ? 4.0 : 2.0);
    for (var i = 0; i < count; i++) {
      if (live.length >= maxParts) break;
      final a =
          (math.pi / 2) * (g == 1 ? 1.0 : -1.0) +
          (_rng.nextDouble() - 0.5) * math.pi * 0.9;
      final s = 40.0 + _rng.nextDouble() * 70.0;
      _spawn(
        x: x,
        y: y,
        vx: math.cos(a) * s - 20.0,
        vy: -math.sin(a) * s,
        max: 0.3 + _rng.nextDouble() * 0.25,
        color: _pickColor(colors),
        size: size,
        shape: shape,
        spin: _rng.nextDouble() * 6.0,
      );
    }
  }

  void spawnPerfect(double x, double y, Color color) {
    _spawn(
      x: x,
      y: y,
      vx: 0,
      vy: 0,
      max: 0.3,
      color: const Color(0xFFFFFFFF),
      size: 6,
      shape: ParticleShape.ring,
    );
    _spawn(
      x: x,
      y: y,
      vx: 0,
      vy: 0,
      max: 0.24,
      color: color,
      size: 3,
      shape: ParticleShape.ring,
    );
    for (var i = 0; i < 10; i++) {
      if (live.length >= maxParts) break;
      final a = (i / 10.0) * math.pi * 2.0;
      _spawn(
        x: x,
        y: y,
        vx: math.cos(a) * 110.0,
        vy: math.sin(a) * 110.0,
        max: 0.25,
        color: i.isOdd ? const Color(0xFFFFC928) : const Color(0xFFFFFFFF),
        size: 2,
        shape: ParticleShape.spark,
      );
    }
  }

  void spawnDust(
    double x,
    double y,
    int dir,
    int count, [
    Color color = const Color(0xFFB8C4D1),
  ]) {
    for (var i = 0; i < count; i++) {
      if (live.length >= maxParts) break;
      _spawn(
        x: x,
        y: y,
        vx: -20.0 - _rng.nextDouble() * 40.0,
        vy: -dir * (10.0 + _rng.nextDouble() * 30.0),
        max: 0.35 + _rng.nextDouble() * 0.25,
        color: color,
        size: 2,
      );
    }
  }

  void spawnBurst(double x, double y, Color color, int count) {
    for (var i = 0; i < count; i++) {
      if (live.length >= maxParts) break;
      final a = _rng.nextDouble() * math.pi * 2.0;
      final s = 40.0 + _rng.nextDouble() * 90.0;
      _spawn(
        x: x,
        y: y,
        vx: math.cos(a) * s,
        vy: math.sin(a) * s,
        max: 0.4 + _rng.nextDouble() * 0.3,
        color: color,
        size: 2,
      );
    }
  }

  void update(double dt) {
    for (var i = live.length - 1; i >= 0; i--) {
      final p = live[i];
      p.life += dt;
      if (p.ay != 0) p.vy += p.ay * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (p.ay == 0) p.vy *= 0.96;
      if (p.spin != 0) p.spin += dt * 8.0;
      if (p.life >= p.max) {
        final last = live.removeLast();
        if (!identical(last, p)) live[i] = last;
        if (_pool.length < maxParts) _pool.add(p);
      }
    }
  }

  void draw(Canvas canvas, double camX) {
    final fillPaint = _fillPaint;
    final strokePaint = _strokePaint;

    for (final p in live) {
      final k = p.life / p.max;
      final fade = (1.0 - k).clamp(0.0, 1.0);
      final x = (p.x - camX).roundToDouble();
      final y = p.y.roundToDouble();

      switch (p.shape) {
        case ParticleShape.flame:
          fillPaint.color = p.color.withValues(alpha: fade);
          final s = math.max(1, (p.size * (1.0 - k * 0.7)).round()).toDouble();
          canvas.drawRect(Rect.fromLTWH(x, y, s, s), fillPaint);
          break;
        case ParticleShape.streak:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(
            Rect.fromLTWH(x, y, p.size.roundToDouble(), 1),
            fillPaint,
          );
          break;
        case ParticleShape.leaf:
          fillPaint.color = p.color.withValues(alpha: fade);
          final flip = math.sin(p.spin) > 0;
          canvas.drawRect(
            Rect.fromLTWH(x, y, flip ? 3 : 2, flip ? 2 : 3),
            fillPaint,
          );
          break;
        case ParticleShape.spark:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(Rect.fromLTWH(x - 1, y, 3, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x, y - 1, 1, 3), fillPaint);
          break;
        case ParticleShape.puff:
          fillPaint.color = p.color.withValues(alpha: fade * 0.5);
          final s = (p.size + k * 3).roundToDouble();
          canvas.drawRect(Rect.fromLTWH(x, y, s, s), fillPaint);
          break;
        case ParticleShape.chevron:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(Rect.fromLTWH(x, y - 2, 1, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 1, y - 1, 1, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 2, y, 1, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 1, y + 1, 1, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x, y + 2, 1, 1), fillPaint);
          break;
        case ParticleShape.heart:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(Rect.fromLTWH(x, y, 2, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 3, y, 2, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x, y + 1, 5, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 1, y + 2, 3, 1), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x + 2, y + 3, 1, 1), fillPaint);
          break;
        case ParticleShape.drop:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), fillPaint);
          canvas.drawRect(Rect.fromLTWH(x, y - 1, 1, 1), fillPaint);
          break;
        case ParticleShape.ring:
          final r = 4.0 + k * 22.0;
          strokePaint
            ..color = p.color.withValues(alpha: fade)
            ..strokeWidth = math.max(0.5, p.size * fade * 0.5);
          canvas.drawCircle(Offset(p.x - camX, p.y), r, strokePaint);
          break;
        case ParticleShape.sq:
          fillPaint.color = p.color.withValues(alpha: fade);
          canvas.drawRect(Rect.fromLTWH(x, y, p.size, p.size), fillPaint);
          break;
      }
    }
  }
}

double _noise(double i, double salt) {
  final s = math.sin(i * 127.1 + salt * 311.7) * 43758.5453;
  return s - s.floorToDouble();
}

final List<({double y, double len, double off})> _speedLineSlots =
    List<({double y, double len, double off})>.generate(14, (i) {
      final y = 70.0 + _noise(i.toDouble(), 3) * 220.0;
      final len = 30.0 + _noise(i.toDouble(), 5) * 60.0;
      final off = _noise(i.toDouble(), 9) * GameConstants.viewW;
      return (y: y, len: len, off: off);
    }, growable: false);

final Paint _speedLinePaint = Paint();

void drawSpeedLines(Canvas canvas, double t, double strength) {
  if (strength <= 0) return;
  _speedLinePaint.color = const Color(
    0xFFFFFFFF,
  ).withValues(alpha: 0.18 * strength);
  final tAdvance = t * 900.0;
  for (var i = 0; i < _speedLineSlots.length; i++) {
    final slot = _speedLineSlots[i];
    final x =
        GameConstants.viewW -
        ((tAdvance + slot.off) % (GameConstants.viewW + slot.len));
    canvas.drawRect(Rect.fromLTWH(x, slot.y, slot.len, 1), _speedLinePaint);
  }
}
