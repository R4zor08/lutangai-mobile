import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/map_model.dart';
import '../utilities/difficulty_curve.dart';
import 'arcade_widgets.dart';

/// Section-by-section difficulty bar chart matching `DifficultyGraph` in `RaceSetup`.
class DifficultyGraph extends StatelessWidget {
  const DifficultyGraph({super.key, required this.map, required this.track});

  final MapDef map;
  final TrackLevel track;

  static String _word(double d) {
    if (d < 0.45) return 'gentle';
    if (d < 0.8) return 'steady';
    if (d < 1.1) return 'hard';
    return 'brutal';
  }

  @override
  Widget build(BuildContext context) {
    final curve = buildDifficultyCurve(map, track);
    final peaks = curve.where((c) => c.peak).length;
    final start = curve.isNotEmpty ? curve.first.d : 0.0;
    final end = curve.isNotEmpty ? curve.last.d : 0.0;
    final trackLabel = MapCatalog.tracks[track]?.label ?? track.label;
    final short = isShortLandscape(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 2,
          spacing: 12,
          children: <Widget>[
            Text(
              'Starts ${_word(start)}, ends ${_word(end)}',
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: LutangaiColors.text,
              ),
            ),
            RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: 12,
                  color: LutangaiColors.muted,
                ),
                children: <TextSpan>[
                  TextSpan(
                    text: map.endless
                        ? 'First 60 sections · '
                        : '${curve.length} sections · ',
                  ),
                  TextSpan(
                    text: '$peaks peaks',
                    style: const TextStyle(color: LutangaiColors.danger),
                  ),
                  TextSpan(text: ' on $trackLabel'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: short ? 38 : 54,
          color: LutangaiColors.bg2,
          padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var i = 0; i < curve.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 1),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.bottomCenter,
                    heightFactor: math.max(
                      0.06,
                      (curve[i].d / 1.5).clamp(0.06, 1.0),
                    ),
                    child: Container(
                      color: curve[i].peak
                          ? LutangaiColors.danger
                          : LutangaiColors.plat,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
