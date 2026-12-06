import 'dart:math' as math;

/// 32-bit unsigned multiplication matching JS `Math.imul(...) >>> 0`
/// safely across both 64-bit Dart VM and 53-bit double JS/Web runtimes.
int imul32(int a, int b) {
  final ua = a & 0xFFFFFFFF;
  final ub = b & 0xFFFFFFFF;
  final aHi = (ua >>> 16) & 0xFFFF;
  final aLo = ua & 0xFFFF;
  final bHi = (ub >>> 16) & 0xFFFF;
  final bLo = ub & 0xFFFF;
  return (((aLo * bLo) + (((aHi * bLo + aLo * bHi) & 0xFFFF) << 16)) &
          0xFFFFFFFF) >>>
      0;
}

/// JS-faithful `Math.round(v)` (ties round towards +Infinity).
int jsRound(double v) => (v + 0.5).floor();

/// Deterministic Mulberry32 PRNG matching `src/shared/game/rng.ts`.
class DeterministicRng {
  DeterministicRng(int seed) : _state = (seed & 0xFFFFFFFF) >>> 0;

  int _state;

  double next() {
    _state = ((_state + 0x6D2B79F5) & 0xFFFFFFFF) >>> 0;
    var t = _state;
    t = imul32(t ^ (t >>> 15), t | 1);
    t = ((t ^ (t + imul32(t ^ (t >>> 7), t | 61))) & 0xFFFFFFFF) >>> 0;
    final out = ((t ^ (t >>> 14)) & 0xFFFFFFFF) >>> 0;
    return out / 4294967296.0;
  }

  int nextInt(int min, int max) => min + (next() * (max - min + 1)).floor();

  T pick<T>(List<T> items) => items[(next() * items.length).floor()];

  bool chance(double probability) => next() < probability;

  double range(double min, double max) => min + next() * (max - min);
}

/// FNV-1a 32-bit seed hashing matching `hashSeed(...parts)` in `src/shared/game/rng.ts`.
int hashSeed(List<Object> parts) {
  var h = 2166136261;
  final s = parts.join('|');
  for (var i = 0; i < s.length; i++) {
    h ^= s.codeUnitAt(i);
    h = imul32(h, 16777619);
  }
  return (h & 0xFFFFFFFF) >>> 0;
}

/// Generates a non-zero 32-bit unsigned seed for a new match that never
/// repeats [lastSeed], matching `newMatchSeed()` in `src/shared/game/rng.ts`.
int generateMatchSeed({int? lastSeed, math.Random? random}) {
  late final math.Random rng;
  if (random != null) {
    rng = random;
  } else {
    try {
      rng = math.Random.secure();
    } catch (_) {
      rng = math.Random();
    }
  }
  var seed = 0;
  var guard = 0;
  do {
    final hi = rng.nextInt(0x10000);
    final lo = rng.nextInt(0x10000);
    final raw = (((hi << 16) | lo) & 0xFFFFFFFF) >>> 0;
    seed = raw == 0 ? 1 : raw;
    guard++;
  } while (lastSeed != null && seed == lastSeed && guard < 16);
  if (lastSeed != null && seed == lastSeed) {
    seed = ((seed ^ 0x9E3779B9) & 0xFFFFFFFF) >>> 0;
    if (seed == 0) seed = 1;
  }
  return seed;
}
