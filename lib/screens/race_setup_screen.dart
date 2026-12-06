import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/map_model.dart';
import '../models/race_ui_models.dart';
import '../providers/app_providers.dart';
import '../utilities/rng.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/difficulty_graph.dart';
import '../widgets/map_thumb.dart';
import '../widgets/runner_sprite.dart';

/// Race setup screen covering Solo, Practice, Endless, and Tournament modes
/// ported from `jEQySVLXuJDpBhX3W8WPaX.frame/index.tsx`.
class RaceSetupScreen extends ConsumerStatefulWidget {
  const RaceSetupScreen({super.key, required this.initialMode});

  final GameMode initialMode;

  @override
  ConsumerState<RaceSetupScreen> createState() => _RaceSetupScreenState();
}

class _RaceSetupScreenState extends ConsumerState<RaceSetupScreen> {
  late GameMode _mode;
  late String _mapId;
  bool _ghostOn = false;
  late int _cupSeed;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final cfg = ref.read(raceSessionProvider).config;
    _mapId = cfg.mapId == 'endless-run' ? 'first-run' : cfg.mapId;
    _ghostOn = cfg.useGhost;
    _cupSeed =
        cfg.nameSeed ??
        hashSeed(<Object>[DateTime.now().millisecondsSinceEpoch]);
  }

  @override
  void didUpdateWidget(covariant RaceSetupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMode != widget.initialMode) {
      _mode = widget.initialMode;
    }
  }

  void _setMode(GameMode next) {
    ref.read(audioServiceProvider).playSfx('click');
    setState(() => _mode = next);
    final cfg = ref.read(raceSessionProvider).config;
    ref
        .read(raceSessionProvider.notifier)
        .updateConfig(cfg.copyWith(mode: next));
  }

  void _startRace() {
    ref.read(audioServiceProvider).playSfx('click');
    final profile = ref.read(profileProvider);
    final current = ref.read(raceSessionProvider).config;
    final targetMapId = _mode == GameMode.endless ? 'endless-run' : _mapId;
    final hasGhost =
        _mode == GameMode.solo &&
        profile.ghostFor(targetMapId, current.length, current.track) != null;
    final updated = current.copyWith(
      mode: _mode,
      mapId: targetMapId,
      characterId: profile.charId,
      nickname: profile.nickname,
      rules: _mode == GameMode.endless
          ? RuleSet.elimination
          : (_mode == GameMode.solo ? current.rules : RuleSet.classic),
      nameSeed: _mode == GameMode.tournament ? _cupSeed : null,
      clearNameSeed: _mode != GameMode.tournament,
      useGhost: hasGhost && _ghostOn,
    );

    if (_mode == GameMode.tournament) {
      ref.read(raceSessionProvider.notifier).startCup(updated);
    } else {
      ref.read(raceSessionProvider.notifier).startConfiguredRace(updated);
    }
    ref.read(navigationProvider.notifier).goTo(AppScreen.raceIntro);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final cfg = ref.watch(raceSessionProvider).config;
    final notifier = ref.read(raceSessionProvider.notifier);
    final runner = CharacterCatalog.byId(profile.charId);
    final activeMap = MapCatalog.byId(
      _mode == GameMode.endless ? 'endless-run' : _mapId,
    );
    final cup = CupState.create(_cupSeed);
    final ghost = _mode == GameMode.solo
        ? profile.ghostFor(activeMap.id, cfg.length, cfg.track)
        : null;
    final short = NonMenuLayout.useCompact(context);

    final setupModes = <({GameMode value, String label})>[
      (value: GameMode.solo, label: 'Solo'),
      (value: GameMode.practice, label: short ? 'Prac' : 'Practice'),
      (value: GameMode.endless, label: short ? 'Endl' : 'Endless'),
      (value: GameMode.tournament, label: short ? 'Cup' : 'Tournament'),
    ];

    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Left: Mode tabs + Map Picker (or Endless summary / Cup 4-map order)
            Expanded(
              flex: 5,
              child: Container(
                color: LutangaiColors.bg,
                padding: EdgeInsets.all(
                  short
                      ? NonMenuLayout.pagePadCompact
                      : NonMenuLayout.pagePadComfortable,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        TextButton.icon(
                          onPressed: () {
                            ref.read(audioServiceProvider).playSfx('click');
                            ref
                                .read(navigationProvider.notifier)
                                .goTo(AppScreen.mainMenu);
                          },
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: Text(short ? 'Back' : 'Menu'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SegmentedBar<GameMode>(
                            value: _mode,
                            compact: short,
                            options: setupModes,
                            onChanged: _setMode,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: short
                          ? NonMenuLayout.sectionGapCompact
                          : NonMenuLayout.sectionGapComfortable,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (_mode == GameMode.endless)
                              _EndlessOverviewCard(map: activeMap)
                            else if (_mode == GameMode.tournament)
                              _CupMapsCard(
                                cup: cup,
                                onShuffle: () {
                                  ref
                                      .read(audioServiceProvider)
                                      .playSfx('click');
                                  setState(() {
                                    _cupSeed =
                                        RaceSessionNotifier.newMatchSeed();
                                  });
                                },
                              )
                            else ...<Widget>[
                              const Text(
                                'PICK A MAP',
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.display,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  fontStyle: FontStyle.italic,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: MapCatalog.raceMaps.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: short ? 3 : 2,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                      childAspectRatio: 1.55,
                                    ),
                                itemBuilder: (_, i) {
                                  final m = MapCatalog.raceMaps[i];
                                  final active = m.id == _mapId;
                                  return InkWell(
                                    onTap: () {
                                      ref
                                          .read(audioServiceProvider)
                                          .playSfx('click');
                                      setState(() => _mapId = m.id);
                                      ref
                                          .read(selectedMapIdProvider.notifier)
                                          .select(m.id);
                                      notifier.updateConfig(
                                        cfg.copyWith(mapId: m.id),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: LutangaiColors.bg2,
                                        border: Border.all(
                                          color: active
                                              ? LutangaiColors.accent
                                              : LutangaiColors.surface,
                                          width: active ? 2 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Expanded(
                                            child: SizedBox(
                                              width: double.infinity,
                                              child: MapThumb(mapId: m.id),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  m.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        LutangaiFonts.sans,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: LutangaiColors.text,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                m.num,
                                                style: const TextStyle(
                                                  fontFamily:
                                                      LutangaiFonts.mono,
                                                  fontSize: 10,
                                                  color: LutangaiColors.muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 12),
                              DifficultyGraph(map: activeMap, track: cfg.track),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Right: Configuration Column + Active Runner + Start Race button
            Expanded(
              flex: 5,
              child: Container(
                color: LutangaiColors.bg2,
                padding: EdgeInsets.all(
                  short
                      ? NonMenuLayout.pagePadCompact
                      : NonMenuLayout.pagePadComfortable,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Selected runner banner
                    InkWell(
                      onTap: () => ref
                          .read(navigationProvider.notifier)
                          .goTo(AppScreen.characterSelect),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: LutangaiColors.bg,
                          border: Border(
                            left: BorderSide(color: runner.color, width: 4),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            RunnerSprite(
                              charId: runner.id,
                              outfitId: profile.wornOutfitFor(runner.id).id,
                              pose: RunnerPose.ready,
                              scale: 1.8,
                              animate: false,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${profile.nickname} · ${runner.name}',
                                    style: const TextStyle(
                                      fontFamily: LutangaiFonts.sans,
                                      fontWeight: FontWeight.w700,
                                      color: LutangaiColors.text,
                                    ),
                                  ),
                                  Text(
                                    activeMap.blurb,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: LutangaiFonts.sans,
                                      fontSize: 12,
                                      color: LutangaiColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              'CHANGE',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LutangaiColors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (_mode == GameMode.solo) ...<Widget>[
                              _ConfigField(
                                label: 'Rules',
                                child: SegmentedBar<RuleSet>(
                                  value: cfg.rules,
                                  options:
                                      const <({RuleSet value, String label})>[
                                        (
                                          value: RuleSet.classic,
                                          label: 'Classic',
                                        ),
                                        (
                                          value: RuleSet.knockout,
                                          label: 'Knockout',
                                        ),
                                        (value: RuleSet.chase, label: 'Chase'),
                                      ],
                                  onChanged: (r) => notifier.updateConfig(
                                    cfg.copyWith(rules: r),
                                  ),
                                ),
                              ),
                            ],
                            if (_mode != GameMode.endless)
                              _ConfigField(
                                label: 'Length',
                                child: SegmentedBar<RaceLength>(
                                  value: cfg.length,
                                  options:
                                      const <
                                        ({RaceLength value, String label})
                                      >[
                                        (
                                          value: RaceLength.short,
                                          label: 'Short',
                                        ),
                                        (
                                          value: RaceLength.standard,
                                          label: 'Standard',
                                        ),
                                        (value: RaceLength.long, label: 'Long'),
                                      ],
                                  onChanged: (l) => notifier.updateConfig(
                                    cfg.copyWith(length: l),
                                  ),
                                ),
                              ),
                            _ConfigField(
                              label: 'Track',
                              hint: MapCatalog.tracks[cfg.track]?.hint,
                              child: SegmentedBar<TrackLevel>(
                                value: cfg.track,
                                options:
                                    const <({TrackLevel value, String label})>[
                                      (value: TrackLevel.easy, label: 'Easy'),
                                      (
                                        value: TrackLevel.normal,
                                        label: 'Normal',
                                      ),
                                      (value: TrackLevel.hard, label: 'Hard'),
                                      (
                                        value: TrackLevel.insane,
                                        label: 'Insane',
                                      ),
                                    ],
                                onChanged: (t) => notifier.updateConfig(
                                  cfg.copyWith(track: t),
                                ),
                              ),
                            ),
                            if (_mode != GameMode.practice) ...<Widget>[
                              _ConfigField(
                                label: 'Rivals',
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    Text(
                                      '${cfg.aiCount} AI runner${cfg.aiCount == 1 ? '' : 's'}',
                                      style: const TextStyle(
                                        fontFamily: LutangaiFonts.sans,
                                        fontWeight: FontWeight.w600,
                                        color: LutangaiColors.text,
                                      ),
                                    ),
                                    StepCounter(
                                      value: cfg.aiCount,
                                      min: 1,
                                      max: 7,
                                      onChanged: (n) => notifier.updateConfig(
                                        cfg.copyWith(aiCount: n),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _ConfigField(
                                label: 'AI Skill',
                                child: SegmentedBar<Difficulty>(
                                  value: cfg.difficulty,
                                  options:
                                      const <
                                        ({Difficulty value, String label})
                                      >[
                                        (value: Difficulty.easy, label: 'Easy'),
                                        (
                                          value: Difficulty.normal,
                                          label: 'Normal',
                                        ),
                                        (value: Difficulty.hard, label: 'Hard'),
                                        (
                                          value: Difficulty.expert,
                                          label: 'Expert',
                                        ),
                                      ],
                                  onChanged: (d) => notifier.updateConfig(
                                    cfg.copyWith(difficulty: d),
                                  ),
                                ),
                              ),
                              _ConfigField(
                                label: 'Style',
                                hint: cfg.style.text,
                                child: SegmentedBar<RaceStyle>(
                                  value: cfg.style,
                                  options:
                                      const <({RaceStyle value, String label})>[
                                        (
                                          value: RaceStyle.arcade,
                                          label: 'Arcade',
                                        ),
                                        (
                                          value: RaceStyle.gravity,
                                          label: 'Classic Gravity',
                                        ),
                                      ],
                                  onChanged: (s) => notifier.updateConfig(
                                    cfg.copyWith(style: s),
                                  ),
                                ),
                              ),
                              if (cfg.style == RaceStyle.arcade)
                                _ConfigField(
                                  label: 'Skills',
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      const Text(
                                        'Uppercut & Quake',
                                        style: TextStyle(
                                          fontFamily: LutangaiFonts.sans,
                                          fontSize: 13,
                                          color: LutangaiColors.muted,
                                        ),
                                      ),
                                      Switch(
                                        value: cfg.skills,
                                        activeThumbColor: LutangaiColors.accent,
                                        onChanged: (v) => notifier.updateConfig(
                                          cfg.copyWith(skills: v),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ] else ...<Widget>[
                              _ConfigField(
                                label: 'Practice speed',
                                child: SegmentedBar<double>(
                                  value: const <double>[
                                    0.6,
                                    0.8,
                                    1.0,
                                  ].contains(cfg.practiceSpeed)
                                      ? cfg.practiceSpeed
                                      : 1.0,
                                  options:
                                      const <({double value, String label})>[
                                        (value: 0.6, label: '60%'),
                                        (value: 0.8, label: '80%'),
                                        (value: 1.0, label: 'Full'),
                                      ],
                                  onChanged: (v) => notifier.updateConfig(
                                    cfg.copyWith(practiceSpeed: v),
                                  ),
                                ),
                              ),
                              _ConfigField(
                                label: 'Spikes',
                                child: SegmentedBar<bool>(
                                  value: cfg.invincible,
                                  options:
                                      const <({bool value, String label})>[
                                        (value: false, label: 'Deadly'),
                                        (value: true, label: 'Harmless'),
                                      ],
                                  onChanged: (v) => notifier.updateConfig(
                                    cfg.copyWith(invincible: v),
                                  ),
                                ),
                              ),
                              _ConfigField(
                                label: 'Checkpoints',
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    const Expanded(
                                      child: Text(
                                        'Respawn at section checkpoints',
                                        style: TextStyle(
                                          fontFamily: LutangaiFonts.sans,
                                          fontSize: 13,
                                          color: LutangaiColors.text,
                                        ),
                                      ),
                                    ),
                                    Switch(
                                      value: cfg.checkpoints,
                                      activeThumbColor: LutangaiColors.accent,
                                      onChanged: (v) => notifier.updateConfig(
                                        cfg.copyWith(checkpoints: v),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (ghost != null)
                              _ConfigField(
                                label: 'Personal ghost',
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        'Race best time (${ghost.time.toStringAsFixed(2)}s)',
                                        style: const TextStyle(
                                          fontFamily: LutangaiFonts.sans,
                                          fontSize: 13,
                                          color: LutangaiColors.text,
                                        ),
                                      ),
                                    ),
                                    Switch(
                                      value: _ghostOn,
                                      activeThumbColor: LutangaiColors.accent,
                                      onChanged: (v) =>
                                          setState(() => _ghostOn = v),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ArcadeButton(
                      label: _mode == GameMode.tournament
                          ? (short ? 'Start Cup' : 'Start 4-Race Cup')
                          : _mode == GameMode.practice
                          ? 'Start Practice'
                          : _mode == GameMode.endless
                          ? (short ? 'Start Endless' : 'Start Endless Run')
                          : 'Start Race',
                      size: short ? ArcadeButtonSize.sm : ArcadeButtonSize.lg,
                      onPressed: _startRace,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfigField extends StatelessWidget {
  const _ConfigField({required this.label, required this.child, this.hint});

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          child,
          if (hint != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              hint!,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 11,
                color: LutangaiColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EndlessOverviewCard extends StatelessWidget {
  const _EndlessOverviewCard({required this.map});
  final MapDef map;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      color: LutangaiColors.bg2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(height: 140, child: MapThumb(mapId: map.id)),
          const SizedBox(height: 10),
          Text(
            map.name,
            style: const TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.accent,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '3 lives. Rising speed. No finish line. Last runner standing takes the crown.',
            style: TextStyle(
              fontFamily: LutangaiFonts.sans,
              fontSize: 13,
              color: LutangaiColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _CupMapsCard extends StatelessWidget {
  const _CupMapsCard({required this.cup, required this.onShuffle});

  final CupState cup;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Expanded(
              child: Text(
                'CUP RUNNING ORDER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.muted,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: onShuffle,
              icon: const Icon(Icons.shuffle, size: 15),
              label: const Text('Shuffle order'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < cup.maps.length; i++) ...<Widget>[
          Builder(
            builder: (_) {
              final m = MapCatalog.byId(cup.maps[i]);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                color: LutangaiColors.bg2,
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      child: Text(
                        'R${i + 1}',
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.accent,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      height: 45,
                      child: MapThumb(mapId: m.id),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            m.name,
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontWeight: FontWeight.w700,
                              color: LutangaiColors.text,
                            ),
                          ),
                          Text(
                            m.difficultyLabel,
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: 11,
                              color: LutangaiColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
