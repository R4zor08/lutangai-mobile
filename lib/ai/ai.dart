import 'dart:math' as math;

import '../config/game_constants.dart';
import '../maps/level.dart';
import '../models/enums.dart';
import '../physics/physics.dart';
import '../utilities/rng.dart';
import 'ai_profiles.dart';

enum AIState {
  ready,
  running,
  detecting,
  evaluating,
  switching,
  falling,
  recovering,
  eliminated,
  respawning,
  finished,
}

class ThinkBudget {
  ThinkBudget(this.left);
  int left;
}

class Brain {
  Brain({
    required this.profile,
    required this.base,
    required this.rng,
    required this.thinkTimer,
  });

  AIProfile profile;
  final AIProfile base;
  final DeterministicRng rng;
  AIState state = AIState.ready;
  double thinkTimer;
  double? pendingAt;
  int stuck = 0;
  bool deferred = false;
  bool wanted = false;
}

Brain createBrain(Difficulty difficulty, int seed) {
  final rng = DeterministicRng(seed);
  final profile = AIProfiles.profiles[difficulty]!;
  return Brain(
    profile: profile,
    base: profile,
    rng: rng,
    thinkTimer: rng.next() * profile.think,
  );
}

int _rolloutCost = 0;

/// Exposes the last rollout's simulated step cost for profiling/budget tests.
int get lastRolloutCost => _rolloutCost;

// Pre-allocated scratch pools per recursion depth so 7 Expert AI bots + 1 player
// run full 6,000-step/tick rollout budgets with zero heap churn per frame.
const int _maxPoolDepth = 4;
const int _maxPoolSamples = 16;

final List<BodyState> _workBodies = List<BodyState>.generate(
  _maxPoolDepth + 1,
  (_) => BodyState(x: 0, y: 0),
  growable: false,
);

final List<BodyState> _subWorkBodies = List<BodyState>.generate(
  _maxPoolDepth + 1,
  (_) => BodyState(x: 0, y: 0),
  growable: false,
);

final List<List<BodyState>> _snapBodies = List<List<BodyState>>.generate(
  _maxPoolDepth + 1,
  (_) => List<BodyState>.generate(
    _maxPoolSamples,
    (_) => BodyState(x: 0, y: 0),
    growable: false,
  ),
  growable: false,
);

final List<List<int>> _snapKs = List<List<int>>.generate(
  _maxPoolDepth + 1,
  (_) => List<int>.filled(_maxPoolSamples, 0, growable: false),
  growable: false,
);

final BodyState _flipProbe = BodyState(x: 0, y: 0);

void _copyBody(BodyState src, BodyState dst) {
  dst.x = src.x;
  dst.y = src.y;
  dst.vy = src.vy;
  dst.g = src.g;
  dst.grounded = src.grounded;
  dst.airSwitch = src.airSwitch;
  dst.blocked = src.blocked;
  dst.blockedTime = src.blockedTime;
  dst.dead = src.dead;
  dst.cause = src.cause;
  dst.landed = src.landed;
  dst.zoneX = src.zoneX;
  dst.zoned = src.zoned;
}

/// Simulates a body forward with real physics (`stepBody`). Returns seconds survived;
/// full survival returns `horizon + 1`.
double rollout(
  Level level,
  BodyState b0,
  double t0,
  double horizon,
  int depth,
  int samples, [
  double mult = 1.0,
]) {
  final usePool =
      depth >= 0 && depth <= _maxPoolDepth && samples <= _maxPoolSamples;
  final BodyState b;
  if (usePool) {
    b = _workBodies[depth];
    _copyBody(b0, b);
  } else {
    b = cloneBody(b0);
  }

  final steps = math.max(1, (horizon / GameConstants.dt).floor());
  final every = math.max(2, (steps / (samples + 1)).floor());

  var snapCount = 0;
  List<({BodyState b, int k})>? fallbackSnaps;
  if (!usePool && depth > 0) {
    fallbackSnaps = <({BodyState b, int k})>[];
  }

  var cachedIdx = -999999;
  Geo? cachedGeo;

  var k = 0;
  for (; k < steps; k++) {
    if (depth > 0 && k > 0 && k % every == 0 && canSwitch(b)) {
      if (usePool) {
        if (snapCount < _maxPoolSamples) {
          _copyBody(b, _snapBodies[depth][snapCount]);
          _snapKs[depth][snapCount] = k;
          snapCount++;
        }
      } else {
        fallbackSnaps!.add((b: cloneBody(b), k: k));
      }
    }
    final idx = (b.x / GameConstants.chunkW).floor();
    if (idx != cachedIdx) {
      cachedIdx = idx;
      cachedGeo = geoAt(level, b.x);
    }
    stepBody(
      b,
      cachedGeo!,
      t0 + k * GameConstants.dt,
      speedAt(level, b.x) * mult,
    );
    _rolloutCost++;
    if (b.dead || b.blocked) break;
  }

  if (!b.dead && !b.blocked) return horizon + 1;
  var best = k * GameConstants.dt + (b.blocked && !b.dead ? 0.12 : 0.0);

  if (usePool) {
    final sw = _subWorkBodies[depth];
    final poolSnaps = _snapBodies[depth];
    final poolKs = _snapKs[depth];
    for (var i = 0; i < snapCount; i++) {
      _copyBody(poolSnaps[i], sw);
      doSwitch(sw);
      final sk = poolKs[i];
      final rest = horizon - sk * GameConstants.dt;
      final sub = rollout(
        level,
        sw,
        t0 + sk * GameConstants.dt,
        rest,
        depth - 1,
        samples,
        mult,
      );
      final total = sub >= rest + 1 ? horizon + 1 : sk * GameConstants.dt + sub;
      if (total > best) best = total;
      if (best >= horizon + 1) break;
    }
  } else if (fallbackSnaps != null) {
    for (final s in fallbackSnaps) {
      final sw = cloneBody(s.b);
      doSwitch(sw);
      final rest = horizon - s.k * GameConstants.dt;
      final sub = rollout(
        level,
        sw,
        t0 + s.k * GameConstants.dt,
        rest,
        depth - 1,
        samples,
        mult,
      );
      final total = sub >= rest + 1
          ? horizon + 1
          : s.k * GameConstants.dt + sub;
      if (total > best) best = total;
      if (best >= horizon + 1) break;
    }
  }

  return best;
}

/// Returns true when the AI switches gravity on this physics step.
bool updateBrain(
  Brain brain,
  BodyState body,
  Level level,
  double t, [
  double mult = 1.0,
  ThinkBudget? budget,
]) {
  final p = brain.profile;
  if (body.dead) {
    brain.state = AIState.recovering;
    brain.pendingAt = null;
    return false;
  }
  if (brain.pendingAt != null && t >= brain.pendingAt!) {
    brain.pendingAt = null;
    if (canSwitch(body)) {
      if (!brain.wanted &&
          brain.rng.chance(p.confirm) &&
          !_stillWorthIt(brain, body, level, t, mult)) {
        brain.state = body.grounded ? AIState.running : AIState.falling;
        brain.thinkTimer = 0;
        if (budget != null) budget.left -= _rolloutCost;
        return false;
      }
      brain.wanted = false;
      doSwitch(body);
      brain.state = AIState.switching;
      return true;
    }
  }
  brain.thinkTimer -= GameConstants.dt;
  if (brain.thinkTimer > 0 || brain.pendingAt != null) return false;
  if (budget != null && budget.left <= 0 && !brain.deferred) {
    brain.deferred = true;
    brain.thinkTimer = 0;
    return false;
  }
  brain.deferred = false;
  brain.thinkTimer = p.think * (0.8 + brain.rng.next() * 0.4);
  brain.state = body.grounded ? AIState.detecting : AIState.falling;
  if (!canSwitch(body)) return false;
  _rolloutCost = 0;
  final decision = _decide(brain, body, level, t, mult);
  if (budget != null) budget.left -= _rolloutCost;
  return decision;
}

bool _stillWorthIt(
  Brain brain,
  BodyState body,
  Level level,
  double t,
  double mult,
) {
  final p = brain.profile;
  final horizon = p.horizon * math.min(1.25, math.max(1.0, mult));
  _rolloutCost = 0;
  _copyBody(body, _flipProbe);
  doSwitch(_flipProbe);
  final flip = rollout(level, _flipProbe, t, horizon, p.depth, p.samples, mult);
  if (flip >= horizon + 1) return true;
  final stay = rollout(level, body, t, horizon, p.depth, p.samples, mult);
  return flip >= stay;
}

bool _decide(Brain brain, BodyState body, Level level, double t, double mult) {
  final p = brain.profile;
  final horizon = p.horizon * math.min(1.25, math.max(1.0, mult));
  final full = horizon + 1;
  final passive = rollout(level, body, t, horizon, 0, 0, mult);
  if (passive >= full) {
    brain.state = body.grounded ? AIState.running : AIState.falling;
    if (body.grounded && brain.rng.chance(p.wrongPerSec * p.think)) {
      _schedule(brain, t);
      brain.wanted = true;
    }
    return false;
  }
  brain.state = AIState.evaluating;
  _copyBody(body, _flipProbe);
  doSwitch(_flipProbe);
  final flip = rollout(level, _flipProbe, t, horizon, p.depth, p.samples, mult);
  var wantSwitch = flip >= full;
  if (!wantSwitch) {
    final stay = p.depth > 0
        ? rollout(level, body, t, horizon, p.depth, p.samples, mult)
        : passive;
    wantSwitch = flip > stay;
  }
  if (!wantSwitch) return false;
  brain.wanted = false;
  final urgent = p.miss <= 0.03 && passive < p.reactionMax * 1.5;
  if (!urgent && brain.rng.chance(p.miss)) {
    brain.thinkTimer += p.reactionMax;
    return false;
  }
  _schedule(brain, t, level: level, x: body.x, urgent: urgent);
  return false;
}

void _schedule(
  Brain brain,
  double t, {
  Level? level,
  double x = 0,
  bool urgent = false,
}) {
  var a = brain.profile.reactionMin;
  var b = brain.profile.reactionMax;
  if (level != null && level.endless) {
    final k = (level.speedBase / speedAt(level, x)).clamp(0.55, 1.0);
    a *= k;
    b *= k;
  }
  if (urgent) b = a + (b - a) * 0.4;
  brain.pendingAt = t + a + brain.rng.next() * (b - a);
}
