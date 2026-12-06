import 'package:flutter/material.dart';

import 'enums.dart';

class MapTheme {
  const MapTheme({
    required this.style,
    required this.bgFile,
    required this.haze,
    required this.sky,
    required this.far,
    required this.mid,
    required this.plat,
    required this.platHi,
    required this.platDark,
    required this.seam,
  });

  final MapStyle style;
  final String bgFile;
  final Color haze;
  final Color sky;
  final Color far;
  final Color mid;
  final Color plat;
  final Color platHi;
  final Color platDark;
  final Color seam;

  String get bgAsset => 'assets/images/maps/$bgFile';
}

class GenParams {
  const GenParams({
    required this.density,
    required this.minRun,
    required this.gapMin,
    required this.gapMax,
    required this.weights,
  });

  final double density;
  final int minRun;
  final int gapMin;
  final int gapMax;
  final Map<FeatureKind, double> weights;
}

class MapDef {
  const MapDef({
    required this.id,
    required this.num,
    required this.name,
    required this.difficultyLabel,
    required this.chunks,
    required this.speed,
    this.endless = false,
    required this.theme,
    required this.gen,
    required this.ramp,
    required this.combos,
    required this.comboChance,
    required this.obstacles,
    required this.blurb,
  });

  final String id;
  final String num;
  final String name;
  final String difficultyLabel;
  final int chunks;
  final double speed;
  final bool endless;
  final MapTheme theme;
  final GenParams gen;
  final (double, double) ramp;
  final List<List<FeatureKind>> combos;
  final double comboChance;
  final List<String> obstacles;
  final String blurb;
}
