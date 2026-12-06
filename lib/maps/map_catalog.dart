import 'package:flutter/material.dart';

import '../models/enums.dart';
import '../models/map_model.dart';

class TrackTuning {
  const TrackTuning({
    required this.label,
    required this.hint,
    required this.density,
    required this.difficultyOffset,
    required this.speed,
    required this.pads,
    required this.cpEvery,
    this.only,
    this.extra,
  });

  final String label;
  final String hint;
  final double density;
  final double difficultyOffset;
  final double speed;
  final double pads;
  final int cpEvery;
  final List<FeatureKind>? only;
  final Map<FeatureKind, double>? extra;
}

class ComboSet {
  const ComboSet({required this.chance, required this.sets});

  final double chance;
  final List<List<FeatureKind>> sets;
}

/// Official maps and track tuning ported from `src/shared/game/data.ts`.
abstract final class MapCatalog {
  static const List<MapDef> all = <MapDef>[
    MapDef(
      id: 'first-run',
      num: '01',
      name: 'FIRST RUN',
      difficultyLabel: 'Easy',
      chunks: 20,
      speed: 150,
      theme: MapTheme(
        style: MapStyle.concrete,
        bgFile: 'first-run.jpg',
        haze: Color.fromRGBO(214, 232, 250, 0.10),
        sky: Color(0xFF7FB6E8),
        far: Color(0xFF6C93BC),
        mid: Color(0xFF56789E),
        plat: Color(0xFFA3ACB7),
        platHi: Color(0xFFDCE2E8),
        platDark: Color(0xFF5B6470),
        seam: Color(0xFF848E9A),
      ),
      gen: GenParams(
        density: 0.42,
        minRun: 3,
        gapMin: 2,
        gapMax: 3,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 3,
          FeatureKind.ceilGap: 3,
          FeatureKind.floorSpikes: 1.5,
          FeatureKind.ceilSpikes: 1.2,
          FeatureKind.pillar: 0.9,
          FeatureKind.hang: 0.6,
        },
      ),
      ramp: (0.25, 0.7),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
        <FeatureKind>[FeatureKind.floorSpikes, FeatureKind.pillar],
        <FeatureKind>[FeatureKind.ceilSpikes, FeatureKind.floorGap],
      ],
      comboChance: 0.16,
      obstacles: <String>[
        'Floor gaps',
        'Ceiling gaps',
        'Low spikes',
        'Pillars',
      ],
      blurb:
          'Wide concrete runs and gentle gaps. Learn the rhythm of the switch.',
    ),
    MapDef(
      id: 'the-crossing',
      num: '02',
      name: 'THE CROSSING',
      difficultyLabel: 'Normal',
      chunks: 25,
      speed: 162,
      theme: MapTheme(
        style: MapStyle.rust,
        bgFile: 'crossing.jpg',
        haze: Color.fromRGBO(255, 214, 180, 0.08),
        sky: Color(0xFFF2B58A),
        far: Color(0xFFC98A6A),
        mid: Color(0xFF9A6450),
        plat: Color(0xFF8E5A3A),
        platHi: Color(0xFFCC8D5F),
        platDark: Color(0xFF4A2E20),
        seam: Color(0xFF6E432C),
      ),
      gen: GenParams(
        density: 0.58,
        minRun: 3,
        gapMin: 2,
        gapMax: 4,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 3,
          FeatureKind.ceilGap: 3,
          FeatureKind.floorSpikes: 1.5,
          FeatureKind.ceilSpikes: 1.5,
          FeatureKind.pillar: 1.2,
          FeatureKind.hang: 1.2,
          FeatureKind.island: 1.6,
          FeatureKind.spikedIsland: 0.4,
        },
      ),
      ramp: (0.4, 0.9),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.island, FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.pillar, FeatureKind.hang, FeatureKind.pillar],
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
          FeatureKind.floorGap,
        ],
        <FeatureKind>[FeatureKind.island, FeatureKind.ceilSpikes],
      ],
      comboChance: 0.22,
      obstacles: <String>[
        'Floating bridges',
        'Vertical barriers',
        'Hanging blocks',
        'Bridge chains',
      ],
      blurb: 'Rusted bridges over open drops. Alternate floor and ceiling to cross.',
    ),
    MapDef(
      id: 'split-passage',
      num: '03',
      name: 'SPLIT PASSAGE',
      difficultyLabel: 'Normal',
      chunks: 30,
      speed: 172,
      theme: MapTheme(
        style: MapStyle.stone,
        bgFile: 'split.jpg',
        haze: Color.fromRGBO(190, 214, 240, 0.10),
        sky: Color(0xFF7FA9D9),
        far: Color(0xFF5E7FA6),
        mid: Color(0xFF4A6488),
        plat: Color(0xFF62799A),
        platHi: Color(0xFFA6BCD4),
        platDark: Color(0xFF33435A),
        seam: Color(0xFF4D6280),
      ),
      gen: GenParams(
        density: 0.64,
        minRun: 3,
        gapMin: 2,
        gapMax: 4,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 2,
          FeatureKind.ceilGap: 2,
          FeatureKind.floorSpikes: 1.2,
          FeatureKind.ceilSpikes: 1.2,
          FeatureKind.floorStep: 1.4,
          FeatureKind.ceilStep: 1.4,
          FeatureKind.island: 2,
          FeatureKind.narrow: 1.6,
          FeatureKind.pillar: 1,
          FeatureKind.hang: 1,
          FeatureKind.spikedIsland: 0.6,
        },
      ),
      ramp: (0.5, 1.0),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorStep, FeatureKind.narrow],
        <FeatureKind>[
          FeatureKind.narrow,
          FeatureKind.ceilStep,
          FeatureKind.floorGap,
        ],
        <FeatureKind>[FeatureKind.island, FeatureKind.island],
        <FeatureKind>[FeatureKind.pillar, FeatureKind.narrow],
      ],
      comboChance: 0.26,
      obstacles: <String>[
        'Narrow passages',
        'Split levels',
        'Suspended platforms',
        'Funnel chains',
      ],
      blurb: 'Stacked levels and tight corridors. Frequent switches, more than one way through.',
    ),
    MapDef(
      id: 'broken-grounds',
      num: '04',
      name: 'BROKEN GROUNDS',
      difficultyLabel: 'Hard',
      chunks: 35,
      speed: 182,
      theme: MapTheme(
        style: MapStyle.ruins,
        bgFile: 'broken.jpg',
        haze: Color.fromRGBO(255, 220, 190, 0.08),
        sky: Color(0xFFE7B9A0),
        far: Color(0xFFB98A72),
        mid: Color(0xFF8E6A54),
        plat: Color(0xFFA07B54),
        platHi: Color(0xFFD6B486),
        platDark: Color(0xFF56402C),
        seam: Color(0xFF7E5F42),
      ),
      gen: GenParams(
        density: 0.74,
        minRun: 2,
        gapMin: 3,
        gapMax: 5,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 2.5,
          FeatureKind.ceilGap: 2.5,
          FeatureKind.floorSpikes: 1.5,
          FeatureKind.ceilSpikes: 1.5,
          FeatureKind.island: 1.6,
          FeatureKind.spikedIsland: 1.4,
          FeatureKind.mover: 1.8,
          FeatureKind.pillar: 1,
          FeatureKind.hang: 1,
          FeatureKind.floorStep: 0.8,
          FeatureKind.popSpikes: 0.8,
        },
      ),
      ramp: (0.65, 1.15),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.mover, FeatureKind.spikedIsland],
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.mover,
          FeatureKind.ceilGap,
        ],
        <FeatureKind>[FeatureKind.popSpikes, FeatureKind.floorGap],
        <FeatureKind>[
          FeatureKind.spikedIsland,
          FeatureKind.floorSpikes,
          FeatureKind.ceilSpikes,
        ],
      ],
      comboChance: 0.32,
      obstacles: <String>[
        'Moving platforms',
        'Spike rows',
        'Large gaps',
        'Pop-up spikes',
      ],
      blurb: 'Crumbling ruins with platforms that will not hold still.',
    ),
    MapDef(
      id: 'final-stretch',
      num: '05',
      name: 'FINAL STRETCH',
      difficultyLabel: 'Expert',
      chunks: 40,
      speed: 196,
      theme: MapTheme(
        style: MapStyle.steel,
        bgFile: 'final.jpg',
        haze: Color.fromRGBO(20, 28, 44, 0.10),
        sky: Color(0xFF18202D),
        far: Color(0xFF222C3C),
        mid: Color(0xFF2C384B),
        plat: Color(0xFF4D5664),
        platHi: Color(0xFF8792A2),
        platDark: Color(0xFF232831),
        seam: Color(0xFF3B424E),
      ),
      gen: GenParams(
        density: 0.86,
        minRun: 2,
        gapMin: 3,
        gapMax: 5,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 2,
          FeatureKind.ceilGap: 2,
          FeatureKind.floorSpikes: 1.6,
          FeatureKind.ceilSpikes: 1.6,
          FeatureKind.island: 1.4,
          FeatureKind.spikedIsland: 1.8,
          FeatureKind.mover: 1.4,
          FeatureKind.pillar: 1.2,
          FeatureKind.hang: 1.2,
          FeatureKind.narrow: 1.6,
          FeatureKind.floorStep: 0.8,
          FeatureKind.ceilStep: 0.8,
          FeatureKind.popSpikes: 1,
          FeatureKind.spikeWall: 0.6,
        },
      ),
      ramp: (0.8, 1.3),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.narrow, FeatureKind.spikeWall],
        <FeatureKind>[
          FeatureKind.spikedIsland,
          FeatureKind.mover,
          FeatureKind.spikedIsland,
        ],
        <FeatureKind>[
          FeatureKind.popSpikes,
          FeatureKind.narrow,
          FeatureKind.popSpikes,
        ],
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
        ],
        <FeatureKind>[FeatureKind.spikeWall, FeatureKind.floorGap],
      ],
      comboChance: 0.4,
      obstacles: <String>[
        'Rapid switches',
        'Narrow openings',
        'Spike walls',
        'High speed',
      ],
      blurb: 'Dark steel at full pace. Every switch counts down to the checkered gate.',
    ),
    MapDef(
      id: 'endless-run',
      num: '06',
      name: 'ENDLESS RUN',
      difficultyLabel: 'Progressive',
      chunks: 0,
      speed: 150,
      endless: true,
      theme: MapTheme(
        style: MapStyle.violet,
        bgFile: 'endless.jpg',
        haze: Color.fromRGBO(220, 205, 255, 0.08),
        sky: Color(0xFF9C8FD0),
        far: Color(0xFF7C6FB0),
        mid: Color(0xFF625893),
        plat: Color(0xFF6F6A8C),
        platHi: Color(0xFFADA7CB),
        platDark: Color(0xFF3B3754),
        seam: Color(0xFF585372),
      ),
      gen: GenParams(
        density: 0.45,
        minRun: 3,
        gapMin: 2,
        gapMax: 4,
        weights: <FeatureKind, double>{
          FeatureKind.floorGap: 2,
          FeatureKind.ceilGap: 2,
          FeatureKind.floorSpikes: 1.4,
          FeatureKind.ceilSpikes: 1.4,
          FeatureKind.pillar: 1,
          FeatureKind.hang: 1,
          FeatureKind.island: 1,
          FeatureKind.spikedIsland: 0.8,
          FeatureKind.mover: 0.9,
          FeatureKind.narrow: 0.9,
          FeatureKind.floorStep: 0.6,
          FeatureKind.ceilStep: 0.6,
          FeatureKind.popSpikes: 0.6,
          FeatureKind.spikeWall: 0.3,
        },
      ),
      ramp: (0.15, 1.3),
      combos: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
        <FeatureKind>[FeatureKind.island, FeatureKind.mover],
        <FeatureKind>[FeatureKind.narrow, FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.popSpikes, FeatureKind.spikedIsland],
        <FeatureKind>[
          FeatureKind.spikeWall,
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
        ],
      ],
      comboChance: 0.3,
      obstacles: <String>['Everything', 'Rising speed', 'No finish'],
      blurb: 'No finish line. The track keeps building and the pace keeps climbing.',
    ),
  ];

  static List<MapDef> get raceMaps =>
      all.where((m) => !m.endless).toList(growable: false);

  static MapDef byId(String id) {
    for (final m in all) {
      if (m.id == id) return m;
    }
    return all.first;
  }

  static const Map<TrackLevel, TrackTuning> tracks = <TrackLevel, TrackTuning>{
    TrackLevel.easy: TrackTuning(
      label: 'Easy',
      hint: 'Gaps, low spikes and pillars, long flat runs, a little slower.',
      density: -0.2,
      difficultyOffset: -0.35,
      speed: 0.94,
      pads: 0.55,
      only: <FeatureKind>[
        FeatureKind.floorGap,
        FeatureKind.ceilGap,
        FeatureKind.floorSpikes,
        FeatureKind.ceilSpikes,
        FeatureKind.pillar,
      ],
      cpEvery: 1,
    ),
    TrackLevel.normal: TrackTuning(
      label: 'Normal',
      hint: 'The map as designed, with a breather every few obstacles.',
      density: 0,
      difficultyOffset: 0,
      speed: 1,
      pads: 0.4,
      cpEvery: 1,
    ),
    TrackLevel.hard: TrackTuning(
      label: 'Hard',
      hint: 'Obstacles back to back, pop-up spikes, moving platforms and spiked islands, +7% speed.',
      density: 0.14,
      difficultyOffset: 0.25,
      speed: 1.07,
      pads: 0.3,
      extra: <FeatureKind, double>{
        FeatureKind.island: 0.8,
        FeatureKind.spikedIsland: 0.8,
        FeatureKind.mover: 0.8,
        FeatureKind.narrow: 0.6,
        FeatureKind.popSpikes: 0.9,
      },
      cpEvery: 1,
    ),
    TrackLevel.insane: TrackTuning(
      label: 'Insane',
      hint: 'Spike walls, flip zones and pop-up spike chains, almost no flat ground, +15% speed, checkpoints every other section.',
      density: 0.28,
      difficultyOffset: 0.5,
      speed: 1.15,
      pads: 0.25,
      extra: <FeatureKind, double>{
        FeatureKind.island: 1,
        FeatureKind.spikedIsland: 1.2,
        FeatureKind.mover: 1,
        FeatureKind.narrow: 1,
        FeatureKind.spikeWall: 1.3,
        FeatureKind.flipZone: 1.5,
        FeatureKind.popSpikes: 1.3,
      },
      cpEvery: 2,
    ),
  };

  static const Map<TrackLevel, ComboSet> combos = <TrackLevel, ComboSet>{
    TrackLevel.easy: ComboSet(
      chance: 0.08,
      sets: <List<FeatureKind>>[
        <FeatureKind>[FeatureKind.floorGap, FeatureKind.ceilGap],
      ],
    ),
    TrackLevel.normal: ComboSet(
      chance: 0.18,
      sets: <List<FeatureKind>>[
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
          FeatureKind.floorGap,
        ],
        <FeatureKind>[FeatureKind.floorSpikes, FeatureKind.ceilSpikes],
        <FeatureKind>[FeatureKind.pillar, FeatureKind.hang],
      ],
    ),
    TrackLevel.hard: ComboSet(
      chance: 0.30,
      sets: <List<FeatureKind>>[
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
          FeatureKind.floorGap,
        ],
        <FeatureKind>[
          FeatureKind.floorSpikes,
          FeatureKind.ceilSpikes,
          FeatureKind.floorSpikes,
        ],
        <FeatureKind>[FeatureKind.island, FeatureKind.mover],
        <FeatureKind>[FeatureKind.narrow, FeatureKind.floorGap],
        <FeatureKind>[FeatureKind.popSpikes, FeatureKind.popSpikes],
        <FeatureKind>[FeatureKind.pillar, FeatureKind.hang, FeatureKind.pillar],
      ],
    ),
    TrackLevel.insane: ComboSet(
      chance: 0.42,
      sets: <List<FeatureKind>>[
        <FeatureKind>[
          FeatureKind.spikeWall,
          FeatureKind.flipZone,
          FeatureKind.spikedIsland,
        ],
        <FeatureKind>[
          FeatureKind.flipZone,
          FeatureKind.popSpikes,
          FeatureKind.ceilGap,
        ],
        <FeatureKind>[
          FeatureKind.popSpikes,
          FeatureKind.spikeWall,
          FeatureKind.popSpikes,
        ],
        <FeatureKind>[
          FeatureKind.mover,
          FeatureKind.spikedIsland,
          FeatureKind.mover,
        ],
        <FeatureKind>[
          FeatureKind.narrow,
          FeatureKind.flipZone,
          FeatureKind.floorGap,
        ],
        <FeatureKind>[
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
          FeatureKind.floorGap,
          FeatureKind.ceilGap,
        ],
      ],
    ),
  };
}
