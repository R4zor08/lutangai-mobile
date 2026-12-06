import 'dart:math' as math;

import '../config/game_constants.dart';
import '../models/enums.dart';
import '../models/map_model.dart';
import '../physics/physics.dart';
import '../utilities/rng.dart';
import '../utilities/tutorial_lessons.dart';
import 'map_catalog.dart';

enum ChunkKind { start, track, finish, runout, safe }

class PadDef {
  const PadDef({
    required this.x,
    required this.w,
    required this.y,
    required this.g,
  });

  final double x;
  final double w;
  final double y;
  final int g;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'w': w,
    'y': y,
    'g': g,
  };

  factory PadDef.fromJson(Map<String, dynamic> json) => PadDef(
    x: (json['x'] as num).toDouble(),
    w: (json['w'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    g: json['g'] as int,
  );
}

class OrbDef {
  const OrbDef({required this.x, required this.y, required this.g});

  final double x;
  final double y;
  final int g;

  Map<String, dynamic> toJson() => <String, dynamic>{'x': x, 'y': y, 'g': g};

  factory OrbDef.fromJson(Map<String, dynamic> json) => OrbDef(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    g: json['g'] as int,
  );
}

class LevelHint {
  const LevelHint({
    required this.x0,
    required this.x1,
    required this.title,
    required this.text,
  });

  final double x0;
  final double x1;
  final String title;
  final String text;
}

class Chunk {
  Chunk({
    required this.index,
    required this.x,
    required this.kind,
    required this.solids,
    required this.spikes,
    required this.movers,
    required this.floaters,
    required this.zones,
    required this.pads,
    required this.orbs,
    this.peak = false,
    this.validated = false,
  });

  final int index;
  final double x;
  final ChunkKind kind;
  final List<Rect2D> solids;
  final List<SpikeDef> spikes;
  final List<MoverDef> movers;
  final List<Rect2D> floaters;
  final List<Rect2D> zones;
  final List<PadDef> pads;
  List<OrbDef> orbs;
  final bool peak;
  bool validated;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'index': index,
    'x': x,
    'kind': kind.name,
    'solids': solids.map((s) => s.toJson()).toList(growable: false),
    'spikes': spikes.map((s) => s.toJson()).toList(growable: false),
    'movers': movers.map((m) => m.toJson()).toList(growable: false),
    'floaters': floaters.map((f) => f.toJson()).toList(growable: false),
    'zones': zones.map((z) => z.toJson()).toList(growable: false),
    'pads': pads.map((p) => p.toJson()).toList(growable: false),
    'orbs': orbs.map((o) => o.toJson()).toList(growable: false),
    'peak': peak,
    'validated': validated,
  };

  factory Chunk.fromJson(Map<String, dynamic> json) {
    final solids = ((json['solids'] as List<dynamic>?) ?? const <dynamic>[])
        .map((e) => Rect2D.fromJson(e as Map<String, dynamic>))
        .toList();
    final rawFloaters =
        ((json['floaters'] as List<dynamic>?) ?? const <dynamic>[])
            .map((e) => Rect2D.fromJson(e as Map<String, dynamic>))
            .toList();
    // Preserve object identity between `floaters` and `solids` for hazard rendering.
    final floaters = <Rect2D>[];
    for (final f in rawFloaters) {
      final match = solids
          .where((s) => s.x == f.x && s.y == f.y && s.w == f.w && s.h == f.h)
          .firstOrNull;
      if (match != null) {
        floaters.add(match);
      } else {
        solids.add(f);
        floaters.add(f);
      }
    }
    return Chunk(
      index: json['index'] as int,
      x: (json['x'] as num).toDouble(),
      kind: ChunkKind.values.byName(json['kind'] as String),
      solids: solids,
      spikes: ((json['spikes'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => SpikeDef.fromJson(e as Map<String, dynamic>))
          .toList(),
      movers: ((json['movers'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => MoverDef.fromJson(e as Map<String, dynamic>))
          .toList(),
      floaters: floaters,
      zones: ((json['zones'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => Rect2D.fromJson(e as Map<String, dynamic>))
          .toList(),
      pads: ((json['pads'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => PadDef.fromJson(e as Map<String, dynamic>))
          .toList(),
      orbs: ((json['orbs'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => OrbDef.fromJson(e as Map<String, dynamic>))
          .toList(),
      peak: json['peak'] as bool? ?? false,
      validated: json['validated'] as bool? ?? true,
    );
  }
}

/// Speed multiplier timing-sensitive chunks are also proved at (Sprint top speed).
const double sprintCheck = 1.4;
const double peakBonus = 0.25;

/// Section index of tutorial lesson `k`.
int lessonForChunk(int i) {
  var n = 1;
  for (var k = 0; k < TutorialLessons.all.length; k++) {
    n += TutorialLessons.all[k].sections.length;
    if (i < n) return k;
  }
  return TutorialLessons.all.length - 1;
}

/// Tutorial lesson index at world position `x`, or `-1` outside tutorial.
int lessonAt(Level level, double x) {
  if (level.forced == null) return -1;
  final idx = math.max(
    1,
    ((x + GameConstants.chunkW * 0.15) / GameConstants.chunkW).floor(),
  );
  return lessonForChunk(idx);
}

class LevelOptions {
  const LevelOptions({
    required this.map,
    required this.seed,
    this.lengthScale = 1.0,
    this.speedScale = 1.0,
    this.tutorial = false,
    this.track = TrackLevel.normal,
  });

  final MapDef map;
  final int seed;
  final double lengthScale;
  final double speedScale;
  final bool tutorial;
  final TrackLevel track;
}

class Level {
  Level({
    required this.map,
    required this.seed,
    required this.endless,
    required this.speedBase,
    required this.speedGain,
    required this.speedMax,
    required this.rng,
    required this.track,
    required this.mood,
    this.forced,
  });

  final MapDef map;
  final int seed;
  final List<Chunk?> chunks = <Chunk?>[];
  final bool endless;
  double? finishX;
  final double speedBase;
  final double speedGain;
  final double speedMax;
  final List<double> checkpoints = <double>[];
  final List<LevelHint> hints = <LevelHint>[];
  int genIndex = 0;
  final DeterministicRng rng;
  final List<List<FeatureKind>>? forced;
  final TrackLevel track;
  final Map<FeatureKind, double> mood;
  int recycledTo = 0;

  /// Cumulative world X removed by [compactEndlessOrigin]. Kept so speed and
  /// distance scoring stay continuous across multi-hour Endless sessions.
  double worldShiftX = 0.0;

  /// Absolute chunk-index base preserved across origin compaction so difficulty
  /// curves continue escalating instead of resetting.
  int worldChunkOffset = 0;

  /// Bumped on each successful [compactEndlessOrigin] so render caches invalidate.
  int originEpoch = 0;

  Iterator<bool?>? _building;
  final Map<int, Geo> _geoCache = <int, Geo>{};

  int get cachedGeoCount => _geoCache.length;

  void clearGeoCache([int? chunkIndex]) {
    if (chunkIndex == null) {
      _geoCache.clear();
      return;
    }
    _geoCache.remove(chunkIndex - 1);
    _geoCache.remove(chunkIndex);
    _geoCache.remove(chunkIndex + 1);
  }

  Chunk? chunkAt(int index) =>
      (index >= 0 && index < chunks.length) ? chunks[index] : null;

  double difficultyAt(int i) => tierDifficulty(map, i + worldChunkOffset);
}

/// Host-authoritative map geometry payload for matches where deterministic
/// cross-device generation cannot be assumed or a host streams chunks directly.
class AuthoritativeLevelGeometry {
  const AuthoritativeLevelGeometry({
    required this.genVersion,
    required this.mapId,
    required this.seed,
    required this.track,
    required this.endless,
    required this.speedBase,
    required this.speedGain,
    required this.speedMax,
    required this.finishX,
    required this.checkpoints,
    required this.chunks,
  });

  final String genVersion;
  final String mapId;
  final int seed;
  final TrackLevel track;
  final bool endless;
  final double speedBase;
  final double speedGain;
  final double speedMax;
  final double? finishX;
  final List<double> checkpoints;
  final List<Chunk> chunks;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'genVersion': genVersion,
    'mapId': mapId,
    'seed': seed,
    'track': track.name,
    'endless': endless,
    'speedBase': speedBase,
    'speedGain': speedGain,
    'speedMax': speedMax,
    'finishX': finishX,
    'checkpoints': checkpoints,
    'chunks': chunks.map((c) => c.toJson()).toList(growable: false),
  };

  factory AuthoritativeLevelGeometry.fromJson(Map<String, dynamic> json) =>
      AuthoritativeLevelGeometry(
        genVersion: json['genVersion'] as String? ?? GameConstants.genVersion,
        mapId: json['mapId'] as String,
        seed: json['seed'] as int,
        track: TrackLevel.values.byName(json['track'] as String? ?? 'normal'),
        endless: json['endless'] as bool? ?? false,
        speedBase: (json['speedBase'] as num).toDouble(),
        speedGain: (json['speedGain'] as num).toDouble(),
        speedMax: (json['speedMax'] as num).toDouble(),
        finishX: (json['finishX'] as num?)?.toDouble(),
        checkpoints:
            ((json['checkpoints'] as List<dynamic>?) ?? const <dynamic>[])
                .map((e) => (e as num).toDouble())
                .toList(growable: false),
        chunks: ((json['chunks'] as List<dynamic>?) ?? const <dynamic>[])
            .map((e) => Chunk.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

AuthoritativeLevelGeometry exportAuthoritativeGeometry(
  Level level, {
  int fromIndex = 0,
}) {
  final chunks = <Chunk>[];
  for (var i = math.max(0, fromIndex); i < level.chunks.length; i++) {
    final c = level.chunks[i];
    if (c != null) chunks.add(c);
  }
  return AuthoritativeLevelGeometry(
    genVersion: GameConstants.genVersion,
    mapId: level.map.id,
    seed: level.seed,
    track: level.track,
    endless: level.endless,
    speedBase: level.speedBase,
    speedGain: level.speedGain,
    speedMax: level.speedMax,
    finishX: level.finishX,
    checkpoints: List<double>.from(level.checkpoints),
    chunks: chunks,
  );
}

Level createAuthoritativeLevel(
  AuthoritativeLevelGeometry geometry, {
  MapDef? mapOverride,
}) {
  final map = mapOverride ?? MapCatalog.byId(geometry.mapId);
  final level = Level(
    map: map,
    seed: geometry.seed,
    endless: geometry.endless,
    speedBase: geometry.speedBase,
    speedGain: geometry.speedGain,
    speedMax: geometry.speedMax,
    rng: DeterministicRng(
      hashSeed(<Object>[
        geometry.seed,
        map.id,
        geometry.track.name,
        geometry.genVersion,
      ]),
    ),
    track: geometry.track,
    mood: const <FeatureKind, double>{},
  );
  applyAuthoritativeGeometry(level, geometry);
  return level;
}

void applyAuthoritativeGeometry(
  Level level,
  AuthoritativeLevelGeometry geometry,
) {
  level.finishX = geometry.finishX ?? level.finishX;
  for (final chunk in geometry.chunks) {
    while (level.chunks.length <= chunk.index) {
      level.chunks.add(null);
    }
    level.chunks[chunk.index] = chunk;
    level.clearGeoCache(chunk.index);
    if (chunk.index + 1 > level.genIndex) {
      level.genIndex = chunk.index + 1;
    }
  }
  for (final cp in geometry.checkpoints) {
    if (!level.checkpoints.contains(cp)) {
      level.checkpoints.add(cp);
    }
  }
  level.checkpoints.sort();
}

const List<FeatureKind> _allKinds = FeatureKind.values;

FeatureKind _mirror(FeatureKind k) {
  switch (k) {
    case FeatureKind.floorGap:
      return FeatureKind.ceilGap;
    case FeatureKind.ceilGap:
      return FeatureKind.floorGap;
    case FeatureKind.floorSpikes:
      return FeatureKind.ceilSpikes;
    case FeatureKind.ceilSpikes:
      return FeatureKind.floorSpikes;
    case FeatureKind.floorStep:
      return FeatureKind.ceilStep;
    case FeatureKind.ceilStep:
      return FeatureKind.floorStep;
    case FeatureKind.pillar:
      return FeatureKind.hang;
    case FeatureKind.hang:
      return FeatureKind.pillar;
    default:
      return k;
  }
}

double speedAt(Level level, double x) =>
    math.min(
      level.speedMax,
      level.speedBase + level.speedGain * (x + level.worldShiftX),
    );

Geo geoAt(Level level, double x) {
  final idx = math.max(0, (x / GameConstants.chunkW).floor());
  final hit = level._geoCache[idx];
  if (hit != null) return hit;

  final solids = <Rect2D>[];
  final spikes = <SpikeDef>[];
  final movers = <MoverDef>[];
  final zones = <Rect2D>[];
  for (var i = idx - 1; i <= idx + 1; i++) {
    final c = level.chunkAt(i);
    if (c == null) continue;
    solids.addAll(c.solids);
    spikes.addAll(c.spikes);
    movers.addAll(c.movers);
    zones.addAll(c.zones);
  }
  final geo = Geo(solids: solids, spikes: spikes, movers: movers, zones: zones);
  final cur = level.chunkAt(idx);
  if (cur != null &&
      (level.chunkAt(idx + 1) != null || cur.kind == ChunkKind.runout)) {
    level._geoCache[idx] = geo;
  }
  return geo;
}

class _Col {
  _Col({this.f, this.c, this.fs = false, this.cs = false});
  double? f;
  double? c;
  bool fs;
  bool cs;
}

class _Floater {
  _Floater({
    required this.c0,
    required this.c1,
    required this.y,
    required this.h,
    required this.spikesTop,
    required this.spikesBottom,
  });
  final int c0;
  final int c1;
  final double y;
  final double h;
  final bool spikesTop;
  final bool spikesBottom;
}

class _MoverColDef {
  _MoverColDef({
    required this.c0,
    required this.c1,
    required this.baseY,
    required this.amp,
    required this.period,
    required this.phase,
  });
  final int c0;
  final int c1;
  final double baseY;
  final int amp;
  final double period;
  final double phase;
}

class _PopDef {
  _PopDef({
    required this.c0,
    required this.c1,
    required this.isFloor,
    required this.period,
    required this.phase,
    required this.onRatio,
  });
  final int c0;
  final int c1;
  final bool isFloor;
  final double period;
  final double phase;
  final double onRatio;
}

class _BuiltCols {
  _BuiltCols({
    required this.cols,
    required this.floaters,
    required this.movers,
    required this.zoneCols,
    required this.pops,
    required this.blocked,
  });
  final List<_Col> cols;
  final List<_Floater> floaters;
  final List<_MoverColDef> movers;
  final List<int> zoneCols;
  final List<_PopDef> pops;
  final Set<int> blocked;
}

List<_Col> _openCols() => List<_Col>.generate(
  GameConstants.cols,
  (_) => _Col(f: GameConstants.floorY, c: GameConstants.ceilY),
);

FeatureKind _weightedPick(
  DeterministicRng rng,
  Map<FeatureKind, double> weights,
) {
  final entries = weights.entries.where((e) => e.value > 0).toList();
  var total = 0.0;
  for (final e in entries) {
    total += e.value;
  }
  var r = rng.next() * total;
  for (final e in entries) {
    r -= e.value;
    if (r <= 0) return e.key;
  }
  return entries.first.key;
}

_BuiltCols _buildChunkCols(
  DeterministicRng rng,
  GenParams gen,
  double d, {
  List<FeatureKind>? forced,
  ComboSet? combos,
}) {
  final cols = _openCols();
  final floaters = <_Floater>[];
  final movers = <_MoverColDef>[];
  final pops = <_PopDef>[];
  final zoneCols = <int>[];
  final blocked = <int>{};
  final queue = <FeatureKind>[];
  FeatureKind? last;
  var curF = GameConstants.floorY;
  var curC = GameConstants.ceilY;
  const endCol = GameConstants.cols - 3;
  var i = 3;
  var fi = 0;
  final minRun = math.max(2, jsRound(gen.minRun - d * 1.5));

  void fill(
    int a,
    int b, {
    double? f,
    bool overrideF = false,
    double? c,
    bool overrideC = false,
    bool fs = false,
    bool cs = false,
  }) {
    final lim = math.min(b, endCol);
    for (var k = a; k < lim; k++) {
      cols[k] = _Col(
        f: overrideF ? f : curF,
        c: overrideC ? c : curC,
        fs: fs,
        cs: cs,
      );
    }
  }

  while (i < endCol) {
    final run = queue.isNotEmpty
        ? minRun
        : rng.nextInt(minRun, minRun + 2 + jsRound((1 - gen.density) * 3));
    fill(i, i + run);
    i += run;
    if (i >= endCol - 1) {
      fill(i, endCol);
      break;
    }
    if (forced != null && fi >= forced.length) {
      fill(i, endCol);
      break;
    }
    if (forced == null &&
        queue.isEmpty &&
        !rng.chance(0.35 + gen.density * 0.6 + d * 0.15)) {
      continue;
    }
    late FeatureKind kind;
    if (forced != null) {
      kind = forced[fi++];
    } else if (queue.isNotEmpty) {
      kind = queue.removeAt(0);
    } else if (combos != null &&
        combos.sets.isNotEmpty &&
        endCol - i > 14 &&
        rng.chance(combos.chance)) {
      final flip = rng.chance(0.5);
      final chosen = rng.pick(combos.sets);
      for (final k in chosen) {
        queue.add(flip ? _mirror(k) : k);
      }
      kind = queue.removeAt(0);
    } else {
      kind = _weightedPick(rng, gen.weights);
      if (kind == last) {
        kind = _weightedPick(rng, gen.weights);
      }
      if (rng.chance(0.3)) {
        final m = _mirror(kind);
        if ((gen.weights[m] ?? 0) > 0) kind = m;
      }
    }
    last = kind;
    final gw = math.min(
      endCol - i,
      rng.nextInt(gen.gapMin, gen.gapMax + jsRound(d)),
    );

    switch (kind) {
      case FeatureKind.floorGap:
        fill(i, i + gw, f: null, overrideF: true);
        i += gw;
        break;
      case FeatureKind.ceilGap:
        fill(i, i + gw, c: null, overrideC: true);
        i += gw;
        break;
      case FeatureKind.floorSpikes:
        final w = math.min(endCol - i, rng.nextInt(1, 2 + jsRound(d * 2)));
        fill(i, i + w, fs: true);
        i += w;
        break;
      case FeatureKind.ceilSpikes:
        final w = math.min(endCol - i, rng.nextInt(1, 2 + jsRound(d * 2)));
        fill(i, i + w, cs: true);
        i += w;
        break;
      case FeatureKind.floorStep:
        final opts = <double>[
          GameConstants.floorY,
          GameConstants.floorY - 32,
          GameConstants.floorY - 64,
        ].where((v) => v != curF && v - curC >= 136).toList();
        if (opts.isNotEmpty) curF = rng.pick(opts);
        break;
      case FeatureKind.ceilStep:
        final opts = <double>[
          GameConstants.ceilY,
          GameConstants.ceilY + 32,
          GameConstants.ceilY + 64,
        ].where((v) => v != curC && curF - v >= 136).toList();
        if (opts.isNotEmpty) curC = rng.pick(opts);
        break;
      case FeatureKind.pillar:
        final w = math.min(endCol - i, rng.nextInt(1, 2));
        fill(i, i + w, f: math.max(curC + 64, 192), overrideF: true);
        i += w;
        break;
      case FeatureKind.hang:
        final w = math.min(endCol - i, rng.nextInt(1, 2));
        fill(i, i + w, c: math.min(curF - 64, 168), overrideC: true);
        i += w;
        break;
      case FeatureKind.narrow:
        const lead = 3;
        final w = math.min(endCol - i - lead, rng.nextInt(3, 5));
        if (w < 2) break;
        final mid = rng.pick(const <double>[180, 192, 204]);
        fill(i, i + lead, f: mid + 36, overrideF: true);
        fill(
          i + lead,
          i + lead + w,
          f: mid + 36,
          overrideF: true,
          c: mid - 36,
          overrideC: true,
        );
        final sp = i + lead + rng.nextInt(1, math.max(1, w - 1));
        if (sp < endCol && d > 0.4) {
          if (rng.chance(0.5)) {
            cols[sp].fs = true;
          } else {
            cols[sp].cs = true;
          }
        }
        i += lead + w;
        break;
      case FeatureKind.island:
      case FeatureKind.spikedIsland:
        final w = math.min(endCol - i - 1, rng.nextInt(4, 6));
        if (w < 3) break;
        fill(i, i + w + 1, f: null, overrideF: true, c: null, overrideC: true);
        final y = rng.pick(const <double>[156, 168, 180]);
        final spiked =
            kind == FeatureKind.spikedIsland ||
            (d > 0.85 && rng.chance((d - 0.85) * 0.6));
        final top = spiked && rng.chance(0.5);
        floaters.add(
          _Floater(
            c0: i - 1,
            c1: i + w + 1,
            y: y,
            h: 24,
            spikesTop: spiked && top,
            spikesBottom: spiked && !top,
          ),
        );
        i += w + 1;
        break;
      case FeatureKind.mover:
        final w = math.min(endCol - i - 1, rng.nextInt(4, 6));
        if (w < 3) break;
        fill(i, i + w, f: null, overrideF: true, c: null, overrideC: true);
        final h = math.min(1.0, d);
        movers.add(
          _MoverColDef(
            c0: i,
            c1: i + w,
            baseY: rng.pick(const <double>[168, 180]),
            amp: rng.nextInt(28, 40 + jsRound(h * 16)),
            period: rng.range(2.4 - h * 0.5, 3.4 - h * 0.7),
            phase: rng.range(0, 3),
          ),
        );
        i += w;
        break;
      case FeatureKind.spikeWall:
        final w = math.min(endCol - i, rng.nextInt(2, 3));
        fill(i, i + w, fs: true, cs: true);
        i += w;
        break;
      case FeatureKind.flipZone:
        final w = math.min(endCol - i, 3);
        fill(i, i + w);
        for (var k = i; k < i + w; k++) {
          blocked.add(k);
        }
        zoneCols.add(i + 1);
        i += w;
        break;
      case FeatureKind.popSpikes:
        final w = math.min(endCol - i, rng.nextInt(2, 3));
        fill(i, i + w);
        for (var k = i; k < i + w; k++) {
          blocked.add(k);
        }
        final h = math.min(1.0, d);
        pops.add(
          _PopDef(
            c0: i,
            c1: i + w,
            isFloor: rng.chance(0.5),
            period: rng.range(1.3 - h * 0.2, 2.1 - h * 0.4),
            phase: rng.range(0, 2),
            onRatio: rng.range(0.4, 0.55 + h * 0.05),
          ),
        );
        i += w;
        break;
    }
  }

  for (var k = endCol; k < GameConstants.cols; k++) {
    cols[k] = _Col(f: GameConstants.floorY, c: GameConstants.ceilY);
  }
  return _BuiltCols(
    cols: cols,
    floaters: floaters,
    movers: movers,
    zoneCols: zoneCols,
    pops: pops,
    blocked: blocked,
  );
}

({
  List<Rect2D> solids,
  List<SpikeDef> spikes,
  List<MoverDef> movers,
  List<Rect2D> floaterRects,
})
_colsToGeometry(
  double x0,
  List<_Col> cols,
  List<_Floater> floaters,
  List<_MoverColDef> moverDefs, [
  List<_PopDef> pops = const <_PopDef>[],
]) {
  final solids = <Rect2D>[];
  final spikes = <SpikeDef>[];
  final floaterRects = <Rect2D>[];
  const deep = GameConstants.viewH + 64;
  const tile = GameConstants.tile;

  var a = 0;
  while (a < cols.length) {
    var b = a;
    while (b + 1 < cols.length && cols[b + 1].f == cols[a].f) {
      b++;
    }
    final f = cols[a].f;
    if (f != null) {
      solids.add(Rect2D(x0 + a * tile, f, (b - a + 1) * tile, deep - f));
    }
    a = b + 1;
  }
  a = 0;
  while (a < cols.length) {
    var b = a;
    while (b + 1 < cols.length && cols[b + 1].c == cols[a].c) {
      b++;
    }
    final c = cols[a].c;
    if (c != null) {
      solids.add(Rect2D(x0 + a * tile, -64, (b - a + 1) * tile, c + 64));
    }
    a = b + 1;
  }

  for (var k = 0; k < cols.length; k++) {
    final col = cols[k];
    if (col.fs && col.f != null) {
      spikes.add(
        SpikeDef(
          x: x0 + k * tile,
          y: col.f! - 10,
          w: tile,
          h: 10,
          dir: SpikeDir.up,
        ),
      );
    }
    if (col.cs && col.c != null) {
      spikes.add(
        SpikeDef(
          x: x0 + k * tile,
          y: col.c!,
          w: tile,
          h: 10,
          dir: SpikeDir.down,
        ),
      );
    }
  }

  for (final p in pops) {
    final col = cols[p.c0];
    final w = (p.c1 - p.c0) * tile;
    if (p.isFloor && col.f != null) {
      spikes.add(
        SpikeDef(
          x: x0 + p.c0 * tile,
          y: col.f! - 10,
          w: w,
          h: 10,
          dir: SpikeDir.up,
          period: p.period,
          phase: p.phase,
          onRatio: p.onRatio,
        ),
      );
    }
    if (!p.isFloor && col.c != null) {
      spikes.add(
        SpikeDef(
          x: x0 + p.c0 * tile,
          y: col.c!,
          w: w,
          h: 10,
          dir: SpikeDir.down,
          period: p.period,
          phase: p.phase,
          onRatio: p.onRatio,
        ),
      );
    }
  }

  for (final fl in floaters) {
    final r = Rect2D(x0 + fl.c0 * tile, fl.y, (fl.c1 - fl.c0) * tile, fl.h);
    solids.add(r);
    floaterRects.add(r);
    final sx = x0 + (fl.c0 + 2) * tile;
    final sw = math.max(tile, (fl.c1 - fl.c0 - 4) * tile);
    if (fl.spikesTop) {
      spikes.add(SpikeDef(x: sx, y: fl.y - 10, w: sw, h: 10, dir: SpikeDir.up));
    }
    if (fl.spikesBottom) {
      spikes.add(
        SpikeDef(x: sx, y: fl.y + fl.h, w: sw, h: 10, dir: SpikeDir.down),
      );
    }
  }

  final movers = moverDefs
      .map(
        (m) => MoverDef(
          x: x0 + m.c0 * tile,
          w: (m.c1 - m.c0) * tile,
          h: 20,
          baseY: m.baseY,
          amp: m.amp.toDouble(),
          period: m.period,
          phase: m.phase,
        ),
      )
      .toList();

  return (
    solids: solids,
    spikes: spikes,
    movers: movers,
    floaterRects: floaterRects,
  );
}

Chunk _openChunk(int index, ChunkKind kind) {
  final x = index * GameConstants.chunkW;
  final g = _colsToGeometry(
    x,
    _openCols(),
    const <_Floater>[],
    const <_MoverColDef>[],
  );
  return Chunk(
    index: index,
    x: x,
    kind: kind,
    solids: g.solids,
    spikes: g.spikes,
    movers: g.movers,
    floaters: g.floaterRects,
    zones: const <Rect2D>[],
    pads: const <PadDef>[],
    orbs: const <OrbDef>[],
    validated: true,
  );
}

List<Rect2D> _zoneRects(double x0, List<int> zoneCols) => zoneCols
    .map(
      (c) => Rect2D(
        x0 + c * GameConstants.tile + 8,
        -64,
        16,
        GameConstants.viewH + 128,
      ),
    )
    .toList();

List<PadDef> _placePads(
  DeterministicRng rng,
  double x0,
  List<_Col> cols,
  double chance, [
  Set<int> blocked = const <int>{},
]) {
  final pads = <PadDef>[];
  for (final g in const <int>[1, -1]) {
    var a = 3;
    while (a < cols.length - 4) {
      double? surf(int k) => g == 1 ? cols[k].f : cols[k].c;
      bool safe(int k) =>
          !blocked.contains(k) &&
          surf(k) != null &&
          !(g == 1 ? cols[k].fs : cols[k].cs) &&
          surf(k) == surf(a);
      if (!safe(a)) {
        a++;
        continue;
      }
      var b = a;
      while (b + 1 < cols.length - 3 && safe(b + 1)) {
        b++;
      }
      if (b - a + 1 >= 4 && rng.chance(chance)) {
        final y = surf(a)!;
        pads.add(
          PadDef(
            x: x0 + (a + 1) * GameConstants.tile,
            w: GameConstants.tile * 2,
            y: y,
            g: g,
          ),
        );
      }
      a = b + 1;
    }
  }
  return pads.length > 1 ? <PadDef>[rng.pick(pads)] : pads;
}

List<OrbDef> _placeOrbs(
  DeterministicRng rng,
  double x0,
  List<_Col> cols,
  List<PadDef> pads, {
  bool always = false,
  Set<int> blocked = const <int>{},
}) {
  if (!always && !rng.chance(0.5)) return <OrbDef>[];
  final spots = <OrbDef>[];
  for (final g in const <int>[1, -1]) {
    for (var a = 4; a < cols.length - 5; a++) {
      double? surf(int k) => g == 1 ? cols[k].f : cols[k].c;
      final ok = <int>[a - 1, a, a + 1].every(
        (k) =>
            !blocked.contains(k) &&
            surf(k) != null &&
            !(g == 1 ? cols[k].fs : cols[k].cs) &&
            surf(k) == surf(a),
      );
      if (!ok) continue;
      final cx = x0 + a * GameConstants.tile + GameConstants.tile / 2;
      if (pads.any(
        (p) =>
            p.g == g &&
            cx > p.x - GameConstants.tile &&
            cx < p.x + p.w + GameConstants.tile,
      )) {
        continue;
      }
      final s = surf(a)!;
      spots.add(OrbDef(x: cx, y: g == 1 ? s - 11 : s + 11, g: g));
    }
  }
  return spots.isNotEmpty ? <OrbDef>[rng.pick(spots)] : <OrbDef>[];
}

// ---------- validation (BFS over real physics) -------------------------------

bool _isTimed(List<MoverDef> movers, List<SpikeDef> spikes) =>
    movers.isNotEmpty || spikes.any((s) => s.period != null && s.period != 0);

List<double> arrivalTimes(
  List<MoverDef> movers,
  List<SpikeDef> spikes, [
  int n = 8,
]) {
  if (!_isTimed(movers, spikes)) return const <double>[0.0];
  var period = 0.0;
  for (final m in movers) {
    period = math.max(period, m.period);
  }
  for (final s in spikes) {
    if (s.period != null) period = math.max(period, s.period!);
  }
  return List<double>.generate(n, (k) => (k * period) / n);
}

class _BoolBox {
  bool value = false;
}

bool validateChunk(Chunk chunk, double speed) {
  final out = _BoolBox();
  for (final _ in _proveChunk(chunk, speed, out)) {}
  return out.value;
}

bool validateSeam(Chunk prev, Chunk next, double speed) {
  final out = _BoolBox();
  for (final _ in _proveSeam(prev, next, speed, out)) {}
  return out.value;
}

Iterable<void> _proveChunk(Chunk chunk, double speed, _BoolBox out) sync* {
  yield* _search0(chunk, speed, out);
  if (!out.value) return;
  if (_isTimed(chunk.movers, chunk.spikes)) {
    yield* _search0(chunk, speed * sprintCheck, out);
  }
}

Iterable<void> _proveSeam(
  Chunk prev,
  Chunk next,
  double speed,
  _BoolBox out,
) sync* {
  final pad = <Rect2D>[
    Rect2D(
      prev.x - GameConstants.chunkW,
      GameConstants.floorY,
      GameConstants.chunkW,
      128,
    ),
    Rect2D(
      prev.x - GameConstants.chunkW,
      -64,
      GameConstants.chunkW,
      GameConstants.ceilY + 64,
    ),
    Rect2D(
      next.x + GameConstants.chunkW,
      GameConstants.floorY,
      GameConstants.chunkW,
      128,
    ),
    Rect2D(
      next.x + GameConstants.chunkW,
      -64,
      GameConstants.chunkW,
      GameConstants.ceilY + 64,
    ),
  ];
  final geo = Geo(
    solids: <Rect2D>[...pad, ...prev.solids, ...next.solids],
    spikes: <SpikeDef>[...prev.spikes, ...next.spikes],
    movers: <MoverDef>[...prev.movers, ...next.movers],
    zones: <Rect2D>[...prev.zones, ...next.zones],
  );
  final times = arrivalTimes(geo.movers, geo.spikes, 3);
  final speeds = _isTimed(geo.movers, geo.spikes)
      ? <double>[speed, speed * sprintCheck]
      : <double>[speed];
  final goalX = next.x + GameConstants.chunkW * 0.5;
  for (final sp in speeds) {
    for (final t0 in times) {
      for (final g in const <int>[1, -1]) {
        final start = makeBody(
          prev.x - 24,
          g == 1
              ? GameConstants.floorY - GameConstants.runnerH
              : GameConstants.ceilY,
          g,
        );
        if (!_search(start, geo, t0, sp, goalX)) {
          out.value = false;
          return;
        }
        yield null;
      }
    }
  }
  out.value = true;
}

Iterable<void> _search0(Chunk chunk, double speed, _BoolBox out) sync* {
  final pad = <Rect2D>[
    Rect2D(
      chunk.x - GameConstants.chunkW,
      GameConstants.floorY,
      GameConstants.chunkW,
      128,
    ),
    Rect2D(
      chunk.x - GameConstants.chunkW,
      -64,
      GameConstants.chunkW,
      GameConstants.ceilY + 64,
    ),
    Rect2D(
      chunk.x + GameConstants.chunkW,
      GameConstants.floorY,
      GameConstants.chunkW,
      128,
    ),
    Rect2D(
      chunk.x + GameConstants.chunkW,
      -64,
      GameConstants.chunkW,
      GameConstants.ceilY + 64,
    ),
  ];
  final geo = Geo(
    solids: <Rect2D>[...pad, ...chunk.solids],
    spikes: chunk.spikes,
    movers: chunk.movers,
    zones: chunk.zones,
  );
  for (final t0 in arrivalTimes(chunk.movers, chunk.spikes)) {
    final starts = <BodyState>[
      makeBody(chunk.x - 24, GameConstants.floorY - GameConstants.runnerH, 1),
      makeBody(chunk.x - 24, GameConstants.ceilY, -1),
      makeBody(
        chunk.x + GameConstants.respawnDx,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      ),
    ];
    for (final start in starts) {
      if (!_search(start, geo, t0, speed, chunk.x + GameConstants.chunkW + 8)) {
        out.value = false;
        return;
      }
      yield null;
    }
  }
  out.value = true;
}

bool _search(BodyState start, Geo geo, double t0, double speed, double goalX) {
  var states = <BodyState>[start];
  var t = t0;
  const steps = 6;
  for (var iter = 0; iter < 200; iter++) {
    final next = <BodyState>[];
    final seen = <String>{};
    for (final s in states) {
      for (var a = 0; a < 2; a++) {
        if (a == 1 && !canSwitch(s)) continue;
        final c = cloneBody(s);
        if (a == 1) doSwitch(c);
        var ok = true;
        for (var k = 0; k < steps; k++) {
          stepBody(c, geo, t + k * GameConstants.dt, speed);
          if (c.dead || c.blocked) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
        if (c.x >= goalX &&
            c.y >= GameConstants.ceilY - 2 &&
            c.y + GameConstants.runnerH <= GameConstants.floorY + 2) {
          return true;
        }
        final key =
            '${jsRound(c.y)}|${jsRound(c.vy / 15)}|${c.g}|${c.airSwitch ? 1 : 0}|${c.grounded ? 1 : 0}';
        if (seen.add(key)) {
          next.add(c);
        }
      }
    }
    if (next.isEmpty) return false;
    states = next.length > 160 ? next.sublist(0, 160) : next;
    t += steps * GameConstants.dt;
  }
  return false;
}

// ---------- level assembly ---------------------------------------------------

Level createLevel(LevelOptions opts) {
  final map = opts.map;
  final seed = opts.seed;
  final track = opts.tutorial ? TrackLevel.normal : opts.track;
  final rng = DeterministicRng(
    hashSeed(<Object>[seed, map.id, track.name, GameConstants.genVersion]),
  );
  final trackTune = MapCatalog.tracks[track]!;
  final speedScale = opts.speedScale * trackTune.speed;
  final mood = <FeatureKind, double>{};
  for (final k in _allKinds) {
    mood[k] = rng.range(0.35, 1.9);
  }
  final forced = opts.tutorial
      ? <List<FeatureKind>>[
          <FeatureKind>[],
          for (final l in TutorialLessons.all) ...l.sections,
        ]
      : null;

  return Level(
    map: map,
    seed: seed,
    endless: map.endless,
    speedBase: map.speed * speedScale,
    speedGain: map.endless ? 0.0022 : 0.0,
    speedMax: map.endless
        ? jsRound(290 * speedScale).toDouble()
        : map.speed * speedScale,
    rng: rng,
    track: track,
    mood: mood,
    forced: forced,
  );
}

int totalChunks(Level level, [double lengthScale = 1.0]) {
  if (level.forced != null) return level.forced!.length;
  return math.max(6, jsRound(level.map.chunks * lengthScale));
}

bool generateNext(Level level, int total) {
  final it = level._building ?? _chunkSteps(level, total).iterator;
  level._building = null;
  while (it.moveNext()) {
    final v = it.current;
    if (v != null) return v;
  }
  return false;
}

bool generateFor(Level level, int total, double ms) {
  final sw = Stopwatch()..start();
  final limitUs = (ms * 1000).round();
  for (;;) {
    final it = level._building ??= _chunkSteps(level, total).iterator;
    bool? doneVal;
    while (it.moveNext()) {
      final v = it.current;
      if (v != null) {
        doneVal = v;
        break;
      }
      if (sw.elapsedMicroseconds >= limitUs) {
        return true;
      }
    }
    level._building = null;
    if (doneVal == false || doneVal == null) return false;
    if (sw.elapsedMicroseconds >= limitUs) return true;
  }
}

Iterable<bool?> _chunkSteps(Level level, int total) sync* {
  final i = level.genIndex;
  if (!level.endless && i >= total + 2) {
    yield false;
    return;
  }
  late Chunk chunk;
  if (i == 0) {
    chunk = _openChunk(0, ChunkKind.start);
  } else if (!level.endless && i == total) {
    chunk = _openChunk(i, ChunkKind.finish);
    level.finishX = chunk.x + GameConstants.finishLineOffset;
  } else if (!level.endless && i > total) {
    chunk = _openChunk(i, ChunkKind.runout);
  } else {
    final made = _ChunkBox();
    yield* _makeTrackChunk(level, i, made);
    chunk = made.chunk!;
  }
  final every = MapCatalog.tracks[level.track]!.cpEvery;
  if (i == 1 ||
      ((chunk.kind == ChunkKind.track || chunk.kind == ChunkKind.safe) &&
          (i - 1) % every == 0)) {
    level.checkpoints.add(chunk.x + GameConstants.respawnDx);
  }
  level.chunks.add(chunk);
  level.genIndex++;
  yield true;
}

class _ChunkBox {
  Chunk? chunk;
}

Iterable<bool?> _makeTrackChunk(Level level, int i, _ChunkBox out) sync* {
  final x = i * GameConstants.chunkW;
  final tune = MapCatalog.tracks[level.track]!;
  final lesson = level.forced != null
      ? TutorialLessons.all[lessonForChunk(i)]
      : null;
  final peak = level.forced == null && _peakAt(level.endless, i);
  final d =
      (level.difficultyAt(i) + tune.difficultyOffset + (peak ? peakBonus : 0.0))
          .clamp(0.0, 1.5);
  final speed = math.min(
    level.speedMax,
    level.speedBase + level.speedGain * (x + GameConstants.chunkW),
  );
  final forced = level.forced != null ? level.forced![i] : null;
  final gen = _genFor(level.map.gen, tune, level.mood, d);
  final chains = forced != null ? null : _combosFor(level, gen, d, peak);

  for (var attempt = 0; attempt < 14; attempt++) {
    final easing = attempt > 8 ? 0.5 : 1.0;
    final combos = attempt > 8 ? null : chains;
    final easedGen = GenParams(
      density: gen.density * easing,
      minRun: gen.minRun,
      gapMin: gen.gapMin,
      gapMax: gen.gapMax,
      weights: gen.weights,
    );
    final built = _buildChunkCols(
      level.rng,
      easedGen,
      d * easing,
      forced: forced,
      combos: combos,
    );
    final g = _colsToGeometry(
      x,
      built.cols,
      built.floaters,
      built.movers,
      built.pops,
    );
    final chunk = Chunk(
      index: i,
      x: x,
      kind: ChunkKind.track,
      solids: g.solids,
      spikes: g.spikes,
      movers: g.movers,
      floaters: g.floaterRects,
      zones: _zoneRects(x, built.zoneCols),
      pads: forced != null
          ? (lesson != null && lesson.pad
                ? _placePads(level.rng, x, built.cols, 1.0, built.blocked)
                : const <PadDef>[])
          : _placePads(level.rng, x, built.cols, tune.pads, built.blocked),
      orbs: const <OrbDef>[],
      peak: peak,
      validated: false,
    );

    final prev = level.chunkAt(i - 1);
    final chunkOk = _BoolBox();
    for (final _ in _proveChunk(chunk, speed, chunkOk)) {
      yield null;
    }
    if (chunkOk.value) {
      var seamOk = true;
      if (prev != null && prev.kind == ChunkKind.track) {
        final seamBox = _BoolBox();
        for (final _ in _proveSeam(prev, chunk, speed, seamBox)) {
          yield null;
        }
        seamOk = seamBox.value;
      }
      if (seamOk) {
        chunk.validated = true;
        if (forced == null || (lesson != null && lesson.orb)) {
          chunk.orbs = _placeOrbs(
            DeterministicRng(hashSeed(<Object>[level.seed, 'orb', i])),
            x,
            built.cols,
            chunk.pads,
            always: lesson?.orb ?? false,
            blocked: built.blocked,
          );
        }
        out.chunk = chunk;
        return;
      }
    }
  }
  out.chunk = _openChunk(i, ChunkKind.safe);
}

double tierDifficulty(MapDef map, int i) {
  final (from, to) = map.ramp;
  final t = map.endless
      ? math.min(1.0, i / 60.0)
      : math.min(1.0, i / math.max(1, map.chunks - 1));
  return from + (to - from) * (t * (0.6 + 0.4 * t));
}

bool _peakAt(bool endless, int i) {
  if (i < 3) return false;
  return i % (endless ? 4 : 5) == 0;
}

const Map<FeatureKind, double> _unlockAt = <FeatureKind, double>{
  FeatureKind.spikedIsland: 0.55,
  FeatureKind.mover: 0.45,
  FeatureKind.narrow: 0.4,
  FeatureKind.popSpikes: 0.7,
  FeatureKind.spikeWall: 1.0,
};

ComboSet _combosFor(Level level, GenParams gen, double d, bool peak) {
  final track = MapCatalog.combos[level.track]!;
  final map = level.map;
  bool allowed(FeatureKind k) =>
      (gen.weights[k] ?? 0) > 0 || (gen.weights[_mirror(k)] ?? 0) > 0;
  final sets = <List<FeatureKind>>[
    ...track.sets,
    ...map.combos,
  ].where((s) => s.every(allowed)).toList();
  final chance =
      math.max(track.chance, map.comboChance) * (0.6 + 0.6 * math.min(1.0, d)) +
      (peak ? 0.35 : 0.0);
  return ComboSet(chance: math.min(0.85, chance), sets: sets);
}

GenParams _genFor(
  GenParams base,
  TrackTuning tune,
  Map<FeatureKind, double> mood,
  double d,
) {
  var w = Map<FeatureKind, double>.from(base.weights);
  for (final entry in _unlockAt.entries) {
    final cur = w[entry.key];
    if (cur != null && cur != 0 && d < entry.value) {
      w.remove(entry.key);
    }
  }
  if (tune.only != null) {
    w = <FeatureKind, double>{
      for (final k in tune.only!) k: base.weights[k] ?? 1.0,
    };
  }
  if (tune.extra != null) {
    for (final entry in tune.extra!.entries) {
      w[entry.key] = math.max(w[entry.key] ?? 0.0, entry.value);
    }
  }
  for (final k in w.keys.toList()) {
    w[k] = (w[k] ?? 0.0) * (mood[k] ?? 1.0);
  }
  return GenParams(
    density: (base.density + tune.density).clamp(0.15, 0.98),
    minRun: math.max(
      2,
      base.minRun + (tune.density < 0 ? 1 : (tune.density > 0.2 ? -1 : 0)),
    ),
    gapMin: base.gapMin,
    gapMax: base.gapMax,
    weights: w,
  );
}

int recycleChunks(Level level, double keepFromX) {
  if (!level.endless) return 0;
  final upTo = math.min(
    level.chunks.length - 3,
    (keepFromX / GameConstants.chunkW).floor() - 1,
  );
  var freed = 0;
  for (var i = level.recycledTo; i < upTo; i++) {
    if (i >= 0 && i < level.chunks.length && level.chunks[i] != null) {
      level.chunks[i] = null;
      freed++;
    }
    level._geoCache.remove(i);
    level._geoCache.remove(i + 1);
  }
  if (upTo > level.recycledTo) level.recycledTo = upTo;
  final cut = upTo * GameConstants.chunkW;
  while (level.checkpoints.length > 1 && level.checkpoints[1] < cut) {
    level.checkpoints.removeAt(0);
  }
  return freed;
}

/// Minimum recycled chunks before [compactEndlessOrigin] rewrites world X.
const int endlessOriginCompactAfter = 48;

Chunk _shiftChunk(Chunk c, int indexDelta, double dx) {
  final solids = c.solids
      .map((s) => Rect2D(s.x - dx, s.y, s.w, s.h))
      .toList(growable: false);
  final floaters = <Rect2D>[];
  for (final f in c.floaters) {
    final match = solids
        .where(
          (s) =>
              s.x == f.x - dx && s.y == f.y && s.w == f.w && s.h == f.h,
        )
        .firstOrNull;
    if (match != null) {
      floaters.add(match);
    } else {
      final shifted = Rect2D(f.x - dx, f.y, f.w, f.h);
      floaters.add(shifted);
    }
  }
  return Chunk(
    index: c.index - indexDelta,
    x: c.x - dx,
    kind: c.kind,
    solids: solids,
    spikes: c.spikes
        .map(
          (s) => SpikeDef(
            x: s.x - dx,
            y: s.y,
            w: s.w,
            h: s.h,
            dir: s.dir,
            period: s.period,
            phase: s.phase,
            onRatio: s.onRatio,
          ),
        )
        .toList(growable: false),
    movers: c.movers
        .map(
          (m) => MoverDef(
            x: m.x - dx,
            w: m.w,
            h: m.h,
            baseY: m.baseY,
            amp: m.amp,
            period: m.period,
            phase: m.phase,
          ),
        )
        .toList(growable: false),
    floaters: floaters,
    zones: c.zones
        .map((z) => Rect2D(z.x - dx, z.y, z.w, z.h))
        .toList(growable: false),
    pads: c.pads
        .map((p) => PadDef(x: p.x - dx, w: p.w, y: p.y, g: p.g))
        .toList(growable: false),
    orbs: c.orbs
        .map((o) => OrbDef(x: o.x - dx, y: o.y, g: o.g))
        .toList(),
    peak: c.peak,
    validated: c.validated,
  );
}

/// Compacts recycled Endless prefix so live coordinates stay near the origin.
///
/// Returns the X delta subtracted from the world (0 when no compact happens).
/// Callers must shift bodies, camera, particles, and HUD distance by the same
/// amount. Offline Endless only — never during LAN multiplayer.
double compactEndlessOrigin(
  Level level, {
  int afterRecycled = endlessOriginCompactAfter,
}) {
  if (!level.endless) return 0;
  if (level.recycledTo < afterRecycled) return 0;
  final shift = level.recycledTo;
  if (shift <= 0) return 0;
  final dx = shift * GameConstants.chunkW;

  final kept = <Chunk?>[];
  for (var i = shift; i < level.chunks.length; i++) {
    final c = level.chunks[i];
    kept.add(c == null ? null : _shiftChunk(c, shift, dx));
  }
  level.chunks
    ..clear()
    ..addAll(kept);
  level.recycledTo = 0;
  level.genIndex = math.max(0, level.genIndex - shift);
  level.worldChunkOffset += shift;
  level.worldShiftX += dx;
  level.originEpoch += 1;
  level._building = null;
  level._geoCache.clear();

  for (var i = 0; i < level.checkpoints.length; i++) {
    level.checkpoints[i] -= dx;
  }
  while (level.checkpoints.length > 1 && level.checkpoints.first < -GameConstants.chunkW) {
    level.checkpoints.removeAt(0);
  }
  if (level.finishX != null) level.finishX = level.finishX! - dx;
  for (var i = 0; i < level.hints.length; i++) {
    final h = level.hints[i];
    level.hints[i] = LevelHint(
      x0: h.x0 - dx,
      x1: h.x1 - dx,
      title: h.title,
      text: h.text,
    );
  }
  return dx;
}

int liveChunks(Level level) {
  var n = 0;
  for (var i = level.recycledTo; i < level.chunks.length; i++) {
    if (level.chunks[i] != null) n++;
  }
  return n;
}
