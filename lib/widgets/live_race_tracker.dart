import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/race_ui_models.dart';
import 'arcade_widgets.dart';

class _TrackerRowData {
  const _TrackerRowData({
    required this.id,
    required this.name,
    required this.color,
    required this.isPlayer,
    required this.isHuman,
    required this.gapMeters,
    required this.finished,
    required this.eliminated,
    required this.rank,
  });

  final String id;
  final String name;
  final Color color;
  final bool isPlayer;
  final bool isHuman;
  final int gapMeters;
  final bool finished;
  final bool eliminated;
  final int rank;
}

/// Live ranked race leaderboard ported from `LiveTracker` in
/// `src/mseL9tz4HyKfns3EstwMha.frame/index.tsx`.
///
/// Rebuilds row widgets only when visible rank order, gap meters, or
/// finished/eliminated flags actually change (skipping redundant 60 Hz rebuilds).
class LiveRaceTracker extends StatelessWidget {
  const LiveRaceTracker({
    super.key,
    required this.hud,
    this.liveTickListenable,
    this.compact,
  });

  final HudState hud;
  final ValueListenable<LiveTick>? liveTickListenable;
  final bool? compact;

  @override
  Widget build(BuildContext context) {
    final isCompact = compact ?? isShortLandscape(context);
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return RepaintBoundary(
      child: _LiveRaceTrackerBody(
        hud: hud,
        liveTickListenable: liveTickListenable,
        isCompact: isCompact,
        reducedMotion: reducedMotion,
      ),
    );
  }
}

class _LiveRaceTrackerBody extends StatefulWidget {
  const _LiveRaceTrackerBody({
    required this.hud,
    required this.liveTickListenable,
    required this.isCompact,
    required this.reducedMotion,
  });

  final HudState hud;
  final ValueListenable<LiveTick>? liveTickListenable;
  final bool isCompact;
  final bool reducedMotion;

  @override
  State<_LiveRaceTrackerBody> createState() => _LiveRaceTrackerBodyState();
}

class _LiveRaceTrackerBodyState extends State<_LiveRaceTrackerBody> {
  String _lastSig = '';
  Widget _cachedList = const SizedBox.shrink();

  @override
  void initState() {
    super.initState();
    widget.liveTickListenable?.addListener(_onLiveTick);
    _rebuildIfChanged(force: true);
  }

  @override
  void didUpdateWidget(covariant _LiveRaceTrackerBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveTickListenable != widget.liveTickListenable) {
      oldWidget.liveTickListenable?.removeListener(_onLiveTick);
      widget.liveTickListenable?.addListener(_onLiveTick);
    }
    if (oldWidget.isCompact != widget.isCompact ||
        oldWidget.reducedMotion != widget.reducedMotion ||
        widget.liveTickListenable == null) {
      _rebuildIfChanged(force: oldWidget.isCompact != widget.isCompact ||
          oldWidget.reducedMotion != widget.reducedMotion);
    }
  }

  @override
  void dispose() {
    widget.liveTickListenable?.removeListener(_onLiveTick);
    super.dispose();
  }

  void _onLiveTick() {
    if (!mounted) return;
    if (_rebuildIfChanged(force: false)) {
      setState(() {});
    }
  }

  bool _rebuildIfChanged({required bool force}) {
    final tick = widget.liveTickListenable?.value;
    final List<_TrackerRowData> allRows;
    if (tick != null && tick.field.isNotEmpty) {
      allRows = <_TrackerRowData>[
        for (var i = 0; i < tick.field.length; i++)
          _TrackerRowData(
            id: tick.field[i].id,
            name: tick.field[i].name,
            color: tick.field[i].color,
            isPlayer: tick.field[i].isPlayer,
            isHuman: tick.field[i].isHuman,
            gapMeters: tick.field[i].gapMeters,
            finished: tick.field[i].finished,
            eliminated: tick.field[i].eliminated,
            rank: i + 1,
          ),
      ];
    } else {
      allRows = <_TrackerRowData>[
        for (var i = 0; i < widget.hud.field.length; i++)
          _TrackerRowData(
            id: widget.hud.field[i].id,
            name: widget.hud.field[i].name,
            color: widget.hud.field[i].color,
            isPlayer: widget.hud.field[i].isPlayer,
            isHuman: widget.hud.field[i].isHuman,
            gapMeters: widget.hud.field[i].gapMeters,
            finished: widget.hud.field[i].finished,
            eliminated: widget.hud.field[i].eliminated,
            rank: i + 1,
          ),
      ];
    }

    if (allRows.isEmpty) {
      if (!force && _lastSig == 'empty') return false;
      _lastSig = 'empty';
      _cachedList = const SizedBox.shrink();
      return true;
    }

    final meAt = allRows.indexWhere((r) => r.isPlayer);
    final visible = <({int visualIndex, _TrackerRowData row})>[];
    final sig = StringBuffer()
      ..write(widget.isCompact ? '1' : '0')
      ..write(widget.reducedMotion ? '1' : '0');
    for (var i = 0; i < allRows.length; i++) {
      if (widget.isCompact) {
        final keep = meAt >= 0 ? (i - meAt).abs() <= 1 : i < 3;
        if (!keep) continue;
      }
      final r = allRows[i];
      visible.add((visualIndex: visible.length, row: r));
      sig.write(
        '|${r.id}:${r.rank}:${r.gapMeters}:${r.finished ? 1 : 0}:'
        '${r.eliminated ? 1 : 0}:${r.name}:${r.color.toARGB32()}',
      );
    }

    final nextSig = sig.toString();
    if (!force && nextSig == _lastSig) return false;
    _lastSig = nextSig;

    const rowHeight = 21.0;
    final width = widget.isCompact ? 160.0 : 184.0;
    final duration = widget.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);

    _cachedList = Container(
      width: width,
      color: LutangaiColors.ink.withValues(alpha: 0.78),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: SizedBox(
        height: visible.length * rowHeight,
        child: Stack(
          children: <Widget>[
            for (final entry in visible)
              AnimatedPositioned(
                key: ValueKey<String>('live-tracker-row-${entry.row.id}'),
                duration: duration,
                curve: LutangaiMotion.ease,
                left: 0,
                right: 0,
                top: entry.visualIndex * rowHeight,
                height: rowHeight,
                child: _TrackerRowTile(row: entry.row),
              ),
          ],
        ),
      ),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) => _cachedList;
}

class _TrackerRowTile extends StatelessWidget {
  const _TrackerRowTile({required this.row});

  final _TrackerRowData row;

  @override
  Widget build(BuildContext context) {
    final statusText = row.finished
        ? 'FIN'
        : row.eliminated
        ? 'OUT'
        : (row.isPlayer || row.gapMeters == 0)
        ? '—'
        : row.gapMeters > 0
        ? '+${row.gapMeters} m'
        : '−${row.gapMeters.abs()} m';

    final statusColor = row.isPlayer
        ? LutangaiColors.ink
        : row.finished
        ? LutangaiColors.accent
        : row.eliminated
        ? LutangaiColors.danger
        : row.gapMeters > 0
        ? LutangaiColors.danger
        : row.gapMeters < 0
        ? LutangaiColors.success
        : LutangaiColors.muted;

    final nameColor = row.isPlayer
        ? LutangaiColors.ink
        : row.eliminated
        ? LutangaiColors.muted
        : LutangaiColors.text;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      color: row.isPlayer ? LutangaiColors.accent : Colors.transparent,
      child: Opacity(
        opacity: row.eliminated && !row.isPlayer ? 0.55 : 1.0,
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 14,
              child: Text(
                '${row.rank}',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: row.isPlayer
                      ? LutangaiColors.ink
                      : LutangaiColors.muted,
                ),
              ),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: row.color,
                shape: !row.isPlayer && row.isHuman
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                border: Border.all(
                  color: row.isPlayer
                      ? LutangaiColors.ink
                      : (!row.isPlayer && row.isHuman)
                      ? LutangaiColors.shield
                      : LutangaiColors.ink.withValues(alpha: 0.55),
                  width: 1,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                row.isPlayer ? 'You' : row.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: 11,
                  fontWeight: row.isPlayer ? FontWeight.w800 : FontWeight.w600,
                  color: nameColor,
                  decoration: row.eliminated
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              statusText,
              style: TextStyle(
                fontFamily: LutangaiFonts.mono,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
