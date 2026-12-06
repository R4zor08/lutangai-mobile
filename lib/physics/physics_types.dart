/// Physics structs and enums ported from `src/shared/game/physics.ts`.
/// Used by `stepBody`, `canSwitch`, and `doSwitch` in `lib/physics/physics.dart`.
class Rect2D {
  const Rect2D(this.x, this.y, this.w, this.h);

  final double x;
  final double y;
  final double w;
  final double h;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'y': y,
    'w': w,
    'h': h,
  };

  factory Rect2D.fromJson(Map<String, dynamic> json) => Rect2D(
    (json['x'] as num).toDouble(),
    (json['y'] as num).toDouble(),
    (json['w'] as num).toDouble(),
    (json['h'] as num).toDouble(),
  );
}

enum SpikeDir { up, down }

class SpikeDef {
  const SpikeDef({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.dir,
    this.period,
    this.phase,
    this.onRatio,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final SpikeDir dir;
  final double? period;
  final double? phase;
  final double? onRatio;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'y': y,
    'w': w,
    'h': h,
    'dir': dir.name,
    if (period != null) 'period': period,
    if (phase != null) 'phase': phase,
    if (onRatio != null) 'on': onRatio,
  };

  factory SpikeDef.fromJson(Map<String, dynamic> json) => SpikeDef(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    w: (json['w'] as num).toDouble(),
    h: (json['h'] as num).toDouble(),
    dir: SpikeDir.values.byName(json['dir'] as String),
    period: (json['period'] as num?)?.toDouble(),
    phase: (json['phase'] as num?)?.toDouble(),
    onRatio: ((json['on'] ?? json['onRatio']) as num?)?.toDouble(),
  );
}

class MoverDef {
  const MoverDef({
    required this.x,
    required this.w,
    required this.h,
    required this.baseY,
    required this.amp,
    required this.period,
    required this.phase,
  });

  final double x;
  final double w;
  final double h;
  final double baseY;
  final double amp;
  final double period;
  final double phase;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'w': w,
    'h': h,
    'baseY': baseY,
    'amp': amp,
    'period': period,
    'phase': phase,
  };

  factory MoverDef.fromJson(Map<String, dynamic> json) => MoverDef(
    x: (json['x'] as num).toDouble(),
    w: (json['w'] as num).toDouble(),
    h: (json['h'] as num).toDouble(),
    baseY: (json['baseY'] as num).toDouble(),
    amp: (json['amp'] as num).toDouble(),
    period: (json['period'] as num).toDouble(),
    phase: (json['phase'] as num).toDouble(),
  );
}

enum DeathCause { none, spike, fall, trapped }

class BodyState {
  BodyState({
    required this.x,
    required this.y,
    this.vy = 0,
    this.g = 1,
    this.grounded = true,
    this.airSwitch = true,
    this.blocked = false,
    this.blockedTime = 0,
    this.dead = false,
    this.cause = DeathCause.none,
    this.landed = false,
    this.zoneX = -1,
    this.zoned = false,
  });

  double x;
  double y;
  double vy;
  int g; // 1 = floor, -1 = ceiling
  bool grounded;
  bool airSwitch;
  bool blocked;
  double blockedTime;
  bool dead;
  DeathCause cause;
  bool landed;
  double zoneX;
  bool zoned;
}
