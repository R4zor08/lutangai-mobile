import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../models/race_ui_models.dart';
import '../utilities/formatters.dart';
import 'arcade_widgets.dart';
import 'runner_sprite.dart';

/// Top-3 podium + remaining field gap bars ported from `FinalStandings.tsx`.
class FinalStandingsWidget extends StatelessWidget {
  const FinalStandingsWidget({
    super.key,
    required this.standings,
    required this.endless,
    required this.title,
  });

  final List<StandingRow> standings;
  final bool endless;
  final String title;

  @override
  Widget build(BuildContext context) {
    final sorted = List<StandingRow>.from(standings)
      ..sort((a, b) => a.position.compareTo(b.position));
    final podium = sorted.take(math.min(3, sorted.length)).toList();
    final rest = sorted.skip(podium.length).toList();
    final winner = sorted.isNotEmpty ? sorted.first : null;
    final finishers = sorted.where((s) => s.finished && s.finishTime != null);
    final slowest = finishers.isNotEmpty
        ? finishers.map((s) => s.finishTime!).reduce(math.max)
        : 0.0;
    final spread = math.max(0.01, slowest - (winner?.finishTime ?? 0.0));
    final maxDist = sorted.isNotEmpty
        ? math.max(1, sorted.map((s) => s.distance).reduce(math.max))
        : 1;

    final order = podium.length == 3
        ? <StandingRow>[podium[1], podium[0], podium[2]]
        : podium.length == 2
        ? <StandingRow>[podium[1], podium[0]]
        : podium;

    final short = isShortLandscape(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontFamily: LutangaiFonts.display,
            fontSize: short ? 20 : 24,
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
            color: LutangaiColors.text,
          ),
        ),
        SizedBox(height: short ? 8 : 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            for (var i = 0; i < order.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _PodiumColumn(
                  row: order[i],
                  winner: winner,
                  endless: endless,
                  short: short,
                ),
              ),
            ],
          ],
        ),
        if (rest.isNotEmpty) ...<Widget>[
          SizedBox(height: short ? 12 : 20),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: LutangaiColors.surface)),
            ),
            child: Column(
              children: <Widget>[
                for (final row in rest)
                  _StandingsTailRow(
                    row: row,
                    winner: winner,
                    endless: endless,
                    spread: spread,
                    maxDist: maxDist,
                    short: short,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PodiumColumn extends StatelessWidget {
  const _PodiumColumn({
    required this.row,
    required this.winner,
    required this.endless,
    required this.short,
  });

  final StandingRow row;
  final StandingRow? winner;
  final bool endless;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final ch = CharacterCatalog.byId(row.charId);
    final isFirst = row.position == 1;
    final stepHeight = short
        ? (isFirst
              ? 60.0
              : row.position == 2
              ? 44.0
              : 32.0)
        : (isFirst
              ? 104.0
              : row.position == 2
              ? 72.0
              : 50.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (row.isPlayer)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            color: LutangaiColors.accent,
            child: const Text(
              'YOU',
              style: TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: LutangaiColors.ink,
              ),
            ),
          ),
        RunnerSprite(
          charId: row.charId,
          pose: isFirst ? RunnerPose.victory : RunnerPose.idle,
          scale: short ? (isFirst ? 2.8 : 2.1) : (isFirst ? 3.8 : 2.9),
          animate: isFirst,
        ),
        const SizedBox(height: 4),
        Container(
          height: stepHeight,
          width: double.infinity,
          color: isFirst ? LutangaiColors.accent : LutangaiColors.surface,
          child: Column(
            children: <Widget>[
              Container(height: 4, color: ch.color),
              const SizedBox(height: 6),
              Text(
                '${row.position}',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: short ? 24 : 34,
                  height: 0.9,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: isFirst ? LutangaiColors.ink : LutangaiColors.text,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          row.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: LutangaiFonts.sans,
            fontSize: short ? 13 : 14,
            fontWeight: FontWeight.w600,
            color: LutangaiColors.text,
          ),
        ),
        Text(
          _resultText(row, endless),
          style: TextStyle(
            fontFamily: LutangaiFonts.mono,
            fontSize: short ? 12 : 13,
            color: (row.finished || endless)
                ? LutangaiColors.text
                : (row.eliminated
                      ? LutangaiColors.danger
                      : LutangaiColors.muted),
          ),
        ),
        if (!endless &&
            !isFirst &&
            row.finished &&
            winner != null &&
            winner!.finished &&
            row.finishTime != null &&
            winner!.finishTime != null)
          Text(
            '+${(row.finishTime! - winner!.finishTime!).toStringAsFixed(2)}s',
            style: const TextStyle(
              fontFamily: LutangaiFonts.mono,
              fontSize: 11,
              color: LutangaiColors.muted,
            ),
          ),
      ],
    );
  }
}

class _StandingsTailRow extends StatelessWidget {
  const _StandingsTailRow({
    required this.row,
    required this.winner,
    required this.endless,
    required this.spread,
    required this.maxDist,
    required this.short,
  });

  final StandingRow row;
  final StandingRow? winner;
  final bool endless;
  final double spread;
  final int maxDist;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final ch = CharacterCatalog.byId(row.charId);
    final double? gap = endless
        ? 1.0 - (row.distance / maxDist)
        : (row.finished &&
              winner != null &&
              winner!.finished &&
              row.finishTime != null &&
              winner!.finishTime != null)
        ? (row.finishTime! - winner!.finishTime!) / spread
        : null;

    return Container(
      decoration: BoxDecoration(
        color: row.isPlayer
            ? LutangaiColors.surface.withValues(alpha: 0.6)
            : Colors.transparent,
        border: const Border(bottom: BorderSide(color: LutangaiColors.surface)),
      ),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: short ? 6 : 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 28,
            child: Text(
              '${row.position}',
              style: const TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: LutangaiColors.muted,
              ),
            ),
          ),
          RunnerSprite(
            charId: row.charId,
            pose: RunnerPose.idle,
            scale: 1.5,
            animate: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontWeight: FontWeight.w600,
                          color: LutangaiColors.text,
                        ),
                      ),
                    ),
                    if (row.isPlayer) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        color: LutangaiColors.accent,
                        child: const Text(
                          'YOU',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: LutangaiColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Container(
                  height: 4,
                  width: double.infinity,
                  color: LutangaiColors.bg2,
                  child: gap == null
                      ? null
                      : FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: gap.clamp(0.04, 1.0),
                          child: Container(color: ch.color),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                _resultText(row, endless),
                style: TextStyle(
                  fontFamily: LutangaiFonts.mono,
                  fontSize: 13,
                  color: (row.finished || endless)
                      ? LutangaiColors.text
                      : (row.eliminated
                            ? LutangaiColors.danger
                            : LutangaiColors.muted),
                ),
              ),
              if (!endless &&
                  row.finished &&
                  winner != null &&
                  winner!.finished &&
                  row.finishTime != null &&
                  winner!.finishTime != null)
                Text(
                  '+${(row.finishTime! - winner!.finishTime!).toStringAsFixed(2)}s',
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 11,
                    color: LutangaiColors.muted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _resultText(StandingRow s, bool endless) {
  if (endless) return '${s.distance} m';
  if (s.finished && s.finishTime != null) return formatRaceTime(s.finishTime!);
  if (s.eliminated) return 'Out';
  // Provisional standings while rivals are still on track.
  return 'Racing';
}
