import 'dart:async';

import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../characters/emotes.dart';
import '../core/app_lifecycle.dart';
import '../core/back_navigation.dart';
import '../core/theme.dart';
import '../game/lutangai_race_game.dart';
import '../game/race_controller.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/race_ui_models.dart';
import '../models/settings_model.dart';
import '../providers/app_providers.dart';
import '../services/system_ui_service.dart';
import '../utilities/formatters.dart';
import '../utilities/tutorial_lessons.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/live_race_tracker.dart';
import '../widgets/map_thumb.dart';
import '../widgets/race_progress_bar.dart';
import '../widgets/runner_sprite.dart';
import '../widgets/start_sequence.dart';

/// Live Flame race stage handling Lineup, Countdown, 60 Hz Gameplay HUD,
/// Pause/Resume, Restart, Spectator View, and 12-Lesson Interactive Tutorial.
class RaceScreen extends ConsumerStatefulWidget {
  const RaceScreen({
    super.key,
    required this.initialStage,
    this.enableFlameCanvas = true,
  });

  final AppScreen initialStage;
  final bool enableFlameCanvas;

  @override
  ConsumerState<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends ConsumerState<RaceScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  RaceController? _controller;
  late final BackHandlerRegistry _backRegistry;
  LutangaiRaceGame? _game;
  Ticker? _headlessTicker;
  Duration _lastTick = Duration.zero;
  bool _standingsOpen = false;
  bool _navigatedOut = false;
  final FocusNode _focusNode = FocusNode();

  int _boundSeed = -1;
  String _boundMapId = '';
  GameMode? _boundMode;
  AppScreen? _boundStage;
  bool _holdingWake = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _backRegistry = ref.read(backHandlerRegistryProvider)
      ..register(_onSystemBack);
    _initController();
  }

  /// Application lifecycle:
  ///
  /// * Solo / Practice / Endless / Tutorial / offline cup: any interruption
  ///   (background, screen lock, notification shade, focus loss) pauses the
  ///   race behind the pause menu.
  /// * Online races: never paused. The authoritative match keeps running; on
  ///   return the room layer re-syncs the clock and reconnects if needed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null) return;
    if (AppLifecyclePolicy.interruptsRace(state)) {
      c.handleAppInterrupted();
    } else {
      c.handleAppResumed();
    }
    if (mounted) setState(() {});
  }

  /// Android back button / back gesture during a race: open the pause menu
  /// (offline) or the non-freezing "STILL RACING" menu (online); pressing back
  /// again returns to the race.
  bool _onSystemBack() {
    final c = _controller;
    if (!mounted || c == null) return false;
    ref.read(audioServiceProvider).playSfx('click');
    c.togglePause();
    return true;
  }

  @override
  void didUpdateWidget(covariant RaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStage != widget.initialStage) {
      _applyStageTransition(widget.initialStage);
    }
  }

  void _applyStageTransition(AppScreen stage) {
    final c = _controller;
    if (c == null) return;
    _boundStage = stage;
    c.setPaused(stage == AppScreen.pauseMenu);
    if (stage == AppScreen.spectator) {
      c.race.player.eliminated = true;
      c.race.player.body.dead = true;
      c.pushHudNow();
    }
  }

  void _initController() {
    _headlessTicker?.stop();
    _headlessTicker?.dispose();
    _headlessTicker = null;
    _controller?.pauseNotifier.removeListener(_syncKeepScreenOn);
    _controller?.dispose();

    final session = ref.read(raceSessionProvider);
    final profile = ref.read(profileProvider);
    final settings = ref.read(settingsProvider);
    final rawCfg = session.config;
    final cfg =
        widget.initialStage == AppScreen.tutorial &&
            rawCfg.mode != GameMode.tutorial
        ? rawCfg.copyWith(
            mode: GameMode.tutorial,
            mapId: 'first-run',
            rules: RuleSet.classic,
            style: RaceStyle.arcade,
            skills: true,
            aiCount: 1,
            track: TrackLevel.normal,
          )
        : rawCfg;
    final seed = session.seed;

    _boundSeed = seed;
    _boundMapId = rawCfg.mapId;
    _boundMode = rawCfg.mode;
    _boundStage = widget.initialStage;
    _navigatedOut = false;
    _standingsOpen = false;

    final mapId = cfg.mode == GameMode.endless
        ? 'endless-run'
        : cfg.mode == GameMode.tutorial
        ? 'first-run'
        : cfg.mapId;
    final ghost = cfg.mode == GameMode.solo
        ? profile.ghostFor(mapId, cfg.length, cfg.track)
        : null;

    RacePhase? phaseOverride;
    int? lightsOverride;
    if (widget.initialStage == AppScreen.raceCountdown) {
      phaseOverride = RacePhase.countdown;
      lightsOverride = 1;
    } else if (widget.initialStage == AppScreen.raceHud ||
        widget.initialStage == AppScreen.pauseMenu ||
        widget.initialStage == AppScreen.spectator) {
      phaseOverride = RacePhase.racing;
      lightsOverride = 4;
    }

    final controller = RaceController(
      config: cfg,
      seed: seed,
      quality: settings.quality,
      colourAssist: settings.colourAssist,
      outfitId: profile.wornOutfitFor(cfg.characterId).id,
      ghost: ghost,
      audio: ref.read(audioServiceProvider),
      room: cfg.isOnline ? ref.read(roomControllerProvider) : null,
      initialPhaseOverride: phaseOverride,
      initialLightsOverride: lightsOverride,
      startPaused: widget.initialStage == AppScreen.pauseMenu,
      onQualityDrop: (q) {
        if (!mounted) return;
        ref.read(settingsProvider.notifier).setQuality(q);
      },
      onOver: _handleRaceOver,
    );

    if (widget.initialStage == AppScreen.spectator) {
      controller.race.player.eliminated = true;
      controller.race.player.body.dead = true;
      controller.pushHudNow();
    }

    _controller = controller;
    controller.pauseNotifier.addListener(_syncKeepScreenOn);
    _syncKeepScreenOn();

    if (widget.enableFlameCanvas) {
      _game = LutangaiRaceGame(controller: controller);
    } else {
      _game = null;
      _lastTick = Duration.zero;
      _headlessTicker = createTicker((elapsed) {
        if (!mounted) return;
        final dt = _lastTick == Duration.zero
            ? (1 / 60)
            : (elapsed - _lastTick).inMicroseconds / 1000000.0;
        _lastTick = elapsed;
        controller.update(dt);
      })..start();
    }
  }

  Future<void> _handleRaceOver(RaceSummary summary) async {
    if (!mounted || _navigatedOut) return;
    _navigatedOut = true;
    final me = summary.standings.where((s) => s.isPlayer).firstOrNull;
    final won = summary.mode == GameMode.tutorial
        ? (me?.finished ?? true)
        : (me != null &&
              me.position == 1 &&
              (me.finished || summary.mode == GameMode.endless));

    // Persist leaderboard / ghost / stats before leaving the race screen so a
    // quick navigation or kill cannot drop the result.
    await ref.read(raceSessionProvider.notifier).recordRaceSummary(summary);
    if (!mounted) return;
    ref
        .read(navigationProvider.notifier)
        .goTo(won ? AppScreen.victory : AppScreen.results);
  }

  void _restartRace() {
    ref.read(audioServiceProvider).playSfx('click');
    ref.read(raceSessionProvider.notifier).restartCurrentRace();
    setState(_initController);
  }

  void _syncKeepScreenOn() {
    final c = _controller;
    // Keep the display awake while actively racing. Offline pause/menu lets the
    // screen sleep to reduce battery heat; online matches stay awake so guests
    // do not miss host snapshots behind a locked display.
    final awake =
        c != null && (c.isOnline || (!c.paused && !c.menuOpen));
    if (awake == _holdingWake) return;
    _holdingWake = awake;
    unawaited(SystemUi.keepScreenOn(awake));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backRegistry.unregister(_onSystemBack);
    _controller?.pauseNotifier.removeListener(_syncKeepScreenOn);
    if (_holdingWake) {
      _holdingWake = false;
      unawaited(SystemUi.keepScreenOn(false));
    }
    _headlessTicker?.dispose();
    _controller?.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(raceSessionProvider);
    final cfg = session.config;
    final lobby = cfg.isOnline ? ref.watch(lobbyProvider) : null;
    final settings = ref.watch(settingsProvider);

    // Rebuild engine if external session config/seed changes (e.g., Cup next race or restart)
    if (session.seed != _boundSeed ||
        cfg.mapId != _boundMapId ||
        cfg.mode != _boundMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(_initController);
      });
    } else if (widget.initialStage != _boundStage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _applyStageTransition(widget.initialStage));
      });
    }

    final controller = _controller!;
    controller.reducedMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    controller.colourAssist = settings.colourAssist;

    final map = MapCatalog.byId(controller.mapId);
    final short = NonMenuLayout.useCompact(context);
    final touchScale = touchControlScale(MediaQuery.sizeOf(context));

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is! KeyDownEvent) return;
        if (e.logicalKey == LogicalKeyboardKey.escape ||
            e.logicalKey == LogicalKeyboardKey.keyP) {
          controller.togglePause();
          return;
        }
        if (controller.paused || controller.menuOpen) return;

        final digitIdx = <LogicalKeyboardKey>[
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4,
        ].indexOf(e.logicalKey);
        if (digitIdx >= 0) {
          controller.sendEmote(digitIdx);
          return;
        }

        final code = SettingsCatalog.logicalKeyToCode(e.logicalKey);
        final action = settings.actionForCode(code);
        if (action == ControlAction.skill) {
          controller.activateSkill();
        } else if (action == ControlAction.sprint) {
          controller.activateSprint();
        } else if (action == ControlAction.flip) {
          controller.switchGravity();
        }
      },
      child: Scaffold(
        backgroundColor: LutangaiColors.ink,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Interactive Flame Race Canvas or Headless Map Fallback (isolated
            // from HUD rebuilds).
            if (widget.enableFlameCanvas && _game != null)
              GameWidget<LutangaiRaceGame>(game: _game!)
            else
              // Tap anywhere flips gravity on *pointer down* (no tap-up
              // latency); duplicates are filtered by `InputGate`.
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => controller.switchGravity(),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    MapThumb(mapId: map.id),
                    Center(
                      child: ValueListenableBuilder<HudState>(
                        valueListenable: controller.hudNotifier,
                        builder: (_, hud, _) => RunnerSprite(
                          charId: cfg.characterId,
                          pose: hud.phase == RacePhase.lineup
                              ? RunnerPose.ready
                              : hud.dead
                              ? RunnerPose.dead
                              : RunnerPose.run,
                          flipped: controller.race.player.body.g == -1,
                          scale: short ? 2.8 : 3.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Subtle top/bottom vignette for HUD legibility
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      LutangaiColors.ink.withValues(alpha: 0.35),
                      Colors.transparent,
                      Colors.transparent,
                      LutangaiColors.ink.withValues(alpha: 0.35),
                    ],
                    stops: const <double>[0.0, 0.22, 0.78, 1.0],
                  ),
                ),
              ),
            ),

            RepaintBoundary(
              child: ValueListenableBuilder<HudState>(
                valueListenable: controller.hudNotifier,
                builder: (context, hud, _) {
                  final isTutorial =
                      widget.initialStage == AppScreen.tutorial ||
                      cfg.mode == GameMode.tutorial;
                  final runningRivals = hud.field
                      .where(
                        (r) =>
                            !r.eliminated &&
                            !r.finished &&
                            !r.isPlayer,
                      )
                      .toList(growable: false);
                  // Spectate after KO, or after finishing while others still race.
                  final spectating = hud.eliminated ||
                      (hud.finishedPos != null &&
                          !controller.race.over &&
                          runningRivals.isNotEmpty);
                  final paused = controller.paused || controller.menuOpen;
                  final watched =
                      runningRivals
                          .where((r) => r.id == controller.watchId)
                          .firstOrNull ??
                      (runningRivals.isNotEmpty ? runningRivals.first : null);

                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // Main HUD Overlay
                if (!paused)
                  SafeArea(
                    // Immersive gameplay: keep notch side insets, but do not
                    // reserve a large empty bottom band for the system nav bar.
                    bottom: !SystemUi.isHandheld,
                    minimum: SystemUi.isHandheld
                        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
                        : EdgeInsets.zero,
                    child: Padding(
                      padding: EdgeInsets.all(short ? 8 : 18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          // Top: map/mode/difficulty centered ABOVE race status;
                          // lives top-left; pause top-right (stable fixed slots).
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              SizedBox(
                                width: short ? 118 : 168,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: <Widget>[
                                        if (hud.lives != null &&
                                            hud.phase != RacePhase.lineup)
                                          _LivesBadge(
                                            lives: hud.lives!,
                                            maxLives: hud.maxLives,
                                          ),
                                        if (hud.knockIn != null &&
                                            hud.phase == RacePhase.racing)
                                          _RuleChip(
                                            label:
                                                'CUT ${hud.knockIn!.ceil()}s',
                                            danger: hud.knockIn! <= 5.0,
                                          ),
                                        if (hud.chaseGap != null &&
                                            hud.phase == RacePhase.racing)
                                          _RuleChip(
                                            label: 'WALL ${hud.chaseGap}m',
                                            danger: hud.chaseGap! <= 4,
                                          ),
                                        if (hud.ghostGap != null &&
                                            hud.phase == RacePhase.racing)
                                          _RuleChip(
                                            label:
                                                'GHOST ${hud.ghostGap! >= 0 ? '+${hud.ghostGap}' : hud.ghostGap}m',
                                            accent: hud.ghostGap! >= 0,
                                          ),
                                      ],
                                    ),
                                    if (hud.phase != RacePhase.lineup &&
                                        !hud.endless &&
                                        hud.field.length > 1 &&
                                        !(spectating && _standingsOpen)) ...<
                                      Widget
                                    >[
                                      const SizedBox(height: 6),
                                      LiveRaceTracker(
                                        hud: hud,
                                        liveTickListenable:
                                            controller.liveTickNotifier,
                                        compact: short,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Text(
                                          '${session.label != null ? '${session.label} · ' : ''}${map.name}'
                                          '${cfg.track != TrackLevel.normal ? ' · ${cfg.track.label}' : ''}'
                                          '${cfg.style == RaceStyle.gravity ? ' · Classic Gravity' : ''}',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontFamily: LutangaiFonts.display,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            fontStyle: FontStyle.italic,
                                            color: LutangaiColors.text,
                                            shadows: <Shadow>[
                                              Shadow(
                                                offset: Offset(1, 1),
                                                color: LutangaiColors.ink,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        _HudCluster(
                                          hud: hud,
                                          short: short,
                                          liveTickListenable:
                                              controller.liveTickNotifier,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: short ? 100 : 156,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: <Widget>[
                                    if (lobby != null && lobby.reconnecting)
                                      const Padding(
                                        padding: EdgeInsets.only(right: 6),
                                        child: _StatusChip(
                                          label: 'RECONNECTING…',
                                          color: LutangaiColors.danger,
                                        ),
                                      )
                                    else if (lobby != null &&
                                        lobby.away.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: _StatusChip(
                                          label: '${lobby.away.length} AWAY',
                                          color: LutangaiColors.accent,
                                        ),
                                      )
                                    else if (lobby != null &&
                                        lobby.ping != null)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: _StatusChip(
                                          label: '${lobby.ping} MS',
                                          color:
                                              lobby.quality ==
                                                  ConnectionQuality.poor
                                              ? LutangaiColors.danger
                                              : lobby.quality ==
                                                    ConnectionQuality.fair
                                              ? LutangaiColors.accent
                                              : LutangaiColors.success,
                                        ),
                                      ),
                                    if (hud.shielded)
                                      const Padding(
                                        padding: EdgeInsets.only(right: 6),
                                        child: _StatusChip(
                                          label: 'SHIELD',
                                          color: LutangaiColors.shield,
                                        ),
                                      ),
                                    Semantics(
                                      button: true,
                                      label: cfg.isOnline
                                          ? 'Race menu'
                                          : 'Pause',
                                      child: InkWell(
                                        key: const ValueKey<String>(
                                          'pause-button',
                                        ),
                                        onTap: () => controller.setPaused(true),
                                        child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: ColoredBox(
                                            color: LutangaiColors.ink
                                                .withValues(alpha: 0.85),
                                            child: const Center(
                                              child: Icon(
                                                Icons.pause,
                                                color: LutangaiColors.text,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (isTutorial && hud.lesson != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _LessonCard(
                                lesson: hud.lesson!,
                                onPrev: hud.lesson!.index > 0
                                    ? () =>
                                          controller.advanceTutorialLesson(-1)
                                    : null,
                                onNext:
                                    hud.lesson!.index <
                                        TutorialLessons.all.length - 1
                                    ? () =>
                                          controller.advanceTutorialLesson(1)
                                    : controller.endNow,
                              ),
                            ),

                          // Center Stage: LiveTracker + StartSequence (Intro / Countdown / GO) or Banners / Callouts
                          Expanded(
                            child: IgnorePointer(
                              child: SizedBox.expand(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: <Widget>[
                                  if (!spectating &&
                                      (hud.phase == RacePhase.lineup ||
                                          hud.phase == RacePhase.countdown ||
                                          (hud.phase == RacePhase.racing &&
                                              !controller.demo &&
                                              hud.time < 0.7)))
                                    StartSequenceOverlay(hud: hud)
                                  else if (hud.finishedPos != null &&
                                      hud.banner != null &&
                                      !hud.eliminated)
                                    Positioned(
                                      top: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 6,
                                        ),
                                        color: LutangaiColors.ink.withValues(
                                          alpha: 0.88,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            Text(
                                              hud.banner!.text,
                                              style: TextStyle(
                                                fontFamily:
                                                    LutangaiFonts.display,
                                                fontSize: hud.banner!.big
                                                    ? 36
                                                    : 22,
                                                fontWeight: FontWeight.w900,
                                                fontStyle: FontStyle.italic,
                                                color: hud.banner!.isAccent
                                                    ? LutangaiColors.accent
                                                    : LutangaiColors.text,
                                              ),
                                            ),
                                            if (hud.banner!.sub != null)
                                              Text(
                                                hud.banner!.sub!,
                                                style: const TextStyle(
                                                  fontFamily:
                                                      LutangaiFonts.mono,
                                                  fontSize: 12,
                                                  color: LutangaiColors.muted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else if (spectating &&
                                      hud.banner != null &&
                                      hud.banner!.text == 'KNOCKED OUT')
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Text(
                                          'KNOCKED OUT',
                                          style: TextStyle(
                                            fontFamily: LutangaiFonts.display,
                                            fontSize: short ? 46 : 72,
                                            height: 0.9,
                                            fontWeight: FontWeight.w900,
                                            fontStyle: FontStyle.italic,
                                            color: LutangaiColors.danger,
                                            shadows: const <Shadow>[
                                              Shadow(
                                                offset: Offset(4, 4),
                                                color: LutangaiColors.ink,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          color: LutangaiColors.ink.withValues(
                                            alpha: 0.85,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          child: Text(
                                            watched != null
                                                ? 'Watching ${watched.name}'
                                                : 'Spectating runners',
                                            style: const TextStyle(
                                              fontFamily: LutangaiFonts.sans,
                                              fontWeight: FontWeight.w600,
                                              color: LutangaiColors.text,
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else if (spectating)
                                    Positioned(
                                      top: 12,
                                      child: Container(
                                        color: LutangaiColors.ink.withValues(
                                          alpha: 0.85,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 5,
                                        ),
                                        child: Text(
                                          watched != null
                                              ? 'SPECTATING · ${watched.name}'
                                              : 'SPECTATING',
                                          style: const TextStyle(
                                            fontFamily: LutangaiFonts.display,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            fontStyle: FontStyle.italic,
                                            color: LutangaiColors.muted,
                                          ),
                                        ),
                                      ),
                                    )
                                  else if (hud.banner != null)
                                    Positioned(
                                      top: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 6,
                                        ),
                                        color: LutangaiColors.ink.withValues(
                                          alpha: 0.88,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            Text(
                                              hud.banner!.text,
                                              style: TextStyle(
                                                fontFamily:
                                                    LutangaiFonts.display,
                                                fontSize: hud.banner!.big
                                                    ? 36
                                                    : 22,
                                                fontWeight: FontWeight.w900,
                                                fontStyle: FontStyle.italic,
                                                color: hud.banner!.isDanger
                                                    ? LutangaiColors.danger
                                                    : hud.banner!.isAccent
                                                    ? LutangaiColors.accent
                                                    : LutangaiColors.text,
                                              ),
                                            ),
                                            if (hud.banner!.sub != null)
                                              Text(
                                                hud.banner!.sub!,
                                                style: const TextStyle(
                                                  fontFamily:
                                                      LutangaiFonts.mono,
                                                  fontSize: 12,
                                                  color: LutangaiColors.muted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  // Centered arcade banners (CHECKPOINT / RESPAWN)
                                  // sit below the Race Status Panel, not near Pause.
                                  if (hud.dead &&
                                      !hud.eliminated &&
                                      !spectating)
                                    Positioned(
                                      top: 10,
                                      child: _ArcadeSkewBanner(
                                        key: const ValueKey<String>(
                                          'respawn-banner',
                                        ),
                                        text:
                                            'RESPAWN ${hud.respawnIn.toStringAsFixed(1)}s',
                                        color: LutangaiColors.danger,
                                        textColor: LutangaiColors.ink,
                                      ),
                                    )
                                  else if (hud.callout != null && !spectating)
                                    Positioned(
                                      top: hud.banner != null ? 72 : 10,
                                      child: _ArcadeSkewBanner(
                                        text: hud.callout!.text,
                                        color: hud.callout!.tone == 'good'
                                            ? LutangaiColors.success
                                            : hud.callout!.tone == 'bad'
                                            ? LutangaiColors.danger
                                            : LutangaiColors.accent,
                                        textColor: hud.callout!.tone == 'bad'
                                            ? LutangaiColors.text
                                            : LutangaiColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Spectator Bar (when eliminated)
                          if (spectating)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _SpectatorControls(
                                watched: watched,
                                canStep: runningRivals.length > 1,
                                standingsOpen: _standingsOpen,
                                raceOver: hud.phase == RacePhase.over ||
                                    controller.race.over,
                                onStep: (delta) {
                                  if (runningRivals.isEmpty) return;
                                  final cur = watched == null
                                      ? 0
                                      : runningRivals.indexOf(watched);
                                  final next =
                                      (cur + delta + runningRivals.length) %
                                      runningRivals.length;
                                  setState(() {
                                    controller.watchId = runningRivals[next].id;
                                  });
                                },
                                onToggleStandings: () => setState(
                                  () => _standingsOpen = !_standingsOpen,
                                ),
                                // Never force Final Standings while rivals race.
                                onResults: null,
                                onQuit: () {
                                  controller.audio?.stopMusic();
                                  if (cfg.isOnline) {
                                    unawaited(
                                      ref
                                          .read(lobbyProvider.notifier)
                                          .retireAndLeave(),
                                    );
                                  }
                                  if (isTutorial) {
                                    ref
                                        .read(profileProvider.notifier)
                                        .markSeen('first-run');
                                  }
                                  ref
                                      .read(navigationProvider.notifier)
                                      .goTo(AppScreen.mainMenu);
                                },
                              ),
                            ),

                          // Bottom bar: LessonCard / Progress / Emotes + Sprint / Skill / Flip controls
                          Row(
                            textDirection: settings.leftHanded
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    if (!isTutorial &&
                                        cfg.mode != GameMode.practice &&
                                        !spectating &&
                                        hud.canEmote)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: _EmoteBar(
                                          compact: short,
                                          charId: cfg.characterId,
                                          onPick: controller.sendEmote,
                                        ),
                                      ),
                                    if (hud.phase == RacePhase.racing &&
                                        hud.hintTitle != null)
                                      Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        color: LutangaiColors.ink.withValues(
                                          alpha: 0.85,
                                        ),
                                        child: Text.rich(
                                          TextSpan(
                                            children: <InlineSpan>[
                                              TextSpan(
                                                text: hud.hintTitle!,
                                                style: const TextStyle(
                                                  fontFamily:
                                                      LutangaiFonts.sans,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: LutangaiColors.accent,
                                                ),
                                              ),
                                              if (hud.hintText != null)
                                                TextSpan(
                                                  text: ' · ${hud.hintText!}',
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        LutangaiFonts.sans,
                                                    fontSize: 12,
                                                    color: LutangaiColors.text,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    if (!hud.endless &&
                                        hud.phase != RacePhase.lineup)
                                      RaceProgressBar(
                                        key: ValueKey<RaceController>(
                                          controller,
                                        ),
                                        hud: hud,
                                        liveTickListenable:
                                            controller.liveTickNotifier,
                                      ),
                                  ],
                                ),
                              ),
                              if (hud.phase == RacePhase.racing &&
                                  !spectating &&
                                  hud.finishedPos == null &&
                                  !hud.eliminated)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Row(
                                    // FLIP always sits on the thumb-side edge:
                                    // right edge normally, left edge when
                                    // left-handed.
                                    textDirection: settings.leftHanded
                                        ? TextDirection.rtl
                                        : TextDirection.ltr,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: <Widget>[
                                      if (hud.skills &&
                                          hud.unlockedSkill) ...<Widget>[
                                        Opacity(
                                          opacity:
                                              hud.skill != null &&
                                                  !hud.knockedUp
                                              ? 1.0
                                              : 0.45,
                                          child: _ActionButton(
                                            buttonKey: const ValueKey<String>(
                                              'skill-button',
                                            ),
                                            width: 78 * touchScale,
                                            height: 58 * touchScale,
                                            haptics: settings.haptics,
                                            label: 'SKILL',
                                            sub: hud.skill == null
                                                ? 'ORB'
                                                : (hud.skillTarget ??
                                                      hud.skill!.name),
                                            color: hud.skill != null
                                                ? LutangaiColors.shield
                                                : LutangaiColors.surface,
                                            textColor: hud.skill != null
                                                ? LutangaiColors.ink
                                                : LutangaiColors.text,
                                            onTap: controller.activateSkill,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      if (hud.unlockedSprint) ...<Widget>[
                                        Opacity(
                                          opacity:
                                              (hud.sprintReady || hud.sprinting)
                                              ? 1.0
                                              : 0.55,
                                          child: _ActionButton(
                                            buttonKey: const ValueKey<String>(
                                              'sprint-button',
                                            ),
                                            width: 78 * touchScale,
                                            height: 58 * touchScale,
                                            haptics: settings.haptics,
                                            label: hud.overdriveReady
                                                ? 'OVERDRIVE'
                                                : 'SPRINT',
                                            sub: hud.overdrive
                                                ? 'MAX!'
                                                : hud.sprinting
                                                ? 'ACTIVE'
                                                : '${(hud.meter * 100).round()}%',
                                            color:
                                                hud.overdriveReady ||
                                                    hud.overdrive
                                                ? LutangaiColors.shield
                                                : LutangaiColors.accent,
                                            onTap: controller.activateSprint,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      _ActionButton(
                                        buttonKey: const ValueKey<String>(
                                          'flip-button',
                                        ),
                                        // Primary control: larger than the
                                        // arcade extras and scaled with the
                                        // screen so it is easy to hit with a
                                        // thumb on any device.
                                        width: 104 * touchScale,
                                        height: 76 * touchScale,
                                        haptics: settings.haptics,
                                        label: 'FLIP',
                                        sub: SystemUi.isHandheld
                                            ? 'TAP'
                                            : settings
                                                .primaryKeyLabel(
                                                  ControlAction.flip,
                                                )
                                                .toUpperCase(),
                                        color: LutangaiColors.surfaceHi,
                                        textColor: LutangaiColors.text,
                                        onTap: controller.switchGravity,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                // Slide-out Standings Panel while spectating
                if (spectating && _standingsOpen)
                  Positioned(
                    top: 56,
                    right: 16,
                    bottom: 84,
                    width: 280,
                    child: Container(
                      color: LutangaiColors.ink.withValues(alpha: 0.94),
                      child: Column(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: LutangaiColors.surface,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Text(
                                  (hud.phase == RacePhase.over ||
                                          controller.race.over)
                                      ? 'FINAL STANDINGS'
                                      : 'LIVE FIELD',
                                  style: const TextStyle(
                                    fontFamily: LutangaiFonts.display,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    fontStyle: FontStyle.italic,
                                    color: LutangaiColors.text,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      setState(() => _standingsOpen = false),
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: LutangaiColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.builder(
                              itemCount: hud.field.length,
                              itemBuilder: (_, i) {
                                final r = hud.field[i];
                                return InkWell(
                                  onTap: (!r.eliminated && !r.isPlayer)
                                      ? () => setState(
                                          () => controller.watchId = r.id,
                                        )
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        SizedBox(
                                          width: 24,
                                          child: Text(
                                            '${i + 1}',
                                            style: const TextStyle(
                                              fontFamily: LutangaiFonts.display,
                                              fontSize: 18,
                                              fontWeight: FontWeight.w900,
                                              fontStyle: FontStyle.italic,
                                              color: LutangaiColors.muted,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            r.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: r.eliminated
                                                  ? LutangaiColors.muted
                                                  : LutangaiColors.text,
                                              decoration: r.eliminated
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          r.finished
                                              ? 'Finished'
                                              : r.eliminated
                                              ? 'Out'
                                              : '${(r.progress * 100).round()}%',
                                          style: TextStyle(
                                            fontFamily: LutangaiFonts.mono,
                                            fontSize: 12,
                                            color: r.finished
                                                ? LutangaiColors.success
                                                : r.eliminated
                                                ? LutangaiColors.danger
                                                : LutangaiColors.accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (kDebugMode)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<RuntimePerfSnapshot>(
                        valueListenable: controller.perfNotifier,
                        builder: (_, perf, _) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          color: LutangaiColors.ink.withValues(alpha: 0.82),
                          child: Text(
                            'FPS ${perf.fps} · AVG ${perf.avgFrameMs.toStringAsFixed(1)}ms · '
                            'MAX ${perf.maxFrameMs.toStringAsFixed(1)}ms · '
                            'P ${perf.particles} · FX ${perf.skillFx} · '
                            'NET S${perf.netSnapshotQueue}/I${perf.netInputQueue} · '
                            'SFX ${perf.audioLiveSfx}',
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 10,
                              color: LutangaiColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Pause Menu Overlay
                if (paused)
                  Container(
                    color: LutangaiColors.ink.withValues(alpha: 0.9),
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            cfg.isOnline ? 'STILL RACING' : 'PAUSED',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: LutangaiFonts.display,
                              fontSize: short ? 42 : 58,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              color: LutangaiColors.text,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ArcadeButton(
                            label: cfg.isOnline ? 'Back to race' : 'Resume',
                            size: ArcadeButtonSize.lg,
                            onPressed: () => controller.setPaused(false),
                          ),
                          const SizedBox(height: 10),
                          if (!cfg.isOnline) ...<Widget>[
                            ArcadeButton(
                              label: 'Restart · new track',
                              variant: ArcadeButtonVariant.secondary,
                              onPressed: _restartRace,
                            ),
                            const SizedBox(height: 10),
                          ],
                          ArcadeButton(
                            label: cfg.isOnline ? 'Leave race' : 'Quit to menu',
                            variant: ArcadeButtonVariant.ghost,
                            onPressed: () {
                              controller.audio?.stopMusic();
                              if (cfg.isOnline) {
                                unawaited(
                                  ref
                                      .read(lobbyProvider.notifier)
                                      .retireAndLeave(),
                                );
                              }
                              if (isTutorial) {
                                ref
                                    .read(profileProvider.notifier)
                                    .markSeen('first-run');
                              }
                              ref
                                  .read(navigationProvider.notifier)
                                  .goTo(AppScreen.mainMenu);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HudCluster extends StatelessWidget {
  const _HudCluster({
    required this.hud,
    required this.short,
    required this.liveTickListenable,
  });

  final HudState hud;
  final bool short;
  final ValueListenable<LiveTick> liveTickListenable;

  static const _tabular = <FontFeature>[FontFeature.tabularFigures()];

  Widget _slot(double width, Alignment align, Widget child) {
    return SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Fixed slot widths keep position/time/speed updates from shifting the
    // cluster (and the pause button) as digits change. FittedBox inside each
    // slot prevents overflow on very narrow phones.
    final posW = short ? 78.0 : 96.0;
    final timeW = short ? 96.0 : 118.0;
    final speedW = short ? 70.0 : 84.0;
    return ValueListenableBuilder<LiveTick>(
      valueListenable: liveTickListenable,
      builder: (context, tick, _) {
        final leftCount = tick.field.where((r) => !r.eliminated).length;
        return Container(
          key: const ValueKey<String>('race-status-panel'),
          padding: EdgeInsets.symmetric(
            horizontal: short ? 8 : 14,
            vertical: short ? 4 : 6,
          ),
          color: LutangaiColors.ink.withValues(alpha: 0.82),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!hud.endless && tick.racers > 1)
                _slot(
                  posW,
                  Alignment.centerLeft,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: <Widget>[
                      Text(
                        '${tick.position}${ordinal(tick.position)}',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: short ? 22 : 30,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          fontFeatures: _tabular,
                          color: tick.position == 1
                              ? LutangaiColors.accent
                              : LutangaiColors.text,
                        ),
                      ),
                      Text(
                        ' / ${tick.racers}',
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 12,
                          fontFeatures: _tabular,
                          color: LutangaiColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              _slot(
                timeW,
                Alignment.center,
                Text(
                  hud.endless
                      ? '${tick.distance} m'
                      : formatRaceTime(tick.time),
                  style: TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: short ? 18 : 24,
                    fontWeight: FontWeight.w700,
                    fontFeatures: _tabular,
                    color: LutangaiColors.text,
                  ),
                ),
              ),
              _slot(
                speedW,
                Alignment.centerRight,
                Text(
                  hud.endless && tick.racers > 1
                      ? '$leftCount left'
                      : '${tick.kmh} km/h',
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 12,
                    fontFeatures: _tabular,
                    color: LutangaiColors.accent,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LivesBadge extends StatelessWidget {
  const _LivesBadge({required this.lives, required this.maxLives});
  final int lives;
  final int maxLives;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: LutangaiColors.ink.withValues(alpha: 0.8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < maxLives; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 4),
            Icon(
              Icons.favorite,
              size: 16,
              color: i < lives ? LutangaiColors.danger : LutangaiColors.surface,
            ),
          ],
        ],
      ),
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({
    required this.label,
    this.danger = false,
    this.accent = false,
  });

  final String label;
  final bool danger;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: LutangaiColors.ink.withValues(alpha: 0.82),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: LutangaiFonts.mono,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: danger
              ? LutangaiColors.danger
              : accent
              ? LutangaiColors.accent
              : LutangaiColors.text,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      color: color,
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: LutangaiFonts.mono,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: LutangaiColors.ink,
        ),
      ),
    );
  }
}

/// Angular arcade callout matching CHECKPOINT! (skewed trapezoid banner).
class _ArcadeSkewBanner extends StatelessWidget {
  const _ArcadeSkewBanner({
    super.key,
    required this.text,
    required this.color,
    required this.textColor,
  });

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final short = NonMenuLayout.useCompact(context);
    return IgnorePointer(
      child: Transform(
        transform: Matrix4.skewX(-0.18),
        alignment: Alignment.center,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: short ? 16 : 22,
            vertical: short ? 5 : 6,
          ),
          color: color,
          child: Transform(
            transform: Matrix4.skewX(0.18),
            alignment: Alignment.center,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: short ? 20 : 24,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scale factor for on-screen touch controls: grows gently with the shortest
/// screen side so thumbs have a big target on tablets while phones keep the
/// HUD uncluttered. Clamped so the controls never dominate or vanish.
double touchControlScale(Size size) =>
    (size.shortestSide / 400.0).clamp(0.9, 1.25).toDouble();

/// On-screen control button that fires on **pointer down** (no tap-up delay),
/// shows a pressed state, gives haptic feedback, and is announced to screen
/// readers as a button.
class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.label,
    required this.sub,
    required this.color,
    this.textColor = LutangaiColors.ink,
    required this.onTap,
    this.width = 78,
    this.height = 58,
    this.haptics = false,
    this.buttonKey,
  });

  final String label;
  final String sub;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;
  final double width;
  final double height;
  final bool haptics;
  final Key? buttonKey;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _pressed = false;
  int _lastHapticMs = 0;

  void _down(PointerDownEvent _) {
    // Apply gameplay input FIRST so rapid mash stays responsive even if the
    // visual/haptic path is busy.
    widget.onTap();
    if (widget.haptics) {
      final now = DateTime.now().millisecondsSinceEpoch;
      // Haptics on every pointer-down hitch mid-range Androids when FLIP is
      // mashed — throttle to ~1 per 55 ms.
      if (now - _lastHapticMs >= 55) {
        _lastHapticMs = now;
        try {
          HapticFeedback.selectionClick();
        } catch (_) {}
      }
    }
    if (!_pressed && mounted) {
      setState(() => _pressed = true);
    } else {
      _pressed = true;
    }
  }

  void _release([PointerEvent? _]) {
    if (_pressed && mounted) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final labelSize = (widget.height * 0.29).clamp(15.0, 26.0).toDouble();
    return Semantics(
      button: true,
      label: '${widget.label} ${widget.sub}',
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Listener(
        key: widget.buttonKey,
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: Transform.scale(
          scale: _pressed ? 0.96 : 1.0,
          child: Container(
            width: widget.width,
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            color: _pressed
                ? Color.lerp(widget.color, Colors.white, 0.18)
                : widget.color,
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontFamily: LutangaiFonts.display,
                      fontSize: labelSize,
                      height: 1.0,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      color: widget.textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.sub,
                    style: TextStyle(
                      fontFamily: LutangaiFonts.mono,
                      fontSize: 10,
                      height: 1.0,
                      fontWeight: FontWeight.w700,
                      color: widget.textColor.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Arcade emote picker. On short landscape screens (phones) the five phrases
/// would crowd the track, so they collapse behind a single EMOTE chip that
/// expands on tap and collapses again after a pick. Roomy screens show the
/// phrases inline as before.
class _EmoteBar extends StatefulWidget {
  const _EmoteBar({
    required this.charId,
    required this.onPick,
    this.compact = false,
  });
  final String charId;
  final ValueChanged<int> onPick;
  final bool compact;

  @override
  State<_EmoteBar> createState() => _EmoteBarState();
}

class _EmoteBarState extends State<_EmoteBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final ch = CharacterCatalog.byId(widget.charId);
    final words = <String>[
      ch.taunt,
      for (var i = 1; i < EmoteCatalog.all.length; i++)
        EmoteCatalog.all[i].label,
    ];

    Widget chip(String text, VoidCallback onTap, {Key? key}) => InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        color: LutangaiColors.ink.withValues(alpha: 0.82),
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: LutangaiFonts.mono,
            fontSize: 11,
            color: LutangaiColors.text,
          ),
        ),
      ),
    );

    final phrases = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: <Widget>[
        for (var i = 0; i < words.length; i++)
          chip(words[i], () {
            widget.onPick(i);
            if (widget.compact) setState(() => _open = false);
          }),
      ],
    );

    if (!widget.compact) return phrases;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        chip(
          _open ? 'EMOTE ×' : 'EMOTE',
          () => setState(() => _open = !_open),
          key: const ValueKey<String>('emote-toggle'),
        ),
        if (_open) ...<Widget>[
          const SizedBox(width: 6),
          Flexible(child: phrases),
        ],
      ],
    );
  }
}

/// Compact tutorial strip pinned under the top HUD so it never covers the
/// floor/ceiling play corridor. Expands on demand for longer copy.
class _LessonCard extends StatefulWidget {
  const _LessonCard({required this.lesson, this.onPrev, required this.onNext});

  final LessonInfo lesson;
  final VoidCallback? onPrev;
  final VoidCallback onNext;

  @override
  State<_LessonCard> createState() => _LessonCardState();
}

class _LessonCardState extends State<_LessonCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _LessonCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lesson.index != widget.lesson.index) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final short = NonMenuLayout.useCompact(context);
    final lesson = widget.lesson;
    return Material(
      color: Colors.transparent,
      child: Container(
        key: ValueKey<String>('lesson-strip-${lesson.index}'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: short ? 8 : 12,
          vertical: short ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: LutangaiColors.ink.withValues(alpha: 0.88),
          border: const Border(
            bottom: BorderSide(color: LutangaiColors.accent, width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (widget.onPrev != null)
                  IconButton(
                    onPressed: widget.onPrev,
                    icon: const Icon(Icons.chevron_left, size: 18),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
                Expanded(
                  child: Text(
                    'L${lesson.index + 1}/${lesson.total} · ${lesson.title.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: LutangaiFonts.display,
                      fontSize: short ? 12 : 14,
                      fontWeight: FontWeight.w800,
                      fontStyle: FontStyle.italic,
                      color: LutangaiColors.accent,
                    ),
                  ),
                ),
                if (lesson.goal != null) ...<Widget>[
                  Icon(
                    lesson.done
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 14,
                    color: lesson.done
                        ? LutangaiColors.success
                        : LutangaiColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      lesson.goal!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: LutangaiFonts.mono,
                        fontSize: 10,
                        color: lesson.done
                            ? LutangaiColors.success
                            : LutangaiColors.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _expanded ? 'Hide' : 'Info',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                TextButton(
                  onPressed: widget.onNext,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    lesson.index + 1 >= lesson.total ? 'Finish' : 'Next',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            if (_expanded) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                lesson.text,
                style: TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: short ? 11 : 12,
                  height: 1.25,
                  color: LutangaiColors.text,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SpectatorControls extends StatelessWidget {
  const _SpectatorControls({
    required this.watched,
    required this.canStep,
    required this.standingsOpen,
    required this.raceOver,
    required this.onStep,
    required this.onToggleStandings,
    required this.onResults,
    required this.onQuit,
  });

  final HudRacer? watched;
  final bool canStep;
  final bool standingsOpen;
  final bool raceOver;
  final ValueChanged<int> onStep;
  final VoidCallback onToggleStandings;
  final VoidCallback? onResults;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final status = watched == null
        ? 'Waiting…'
        : watched!.finished
        ? 'Finished'
        : watched!.eliminated
        ? 'Out'
        : watched!.dead
        ? 'Respawning'
        : 'Racing';
    final charName =
        watched == null ? null : CharacterCatalog.byId(watched!.charId).name;
    final placeBit = watched?.place != null ? 'P${watched!.place}' : null;
    final livesBit = watched?.lives != null
        ? '${watched!.lives}❤'
        : null;
    final meta = <String>[
      ?charName,
      if (watched?.isHuman == true) 'Human' else if (watched != null) 'AI',
      status,
      ?placeBit,
      ?livesBit,
      if (watched != null &&
          !watched!.finished &&
          !watched!.eliminated)
        '${(watched!.progress * 100).clamp(0, 99).round()}%',
    ].join(' · ');
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: <Widget>[
        Container(
          color: LutangaiColors.ink.withValues(alpha: 0.9),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextButton(
                onPressed: canStep ? () => onStep(-1) : null,
                child: const Text('PREV'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      watched?.name ?? 'Leader',
                      style: TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        color: watched?.color ?? LutangaiColors.text,
                      ),
                    ),
                    Text(
                      meta,
                      style: const TextStyle(
                        fontFamily: LutangaiFonts.mono,
                        fontSize: 10,
                        color: LutangaiColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: canStep ? () => onStep(1) : null,
                child: const Text('NEXT'),
              ),
            ],
          ),
        ),
        ArcadeButton(
          label: 'Standings',
          variant: standingsOpen
              ? ArcadeButtonVariant.primary
              : ArcadeButtonVariant.secondary,
          size: ArcadeButtonSize.sm,
          onPressed: onToggleStandings,
        ),
        if (onResults != null && raceOver)
          ArcadeButton(
            label: 'See results',
            size: ArcadeButtonSize.sm,
            onPressed: onResults,
          ),
        ArcadeButton(
          label: 'Quit',
          variant: ArcadeButtonVariant.ghost,
          size: ArcadeButtonSize.sm,
          onPressed: onQuit,
        ),
      ],
    );
  }
}
