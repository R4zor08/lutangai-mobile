import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../game/lutangai_race_game.dart';
import '../game/race_controller.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/race_config_model.dart';

/// Lightweight live RaceView behind the mobile main menu (mirrors web `demo`).
///
/// Uses low quality, short tracks, and disposes the controller/game cleanly
/// when the menu leaves the tree.
class MenuRaceDemo extends StatefulWidget {
  const MenuRaceDemo({
    super.key,
    required this.characterId,
    this.highlightEndless = false,
    this.enabled = true,
  });

  final String characterId;
  final bool highlightEndless;
  final bool enabled;

  @override
  State<MenuRaceDemo> createState() => _MenuRaceDemoState();
}

class _MenuRaceDemoState extends State<MenuRaceDemo> {
  static const _raceMaps = <String>[
    'first-run',
    'the-crossing',
    'split-passage',
    'broken-grounds',
    'final-stretch',
  ];

  final _rng = math.Random();
  RaceController? _controller;
  LutangaiRaceGame? _game;
  int _mapIndex = 0;
  int _seed = 0;

  @override
  void initState() {
    super.initState();
    _seed = _rng.nextInt(1 << 30);
    if (widget.enabled) _spawn();
  }

  @override
  void didUpdateWidget(covariant MenuRaceDemo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _tearDown();
      return;
    }
    if (!oldWidget.enabled && widget.enabled) {
      _spawn();
      return;
    }
    if (oldWidget.highlightEndless != widget.highlightEndless ||
        oldWidget.characterId != widget.characterId) {
      _respawn();
    }
  }

  @override
  void dispose() {
    _tearDown();
    super.dispose();
  }

  void _tearDown() {
    _controller?.dispose();
    _controller = null;
    _game = null;
  }

  void _respawn() {
    _tearDown();
    if (!mounted || !widget.enabled) return;
    _spawn();
    setState(() {});
  }

  void _spawn() {
    final mapId = widget.highlightEndless
        ? 'endless-run'
        : _raceMaps[_mapIndex % _raceMaps.length];
    // Ensure map exists in catalog.
    final safeId = MapCatalog.all.any((m) => m.id == mapId)
        ? mapId
        : 'first-run';
    final cfg = RaceConfig(
      mode: widget.highlightEndless ? GameMode.endless : GameMode.solo,
      mapId: safeId,
      characterId: widget.characterId,
      aiCount: 5,
      difficulty: Difficulty.hard,
      length: RaceLength.short,
      checkpoints: false,
      rules: widget.highlightEndless ? RuleSet.elimination : RuleSet.classic,
    );
    final c = RaceController(
      config: cfg,
      seed: _seed,
      quality: Quality.low,
      demo: true,
      onOver: (_) {
        if (!mounted) return;
        _mapIndex++;
        _seed = _rng.nextInt(1 << 30);
        _respawn();
      },
    );
    _controller = c;
    _game = LutangaiRaceGame(controller: c);
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    if (!widget.enabled || game == null) {
      return const ColoredBox(color: Color(0xFF11151B));
    }
    return GameWidget<LutangaiRaceGame>(game: game);
  }
}
