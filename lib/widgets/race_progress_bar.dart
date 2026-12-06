import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/theme.dart';
import '../models/race_ui_models.dart';
import 'arcade_widgets.dart';

class _TrackRunnerSnapshot {
  const _TrackRunnerSnapshot({
    required this.id,
    required this.name,
    required this.color,
    required this.isPlayer,
    required this.isHuman,
    required this.progress,
    required this.dead,
    required this.finished,
    required this.eliminated,
    required this.rank,
  });

  final String id;
  final String name;
  final Color color;
  final bool isPlayer;
  final bool isHuman;
  final double progress;
  final bool dead;
  final bool finished;
  final bool eliminated;
  final int rank;
}

/// Bottom race progress tracker ported from `RaceProgress.tsx`.
///
/// Displays the starting line, checkered finish flag, colored human & AI player
/// markers, local player `YOU` indicator, actual `race.ranking()` positions,
/// finished/eliminated/respawning states, and 60 Hz smooth marker interpolation
/// (snapping immediately on large jumps such as checkpoint respawns).
class RaceProgressBar extends StatefulWidget {
  const RaceProgressBar({
    super.key,
    required this.hud,
    this.liveTickListenable,
  });

  final HudState hud;
  final ValueListenable<LiveTick>? liveTickListenable;

  @override
  State<RaceProgressBar> createState() => _RaceProgressBarState();
}

class _RaceProgressBarState extends State<RaceProgressBar>
    with SingleTickerProviderStateMixin {
  final Map<String, double> _shownProgress = <String, double>{};
  List<_TrackRunnerSnapshot> _runners = const <_TrackRunnerSnapshot>[];
  double _myTargetProgress = 0.0;
  int _myRank = 1;

  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.liveTickListenable?.addListener(_handleLiveTick);
    _syncFromSource(initialSnap: true);
  }

  @override
  void didUpdateWidget(covariant RaceProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveTickListenable != widget.liveTickListenable) {
      oldWidget.liveTickListenable?.removeListener(_handleLiveTick);
      widget.liveTickListenable?.addListener(_handleLiveTick);
      _syncFromSource(initialSnap: false);
    } else if (widget.liveTickListenable == null) {
      _syncFromSource(initialSnap: false);
    }
  }

  @override
  void dispose() {
    widget.liveTickListenable?.removeListener(_handleLiveTick);
    _ticker?.dispose();
    super.dispose();
  }

  void _handleLiveTick() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final snapped = _syncFromSource(initialSnap: false);
        if (snapped || !(_ticker?.isActive ?? false)) {
          setState(() {});
        }
      });
      return;
    }
    final wasActive = _ticker?.isActive ?? false;
    final snapped = _syncFromSource(initialSnap: false);
    if (snapped || !wasActive) {
      setState(() {});
    }
  }

  bool _syncFromSource({required bool initialSnap}) {
    final tick = widget.liveTickListenable?.value;
    final List<_TrackRunnerSnapshot> nextRunners;
    if (tick != null && tick.field.isNotEmpty) {
      nextRunners = <_TrackRunnerSnapshot>[
        for (var i = 0; i < tick.field.length; i++)
          _TrackRunnerSnapshot(
            id: tick.field[i].id,
            name: tick.field[i].name,
            color: tick.field[i].color,
            isPlayer: tick.field[i].isPlayer,
            isHuman: tick.field[i].isHuman,
            progress: tick.field[i].finished
                ? 1.0
                : tick.field[i].progress.clamp(0.0, 1.0),
            dead: tick.field[i].dead,
            finished: tick.field[i].finished,
            eliminated: tick.field[i].eliminated,
            rank: i + 1,
          ),
      ];
      _myTargetProgress = tick.progress.clamp(0.0, 1.0);
      _myRank = tick.position;
    } else {
      nextRunners = <_TrackRunnerSnapshot>[
        for (var i = 0; i < widget.hud.field.length; i++)
          _TrackRunnerSnapshot(
            id: widget.hud.field[i].id,
            name: widget.hud.field[i].name,
            color: widget.hud.field[i].color,
            isPlayer: widget.hud.field[i].isPlayer,
            isHuman: widget.hud.field[i].isHuman,
            progress: widget.hud.field[i].finished
                ? 1.0
                : widget.hud.field[i].progress.clamp(0.0, 1.0),
            dead: widget.hud.field[i].dead,
            finished: widget.hud.field[i].finished,
            eliminated: widget.hud.field[i].eliminated,
            rank: i + 1,
          ),
      ];
      _myTargetProgress = widget.hud.progress.clamp(0.0, 1.0);
      _myRank = widget.hud.position;
    }

    _runners = nextRunners;

    final liveIds = <String>{for (final r in _runners) r.id};
    _shownProgress.removeWhere((id, _) => !liveIds.contains(id));

    var needsAnimation = false;
    var snappedAny = initialSnap;
    for (final r in _runners) {
      final prev = _shownProgress[r.id];
      final target = r.progress;
      if (initialSnap || prev == null || (target - prev).abs() > 0.08) {
        // Snap immediately on first appearance or big corrections (e.g. respawn).
        _shownProgress[r.id] = target;
        snappedAny = true;
      } else if ((target - prev).abs() > 1e-4) {
        needsAnimation = true;
      } else {
        _shownProgress[r.id] = target;
      }
    }

    if (needsAnimation && !(_ticker?.isActive ?? false)) {
      _lastElapsed = Duration.zero;
      _ticker?.start();
    } else if (!needsAnimation && (_ticker?.isActive ?? false)) {
      _ticker?.stop();
      _lastElapsed = Duration.zero;
    }
    return snappedAny;
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    if (elapsed == Duration.zero && _lastElapsed == Duration.zero) {
      return;
    }
    final dt = _lastElapsed == Duration.zero
        ? (elapsed.inMicroseconds / 1000000.0).clamp(0.0, 0.1)
        : ((elapsed - _lastElapsed).inMicroseconds / 1000000.0).clamp(0.0, 0.1);
    _lastElapsed = elapsed;
    if (dt <= 0) return;

    var anyMoving = false;
    for (final r in _runners) {
      final target = r.progress;
      final prev = _shownProgress[r.id];
      if (prev == null || (target - prev).abs() > 0.08) {
        _shownProgress[r.id] = target;
      } else if ((target - prev).abs() <= 1e-4) {
        _shownProgress[r.id] = target;
      } else {
        _shownProgress[r.id] =
            prev + (target - prev) * math.min(1.0, dt * 14.0);
        anyMoving = true;
      }
    }

    setState(() {});

    if (!anyMoving) {
      _ticker?.stop();
      _lastElapsed = Duration.zero;
    }
  }

  double _shownFor(_TrackRunnerSnapshot r) =>
      (_shownProgress[r.id] ?? r.progress).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final short = isShortLandscape(context);

    return RepaintBoundary(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        color: LutangaiColors.ink.withValues(alpha: 0.8),
        padding: EdgeInsets.fromLTRB(12, short ? 14 : 20, 12, short ? 4 : 6),
        child: LayoutBuilder(
        builder: (context, constraints) {
          final trackW = (constraints.maxWidth - 16).clamp(80.0, 560.0);
          final me = _runners.where((r) => r.isPlayer).firstOrNull;
          final myProg = me != null ? _shownFor(me) : _myTargetProgress;

          // Sort by interpolated positions for clean upward lane staggering
          final placed = List<_TrackRunnerSnapshot>.from(_runners)
            ..sort((a, b) => _shownFor(a).compareTo(_shownFor(b)));
          final lanes = <String, int>{};
          var lastV = -1.0;
          var lane = 0;
          for (final r in placed) {
            final v = _shownFor(r);
            lane = (v - lastV) < 0.025 ? (lane + 1).clamp(0, 2) : 0;
            lastV = v;
            lanes[r.id] = r.isPlayer ? 0 : lane;
          }

          return SizedBox(
            height: short ? 22 : 26,
            width: constraints.maxWidth,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                // Base bar + final sprint accent + player progress fill
                Positioned(
                  left: 8,
                  right: 8,
                  top: short ? 9 : 11,
                  height: 4,
                  child: Stack(
                    children: <Widget>[
                      Container(color: LutangaiColors.surface),
                      if (widget.hud.unlockedSprint)
                        Align(
                          alignment: Alignment.centerRight,
                          child: FractionallySizedBox(
                            widthFactor: 0.1,
                            child: Container(
                              color: widget.hud.sprintFinish
                                  ? LutangaiColors.accent
                                  : LutangaiColors.accent.withValues(
                                      alpha: 0.4,
                                    ),
                            ),
                          ),
                        ),
                      FractionallySizedBox(
                        widthFactor: myProg,
                        child: Container(color: LutangaiColors.text),
                      ),
                    ],
                  ),
                ),
                // Start line
                Positioned(
                  key: const ValueKey<String>('progress-start-line'),
                  left: 7,
                  top: 2,
                  bottom: 2,
                  width: 3,
                  child: Container(color: LutangaiColors.text),
                ),
                // Checkered finish flag
                Positioned(
                  key: const ValueKey<String>('progress-finish-flag'),
                  right: 2,
                  top: -12,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.flag, size: 14, color: LutangaiColors.text),
                      SizedBox(
                        width: 12,
                        height: 16,
                        child: CheckerStrip(cellSize: 4),
                      ),
                    ],
                  ),
                ),
                // Rival markers (human rivals get cyan outer halo, AI bots get dark ring)
                for (final r in placed.where((x) => !x.isPlayer))
                  Positioned(
                    key: ValueKey<String>('progress-marker-${r.id}'),
                    left: 8 + _shownFor(r) * trackW - (r.isHuman ? 9 : 8),
                    top: (short ? 3.0 : 5.0) - (lanes[r.id] ?? 0) * 7.0,
                    child: Semantics(
                      container: true,
                      excludeSemantics: true,
                      label:
                          '${r.isHuman ? 'Human' : 'AI'} ${r.name} '
                          '${r.eliminated ? 'eliminated' : 'rank ${r.rank}'}',
                      child: Opacity(
                        opacity: r.eliminated ? 0.5 : (r.dead ? 0.45 : 1.0),
                        child: Container(
                          width: r.isHuman ? 18 : 16,
                          height: r.isHuman ? 18 : 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: r.color,
                            border: Border.all(
                              color: r.finished
                                  ? LutangaiColors.text
                                  : LutangaiColors.ink,
                              width: 2,
                            ),
                            boxShadow: r.isHuman
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: r.eliminated
                                          ? LutangaiColors.danger
                                          : LutangaiColors.shield,
                                      spreadRadius: 1.5,
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            r.eliminated ? '×' : '${r.rank}',
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 8,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: LutangaiColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // Local player marker + YOU badge drawn last on top
                if (me != null)
                  Positioned(
                    key: ValueKey<String>('progress-marker-${me.id}'),
                    left: 8 + myProg * trackW - 10,
                    top: short ? 1 : 3,
                    child: Semantics(
                      container: true,
                      excludeSemantics: true,
                      label:
                          'You ${me.name} '
                          '${me.eliminated ? 'eliminated' : 'rank ${me.rank}'}',
                      child: Opacity(
                        opacity: me.eliminated ? 0.55 : (me.dead ? 0.6 : 1.0),
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topCenter,
                          children: <Widget>[
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: me.color,
                                border: Border.all(
                                  color: me.finished
                                      ? LutangaiColors.text
                                      : LutangaiColors.ink,
                                  width: 2,
                                ),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: me.eliminated
                                        ? LutangaiColors.danger
                                        : LutangaiColors.accent,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                me.eliminated ? '×' : '${me.rank}',
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 9,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  color: LutangaiColors.ink,
                                ),
                              ),
                            ),
                            Positioned(
                              top: -15,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                color: me.eliminated
                                    ? LutangaiColors.danger
                                    : LutangaiColors.accent,
                                child: const Text(
                                  'YOU',
                                  style: TextStyle(
                                    fontFamily: LutangaiFonts.display,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    fontStyle: FontStyle.italic,
                                    color: LutangaiColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_myRank > 0 && _runners.isEmpty)
                  const SizedBox.shrink(),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}
