import 'dart:math' as math;

import '../config/game_constants.dart';
import 'physics_types.dart';

export 'physics_types.dart';

/// Geometry near a horizontal position, as handed to `stepBody`.
class Geo {
  const Geo({
    required this.solids,
    required this.spikes,
    required this.movers,
    this.zones = const <Rect2D>[],
  });

  final List<Rect2D> solids;
  final List<SpikeDef> spikes;
  final List<MoverDef> movers;
  final List<Rect2D> zones;
}

/// Where a pop-up spike is in its cycle (`0..1`) and whether it is currently lethal.
/// Static spikes (`period == null || period == 0`) are always out.
({double u, bool out}) spikeCycle(SpikeDef s, double t) {
  final period = s.period;
  if (period == null || period == 0) {
    return (u: 0.0, out: true);
  }
  final phase = s.phase ?? 0.0;
  final on = s.onRatio ?? 0.5;
  final mod = (((t + phase) % period) + period) % period;
  final u = mod / period;
  return (u: u, out: u < on);
}

double moverY(MoverDef m, double t) =>
    m.baseY + math.sin(((t + m.phase) / m.period) * math.pi * 2) * m.amp;

BodyState makeBody(double x, double y, [int g = 1]) =>
    BodyState(x: x, y: y, g: g);

BodyState cloneBody(BodyState b) => BodyState(
  x: b.x,
  y: b.y,
  vy: b.vy,
  g: b.g,
  grounded: b.grounded,
  airSwitch: b.airSwitch,
  blocked: b.blocked,
  blockedTime: b.blockedTime,
  dead: b.dead,
  cause: b.cause,
  landed: b.landed,
  zoneX: b.zoneX,
  zoned: b.zoned,
);

bool canSwitch(BodyState b) => !b.dead && (b.grounded || b.airSwitch);

bool doSwitch(BodyState b) {
  if (!canSwitch(b)) return false;
  if (!b.grounded) b.airSwitch = false;
  b.g = b.g == 1 ? -1 : 1;
  b.grounded = false;
  b.vy = b.g * GameConstants.switchKick;
  return true;
}

void _resolveSolid(
  BodyState b,
  double prevY,
  double sx,
  double sy,
  double sw,
  double sh,
) {
  if (!(b.x + GameConstants.runnerW > sx &&
      b.x < sx + sw &&
      b.y + GameConstants.runnerH > sy &&
      b.y < sy + sh)) {
    return;
  }
  final bool onTop;
  if (prevY + GameConstants.runnerH <= sy + 1) {
    onTop = true;
  } else if (prevY >= sy + sh - 1) {
    onTop = false;
  } else {
    onTop = b.y + GameConstants.runnerH / 2 < sy + sh / 2;
  }
  if (onTop) {
    b.y = sy - GameConstants.runnerH;
    if (b.g == 1) b.grounded = true;
    if (b.vy > 0) b.vy = 0;
  } else {
    b.y = sy + sh;
    if (b.g == -1) b.grounded = true;
    if (b.vy < 0) b.vy = 0;
  }
}

/// One fixed step of runner physics, shared identically by the player, AI,
/// AI look-ahead rollout, and the procedural level BFS validator.
///
/// When [invulnerable] is true (respawn protect / practice invincible), the
/// runner ignores spikes **and** kill-plane falls so a single wipeout cannot
/// chain into extra life losses during i-frames.
void stepBody(
  BodyState b,
  Geo geo,
  double t,
  double speed, [
  bool invulnerable = false,
]) {
  if (b.dead) return;
  final wasGrounded = b.grounded;

  // Horizontal advance & solid / mover leading-edge blocking
  b.x += speed * GameConstants.dt;
  b.blocked = false;
  final top = b.y + 0.01;
  final bot = b.y + GameConstants.runnerH - 0.01;

  for (var i = 0; i < geo.solids.length; i++) {
    final s = geo.solids[i];
    if (b.x + GameConstants.runnerW > s.x &&
        b.x < s.x + s.w &&
        bot > s.y &&
        top < s.y + s.h) {
      b.x = s.x - GameConstants.runnerW;
      b.blocked = true;
    }
  }
  for (var i = 0; i < geo.movers.length; i++) {
    final m = geo.movers[i];
    final my = moverY(m, t);
    if (b.x + GameConstants.runnerW > m.x &&
        b.x < m.x + m.w &&
        bot > my &&
        top < my + m.h) {
      if (b.x + GameConstants.runnerW - speed * GameConstants.dt <= m.x + 0.5) {
        b.x = m.x - GameConstants.runnerW;
        b.blocked = true;
      }
    }
  }
  b.blockedTime = b.blocked ? b.blockedTime + GameConstants.dt : 0.0;

  // Flip zones switch gravity automatically without spending mid-air switch
  b.zoned = false;
  for (var i = 0; i < geo.zones.length; i++) {
    final z = geo.zones[i];
    if (z.x != b.zoneX &&
        b.x + GameConstants.runnerW > z.x &&
        b.x < z.x + z.w) {
      b.zoneX = z.x;
      b.g = b.g == 1 ? -1 : 1;
      b.grounded = false;
      b.vy = b.g * GameConstants.switchKick;
      b.zoned = true;
    }
  }

  // Vertical integration & resolution
  b.vy += b.g * GameConstants.gravity * GameConstants.dt;
  if (b.vy > GameConstants.maxVy) b.vy = GameConstants.maxVy;
  if (b.vy < -GameConstants.maxVy) b.vy = -GameConstants.maxVy;
  final prevY = b.y;
  b.y += b.vy * GameConstants.dt;
  b.grounded = false;

  for (var i = 0; i < geo.solids.length; i++) {
    final s = geo.solids[i];
    _resolveSolid(b, prevY, s.x, s.y, s.w, s.h);
  }
  for (var i = 0; i < geo.movers.length; i++) {
    final m = geo.movers[i];
    _resolveSolid(b, prevY, m.x, moverY(m, t), m.w, m.h);
  }

  // Confirm contact so `grounded` does not flicker on surfaces or oscillating movers
  if (!b.grounded) {
    final probe = b.g == 1 ? b.y + GameConstants.runnerH + 0.5 : b.y - 0.5;
    for (var i = 0; i < geo.solids.length; i++) {
      final s = geo.solids[i];
      if (b.x + GameConstants.runnerW > s.x &&
          b.x < s.x + s.w &&
          probe > s.y &&
          probe < s.y + s.h) {
        b.grounded = true;
        break;
      }
    }
    if (!b.grounded && (b.g == 1 ? b.vy >= 0 : b.vy <= 0)) {
      final reach = wasGrounded && !b.zoned ? 3.5 : 0.5;
      for (var i = 0; i < geo.movers.length; i++) {
        final m = geo.movers[i];
        if (b.x + GameConstants.runnerW <= m.x || b.x >= m.x + m.w) continue;
        final my = moverY(m, t);
        if (b.g == 1) {
          final gap = my - (b.y + GameConstants.runnerH);
          if (gap >= -0.5 && gap <= reach) {
            b.y = my - GameConstants.runnerH;
            b.vy = 0;
            b.grounded = true;
            break;
          }
        } else {
          final gap = b.y - (my + m.h);
          if (gap >= -0.5 && gap <= reach) {
            b.y = my + m.h;
            b.vy = 0;
            b.grounded = true;
            break;
          }
        }
      }
    }
  }

  b.landed = b.grounded && !wasGrounded;
  if (b.grounded) b.airSwitch = true;

  // Hazards (skipped entirely while invulnerable / respawn-protected)
  if (invulnerable) return;
  for (var i = 0; i < geo.spikes.length; i++) {
    final s = geo.spikes[i];
    if (s.period != null && s.period != 0 && !spikeCycle(s, t).out) continue;
    final sx = s.x + 3;
    final sw = s.w - 6;
    final sy = s.dir == SpikeDir.up ? s.y + 4 : s.y;
    final sh = s.h - 4;
    if (b.x + GameConstants.runnerW - 2 > sx &&
        b.x + 2 < sx + sw &&
        b.y + GameConstants.runnerH - 1 > sy &&
        b.y + 1 < sy + sh) {
      b.dead = true;
      b.cause = DeathCause.spike;
      return;
    }
  }
  if (b.y < GameConstants.killTop || b.y > GameConstants.killBottom) {
    b.dead = true;
    b.cause = DeathCause.fall;
    return;
  }
}
