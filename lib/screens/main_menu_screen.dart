import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../core/theme.dart';
import '../models/character_model.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../maps/map_catalog.dart';
import '../providers/app_providers.dart';
import '../services/browser_fullscreen.dart';
import '../services/system_ui_service.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/menu_race_demo.dart';
import '../widgets/profile_drawer.dart';
import '../widgets/runner_sprite.dart';
import '../widgets/settings_drawer.dart';

/// Main Menu ported from `8PxSgDhfnLQN2eJAP1djZ4.frame/index.tsx` + `MobileMenu.tsx`.
class MainMenuScreen extends ConsumerStatefulWidget {
  const MainMenuScreen({super.key});

  @override
  ConsumerState<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends ConsumerState<MainMenuScreen> {
  String? _drawer; // 'profile' | 'settings'
  bool _raceExpanded = false;
  /// Web-style single selection highlight (only one item yellow at a time).
  String _selectedKey = 'race';

  void _openDrawer(String target) {
    ref.read(audioServiceProvider).playSfx('click');
    setState(() => _drawer = _drawer == target ? null : target);
  }

  void _closeDrawer() => setState(() => _drawer = null);

  void _navigate(AppScreen screen) {
    ref.read(audioServiceProvider).playSfx('click');
    ref.read(navigationProvider.notifier).goTo(screen);
  }

  void _startDaily() {
    ref.read(audioServiceProvider).playSfx('click');
    ref.read(raceSessionProvider.notifier).startDaily();
    ref.read(navigationProvider.notifier).goTo(AppScreen.raceIntro);
  }

  void _startTutorial() {
    ref.read(audioServiceProvider).playSfx('click');
    ref.read(raceSessionProvider.notifier).startTutorial();
    ref.read(navigationProvider.notifier).goTo(AppScreen.tutorial);
  }

  void _startLast() {
    final profile = ref.read(profileProvider);
    final last = profile.last;
    if (last == null) return;
    ref.read(audioServiceProvider).playSfx('click');
    final cfg = ref
        .read(raceSessionProvider)
        .config
        .copyWith(
          mode: last.mode,
          mapId: last.mapId,
          length: last.length,
          rules: last.mode == GameMode.endless
              ? RuleSet.elimination
              : RuleSet.classic,
          characterId: profile.charId,
          nickname: profile.nickname,
        );
    ref.read(raceSessionProvider.notifier).startConfiguredRace(cfg);
    ref.read(navigationProvider.notifier).goTo(AppScreen.raceIntro);
  }

  @override
  Widget build(BuildContext context) {
    final nav = ref.watch(navigationProvider);
    final profile = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);
    final runner = CharacterCatalog.byId(profile.charId);
    final outfit = profile.wornOutfitFor(runner.id);
    final short = isShortLandscape(context);
    final dailyDone = profile.isDailyDoneToday;

    // Mobile-only: match the web left-rail + preview stage (Image 5).
    // Web/desktop keep the existing Phase 11 arcade layout below.
    if (SystemUi.isHandheld) {
      return Scaffold(
        backgroundColor: LutangaiColors.ink,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildHandheldMenu(
              nav: nav,
              profile: profile,
              runner: runner,
              outfit: outfit,
              short: short,
              dailyDone: dailyDone,
            ),
            if (_drawer != null) ..._buildDrawers(context),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Ambient menu key art backdrop
          Opacity(
            opacity: 0.25,
            child: Image.asset(
              LutangaiAssets.menuBackground,
              fit: BoxFit.cover,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: <Color>[
                  LutangaiColors.ink.withValues(alpha: 0.94),
                  LutangaiColors.ink.withValues(alpha: 0.78),
                  LutangaiColors.ink.withValues(alpha: 0.65),
                ],
              ),
            ),
          ),

          // Main landscape layout: left menu rail + right runner stage + bottom utility bar
          SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: short ? 20 : 40,
                vertical: short ? 12 : 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (nav.welcomeNotice)
                    _WelcomeNotice(
                      tutorialDone: profile.tutorialDone,
                      onReplayTutorial: () {
                        ref.read(navigationProvider.notifier).dismissWelcome();
                        _startTutorial();
                      },
                      onDismiss: () => ref
                          .read(navigationProvider.notifier)
                          .dismissWelcome(),
                    ),
                  // Top header row: Logo + quick audio/settings/profile pills
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: LutangaiLogo(
                            size: short ? LogoSize.sm : LogoSize.md,
                            showTagline: !short,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (BrowserFullscreen.isSupported) ...<Widget>[
                            _TopIconChip(
                              icon: BrowserFullscreen.isActive
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              label: BrowserFullscreen.isActive
                                  ? 'Window'
                                  : 'Fullscreen',
                              onTap: () async {
                                ref
                                    .read(audioServiceProvider)
                                    .playSfx('click');
                                if (BrowserFullscreen.isActive) {
                                  await BrowserFullscreen.exit();
                                } else {
                                  await BrowserFullscreen.enter();
                                }
                                if (mounted) setState(() {});
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          _TopIconChip(
                            icon: settings.soundEnabled
                                ? Icons.volume_up
                                : Icons.volume_off,
                            label: settings.soundEnabled ? 'Sound' : 'Muted',
                            onTap: () => ref
                                .read(settingsProvider.notifier)
                                .toggleSound(),
                          ),
                          const SizedBox(width: 8),
                          _TopIconChip(
                            icon: Icons.tune,
                            label: 'Settings',
                            onTap: () => _openDrawer('settings'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: short ? 10 : 20),

                  // Body row: Left navigation column + Right runner showcase
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        // Left Navigation Rail
                        Expanded(
                          flex: short ? 6 : 5,
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (!_raceExpanded) ...<Widget>[
                                  ArcadeButton(
                                    label: 'Race',
                                    variant: ArcadeButtonVariant.primary,
                                    size: short
                                        ? ArcadeButtonSize.md
                                        : ArcadeButtonSize.lg,
                                    trailing: const Icon(
                                      Icons.chevron_right,
                                      color: LutangaiColors.ink,
                                    ),
                                    onPressed: () {
                                      ref
                                          .read(audioServiceProvider)
                                          .playSfx('click');
                                      setState(() => _raceExpanded = true);
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                  ArcadeButton(
                                    label: 'Online / LAN',
                                    variant: ArcadeButtonVariant.primary,
                                    size: short
                                        ? ArcadeButtonSize.md
                                        : ArcadeButtonSize.lg,
                                    trailing: const Icon(
                                      Icons.wifi_tethering,
                                      color: LutangaiColors.ink,
                                    ),
                                    onPressed: () =>
                                        _navigate(AppScreen.multiplayerMenu),
                                  ),
                                  const SizedBox(height: 8),
                                  _DailyRunTile(
                                    done: dailyDone,
                                    streak: profile.daily.streak,
                                    onPressed: _startDaily,
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: <Widget>[
                                      _SecondaryLink(
                                        icon: Icons.map_outlined,
                                        label: 'Maps',
                                        onTap: () =>
                                            _navigate(AppScreen.mapSelect),
                                      ),
                                      _SecondaryLink(
                                        icon: Icons.directions_run,
                                        label: 'Runners',
                                        onTap: () => _navigate(
                                          AppScreen.characterSelect,
                                        ),
                                      ),
                                      _SecondaryLink(
                                        icon: Icons.leaderboard_outlined,
                                        label: 'Records',
                                        onTap: () =>
                                            _navigate(AppScreen.leaderboards),
                                      ),
                                      _SecondaryLink(
                                        icon: Icons.school_outlined,
                                        label: 'Tutorial',
                                        onTap: _startTutorial,
                                      ),
                                      _SecondaryLink(
                                        icon: Icons.info_outline,
                                        label: 'Credits',
                                        onTap: () =>
                                            _navigate(AppScreen.credits),
                                      ),
                                    ],
                                  ),
                                ] else ...<Widget>[
                                  // Expanded Race Submenu: Solo / Practice / Endless / Tournament / Last race
                                  Row(
                                    children: <Widget>[
                                      TextButton.icon(
                                        onPressed: () => setState(
                                          () => _raceExpanded = false,
                                        ),
                                        icon: const Icon(
                                          Icons.arrow_back,
                                          size: 16,
                                        ),
                                        label: const Text('Back'),
                                      ),
                                      const SizedBox(width: 8),
                                      const Text(
                                        'CHOOSE RACE MODE',
                                        style: TextStyle(
                                          fontFamily: LutangaiFonts.display,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          fontStyle: FontStyle.italic,
                                          color: LutangaiColors.accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (profile.last != null) ...<Widget>[
                                    ArcadeButton(
                                      label:
                                          'Quick Rematch · ${profile.last!.mode.label}',
                                      size: ArcadeButtonSize.sm,
                                      onPressed: _startLast,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  GridView.count(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                    childAspectRatio: short ? 3.2 : 2.9,
                                    children: <Widget>[
                                      _ModeCard(
                                        title: 'Solo Race',
                                        subtitle: 'Up to 7 AI runners',
                                        onTap: () {
                                          ref
                                              .read(
                                                raceSessionProvider.notifier,
                                              )
                                              .updateConfig(
                                                ref
                                                    .read(raceSessionProvider)
                                                    .config
                                                    .copyWith(
                                                      mode: GameMode.solo,
                                                    ),
                                              );
                                          _navigate(AppScreen.soloSetup);
                                        },
                                      ),
                                      _ModeCard(
                                        title: 'Practice',
                                        subtitle: 'Solo track & ghosts',
                                        onTap: () {
                                          ref
                                              .read(
                                                raceSessionProvider.notifier,
                                              )
                                              .updateConfig(
                                                ref
                                                    .read(raceSessionProvider)
                                                    .config
                                                    .copyWith(
                                                      mode: GameMode.practice,
                                                    ),
                                              );
                                          _navigate(AppScreen.practiceSetup);
                                        },
                                      ),
                                      _ModeCard(
                                        title: 'Endless',
                                        subtitle: 'Survive rising speed',
                                        onTap: () {
                                          ref
                                              .read(
                                                raceSessionProvider.notifier,
                                              )
                                              .updateConfig(
                                                ref
                                                    .read(raceSessionProvider)
                                                    .config
                                                    .copyWith(
                                                      mode: GameMode.endless,
                                                    ),
                                              );
                                          _navigate(AppScreen.endlessSetup);
                                        },
                                      ),
                                      _ModeCard(
                                        title: 'Tournament',
                                        subtitle: '4-race Cup standings',
                                        onTap: () {
                                          ref
                                              .read(
                                                raceSessionProvider.notifier,
                                              )
                                              .updateConfig(
                                                ref
                                                    .read(raceSessionProvider)
                                                    .config
                                                    .copyWith(
                                                      mode: GameMode.tournament,
                                                    ),
                                              );
                                          _navigate(AppScreen.tournamentSetup);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: short ? 16 : 32),

                        // Right Active Runner Card (opens Profile Drawer)
                        Expanded(
                          flex: short ? 5 : 5,
                          child: InkWell(
                            onTap: () => _openDrawer('profile'),
                            child: Container(
                              padding: EdgeInsets.fromLTRB(
                                short ? 10 : 16,
                                short ? 8 : 12,
                                short ? 10 : 16,
                                short ? 10 : 14,
                              ),
                              decoration: BoxDecoration(
                                color: LutangaiColors.bg2.withValues(
                                  alpha: 0.92,
                                ),
                                border: Border(
                                  top: BorderSide(
                                    color: runner.color,
                                    width: 4,
                                  ),
                                  left: const BorderSide(
                                    color: LutangaiColors.surface,
                                  ),
                                  right: const BorderSide(
                                    color: LutangaiColors.surface,
                                  ),
                                  bottom: const BorderSide(
                                    color: LutangaiColors.surface,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const Text(
                                    'RUNNER',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: LutangaiFonts.display,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      fontStyle: FontStyle.italic,
                                      color: LutangaiColors.muted,
                                    ),
                                  ),
                                  Expanded(
                                    child: Center(
                                      child: RunnerSprite(
                                        key: ValueKey<String>(
                                          'menu-${runner.id}-${outfit.id}',
                                        ),
                                        charId: runner.id,
                                        outfitId: outfit.id,
                                        pose: RunnerPose.run,
                                        animate: true,
                                        scale: short ? 4.6 : 6.4,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    profile.nickname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: LutangaiFonts.display,
                                      fontSize: short ? 20 : 28,
                                      height: 0.95,
                                      fontWeight: FontWeight.w900,
                                      fontStyle: FontStyle.italic,
                                      color: LutangaiColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${runner.name} · ${outfit.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: LutangaiFonts.sans,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: runner.color,
                                    ),
                                  ),
                                  SizedBox(height: short ? 8 : 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    color: LutangaiColors.accent,
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: <Widget>[
                                        Icon(
                                          Icons.person_outline,
                                          size: 16,
                                          color: LutangaiColors.ink,
                                        ),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'CHANGE RUNNER & OUTFIT',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: LutangaiFonts.mono,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: LutangaiColors.ink,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_drawer != null) ..._buildDrawers(context),
        ],
      ),
    );
  }

  List<Widget> _buildDrawers(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final drawerW = size.width < 720
        ? (size.width * 0.72).clamp(280.0, 400.0)
        : 440.0;
    return <Widget>[
      Positioned.fill(
        child: GestureDetector(
          onTap: _closeDrawer,
          behavior: HitTestBehavior.opaque,
          child: const ColoredBox(color: Color(0x99000000)),
        ),
      ),
      Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: drawerW,
        child: Material(
          color: LutangaiColors.bg2,
          elevation: 12,
          child: SafeArea(
            child: _drawer == 'profile'
                ? ProfilePanelContent(
                    onClose: _closeDrawer,
                    onOpenCharacterSelect: () {
                      _closeDrawer();
                      _navigate(AppScreen.characterSelect);
                    },
                  )
                : SettingsPanelContent(onClose: _closeDrawer),
          ),
        ),
      ),
    ];
  }

  RunnerPose _previewPoseFor(String key) {
    switch (key) {
      case 'continue':
      case 'race':
      case 'solo':
      case 'tournament':
        return RunnerPose.ready;
      case 'endless':
        return RunnerPose.run;
      case 'online':
      case 'multiplayer':
        return RunnerPose.idle;
      case 'tutorial':
        return RunnerPose.land;
      case 'practice':
        return RunnerPose.idle;
      default:
        return RunnerPose.idle;
    }
  }

  /// Landscape mobile menu — mirrors web arcade rail (`md`/`short` layout).
  Widget _buildHandheldMenu({
    required NavigationState nav,
    required PlayerProfile profile,
    required CharacterDef runner,
    required OutfitDef outfit,
    required bool short,
    required bool dailyDone,
  }) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    // Web: md:w-[460px] / short:w-[min(400px,55%)]. Keep labels horizontal.
    final railW = (short
            ? (size.width * 0.52).clamp(280.0, 400.0)
            : (size.width * 0.42).clamp(320.0, 460.0))
        .toDouble();
    final last = profile.last;
    final lastMap = last != null ? MapCatalog.byId(last.mapId).name : null;
    final challenge = ProfileCatalog.dailyChallenge();
    final remaining = ProfileCatalog.timeToNextDay();
    final resetText =
        '${remaining.inHours}h ${(remaining.inMinutes % 60).toString().padLeft(2, '0')}m';
    final titleSize = short ? 26.0 : 34.0;
    final subSize = short ? 11.0 : 13.0;

    Widget railItem({
      required String key,
      required String title,
      String? subtitle,
      required VoidCallback onTap,
      IconData? leading,
      bool compact = false,
      bool done = false,
    }) {
      final selected = _selectedKey == key;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() => _selectedKey = key);
            onTap();
          },
          child: AnimatedContainer(
            duration: LutangaiMotion.fast,
            curve: LutangaiMotion.ease,
            padding: EdgeInsets.symmetric(vertical: short ? 5 : 8),
            transform: Matrix4.translationValues(selected ? 4.0 : 0.0, 0, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                AnimatedContainer(
                  duration: LutangaiMotion.fast,
                  width: 5,
                  height: compact ? (short ? 18 : 22) : (short ? 28 : 36),
                  transform: Matrix4.skewX(-0.2),
                  color: selected
                      ? LutangaiColors.accent
                      : LutangaiColors.surface,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (leading != null) ...<Widget>[
                            Icon(
                              leading,
                              size: compact ? 16 : 18,
                              color: selected
                                  ? LutangaiColors.accent
                                  : LutangaiColors.muted,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: compact
                                    ? (short ? 18 : 20)
                                    : titleSize,
                                height: 1.0,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                color: selected
                                    ? LutangaiColors.accent
                                    : (compact
                                          ? LutangaiColors.muted
                                          : LutangaiColors.text),
                              ),
                            ),
                          ),
                          if (done) ...<Widget>[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              color: LutangaiColors.success,
                              child: const Text(
                                'DONE',
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: LutangaiColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle != null && (!short || selected))
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: LutangaiFonts.sans,
                              fontSize: subSize,
                              height: 1.15,
                              color: selected
                                  ? LutangaiColors.text
                                  : LutangaiColors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final List<Widget> navChildren;
    if (!_raceExpanded) {
      navChildren = <Widget>[
        if (last != null)
          railItem(
            key: 'continue',
            title: 'Race again',
            subtitle: '${lastMap ?? last.mapId} as ${runner.name}',
            leading: Icons.replay,
            onTap: _startLast,
          ),
        railItem(
          key: 'race',
          title: 'Race',
          subtitle: 'Solo, practice or the tutorial',
          onTap: () {
            ref.read(audioServiceProvider).playSfx('click');
            setState(() {
              _raceExpanded = true;
              _selectedKey = 'solo';
            });
          },
        ),
        railItem(
          key: 'online',
          title: 'Multiplayer',
          subtitle: 'Race friends on their own devices',
          onTap: () => _navigate(AppScreen.multiplayerMenu),
        ),
        railItem(
          key: 'endless',
          title: 'Endless',
          subtitle: 'No finish line. Last runner standing.',
          onTap: () {
            ref.read(raceSessionProvider.notifier).updateConfig(
                  ref
                      .read(raceSessionProvider)
                      .config
                      .copyWith(mode: GameMode.endless),
                );
            _navigate(AppScreen.endlessSetup);
          },
        ),
        railItem(
          key: 'leaderboards',
          title: 'Leaderboards',
          subtitle: 'Your best time on every map',
          onTap: () => _navigate(AppScreen.leaderboards),
        ),
        railItem(
          key: 'tutorial',
          title: 'Tutorial',
          subtitle: '12 short lessons, from flips to knock-ups',
          done: profile.tutorialDone,
          onTap: _startTutorial,
        ),
        railItem(
          key: 'credits',
          title: 'Credits',
          subtitle: 'The runners, the maps, the makers',
          onTap: () => _navigate(AppScreen.credits),
        ),
      ];
    } else {
      navChildren = <Widget>[
        Padding(
          padding: EdgeInsets.only(left: 17, bottom: short ? 2 : 6),
          child: Text(
            'RACE',
            style: TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: short ? 14 : 16,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.muted,
            ),
          ),
        ),
        railItem(
          key: 'solo',
          title: 'Solo race',
          subtitle: 'Up to 7 AI rivals, any track, any rules',
          onTap: () {
            ref.read(raceSessionProvider.notifier).updateConfig(
                  ref
                      .read(raceSessionProvider)
                      .config
                      .copyWith(mode: GameMode.solo),
                );
            _navigate(AppScreen.soloSetup);
          },
        ),
        railItem(
          key: 'tournament',
          title: 'Points cup',
          subtitle: 'Four maps in a row. Most points takes the cup.',
          onTap: () {
            ref.read(raceSessionProvider.notifier).updateConfig(
                  ref
                      .read(raceSessionProvider)
                      .config
                      .copyWith(mode: GameMode.tournament),
                );
            _navigate(AppScreen.tournamentSetup);
          },
        ),
        railItem(
          key: 'practice',
          title: 'Practice',
          subtitle: 'Any map at your pace, no rivals',
          onTap: () {
            ref.read(raceSessionProvider.notifier).updateConfig(
                  ref
                      .read(raceSessionProvider)
                      .config
                      .copyWith(mode: GameMode.practice),
                );
            _navigate(AppScreen.practiceSetup);
          },
        ),
        railItem(
          key: 'tutorial',
          title: 'Tutorial',
          subtitle: '12 short lessons, from flips to knock-ups',
          done: profile.tutorialDone,
          onTap: _startTutorial,
        ),
        railItem(
          key: 'back',
          title: 'Back',
          leading: Icons.arrow_back,
          compact: true,
          onTap: () {
            ref.read(audioServiceProvider).playSfx('click');
            setState(() {
              _raceExpanded = false;
              _selectedKey = 'race';
            });
          },
        ),
      ];
    }

    final characterScale = short ? 5.2 : 7.2;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        // CENTER — live race stage (full-bleed)
        Positioned.fill(
          child: MenuRaceDemo(
            characterId: runner.id,
            highlightEndless: _selectedKey == 'endless',
            enabled: _drawer == null,
          ),
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(color: Color(0x59000000)),
          ),
        ),

        // LEFT — arcade navigation rail
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: railW,
          child: ColoredBox(
            color: LutangaiColors.ink.withValues(alpha: 0.90),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16 + pad.left,
                10 + pad.top,
                16,
                10 + pad.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: LutangaiLogo(
                            size: short ? LogoSize.sm : LogoSize.md,
                            showTagline: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openDrawer('settings'),
                            child: const Icon(
                              Icons.settings,
                              color: LutangaiColors.muted,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: short ? 8 : 16),
                  Expanded(
                    child: ListView(
                      key: ValueKey<String>(
                        _raceExpanded ? 'nav-race' : 'nav-main',
                      ),
                      padding: EdgeInsets.zero,
                      physics: const BouncingScrollPhysics(),
                      children: navChildren,
                    ),
                  ),
                  if (nav.welcomeNotice)
                    _HandheldNoticeBanner(
                      text: profile.tutorialDone
                          ? 'Tutorial done. Pick Race for a real one, or try today\'s daily run.'
                          : 'First time here? Pick Race to start or learn the basics.',
                      onDismiss: () => ref
                          .read(navigationProvider.notifier)
                          .dismissWelcome(),
                    ),
                  _HandheldDailyLine(
                    done: dailyDone,
                    resetText: resetText,
                    challenge: challenge.text,
                    onTap: _startDaily,
                    compact: short,
                  ),
                ],
              ),
            ),
          ),
        ),

        // RIGHT — character preview (never clipped)
        Positioned(
          right: 12 + pad.right,
          bottom: 10 + pad.bottom,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openDrawer('profile'),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (size.width - railW - 24).clamp(140.0, 320.0),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10, right: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              runner.name,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: short ? 28 : 42,
                                height: 0.95,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                color: runner.color,
                                shadows: const <Shadow>[
                                  Shadow(
                                    offset: Offset(3, 3),
                                    color: LutangaiColors.ink,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              color: LutangaiColors.ink.withValues(alpha: 0.85),
                              child: const Text(
                                'Change runner · profile',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: LutangaiColors.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              outfit.name,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 10,
                                color: LutangaiColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    RunnerSprite(
                      key: ValueKey<String>(
                        'preview-${runner.id}-${outfit.id}-$_selectedKey',
                      ),
                      charId: runner.id,
                      outfitId: outfit.id,
                      pose: _previewPoseFor(_selectedKey),
                      animate: true,
                      scale: characterScale,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HandheldNoticeBanner extends StatelessWidget {
  const _HandheldNoticeBanner({
    required this.text,
    required this.onDismiss,
  });

  final String text;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: const BoxDecoration(
        color: Color(0xB311151B),
        border: Border(
          left: BorderSide(color: LutangaiColors.accent, width: 4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 12,
                height: 1.25,
                color: LutangaiColors.text,
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.close, size: 16, color: LutangaiColors.muted),
          ),
        ],
      ),
    );
  }
}

class _HandheldDailyLine extends StatelessWidget {
  const _HandheldDailyLine({
    required this.done,
    required this.resetText,
    required this.challenge,
    required this.onTap,
    required this.compact,
  });

  final bool done;
  final String resetText;
  final String challenge;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.only(top: compact ? 8 : 10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: LutangaiColors.surface)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 4,
                height: compact ? 36 : 44,
                margin: const EdgeInsets.only(right: 10, top: 2),
                transform: Matrix4.skewX(-0.2),
                color: LutangaiColors.accent,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Text(
                          'Daily run',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.display,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                            color: LutangaiColors.accent,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          done ? 'DONE' : resetText,
                          style: TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: done
                                ? LutangaiColors.success
                                : LutangaiColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      challenge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
        ),
      ),
    );
  }
}

class _WelcomeNotice extends StatelessWidget {
  const _WelcomeNotice({
    required this.tutorialDone,
    required this.onReplayTutorial,
    required this.onDismiss,
  });

  final bool tutorialDone;
  final VoidCallback onReplayTutorial;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: LutangaiColors.bg2,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              tutorialDone
                  ? 'Tutorial done. Pick Race for a real one, or try today\'s daily run.'
                  : 'First time here? Pick Race to start or learn the basics.',
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                color: LutangaiColors.text,
              ),
            ),
          ),
          TextButton(
            onPressed: onReplayTutorial,
            child: const Text('How to play'),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(
              Icons.close,
              size: 16,
              color: LutangaiColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopIconChip extends StatelessWidget {
  const _TopIconChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        color: LutangaiColors.bg2,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 16, color: LutangaiColors.accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: LutangaiColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyRunTile extends StatelessWidget {
  const _DailyRunTile({
    required this.done,
    required this.streak,
    required this.onPressed,
  });

  final bool done;
  final int streak;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final challenge = ProfileCatalog.dailyChallenge();
    final remaining = ProfileCatalog.timeToNextDay();
    final resetText =
        '${remaining.inHours}h ${(remaining.inMinutes % 60).toString().padLeft(2, '0')}m';
    return InkWell(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: LutangaiColors.bg2,
          border: Border(
            left: BorderSide(
              color: done ? LutangaiColors.success : LutangaiColors.accent,
              width: 4,
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'DAILY RUN',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (done)
                        const Text(
                          'DONE',
                          style: TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: LutangaiColors.success,
                          ),
                        )
                      else
                        Expanded(
                          child: Text(
                            'Resets in $resetText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 11,
                              color: LutangaiColors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    challenge.text,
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
            if (streak > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                color: LutangaiColors.surface,
                child: Text(
                  '${streak}d',
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: LutangaiColors.accent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: LutangaiColors.bg2,
          border: Border.all(color: LutangaiColors.surface),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              title.toUpperCase(),
              style: const TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                color: LutangaiColors.accent,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 11,
                color: LutangaiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondaryLink extends StatelessWidget {
  const _SecondaryLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 72, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        color: LutangaiColors.bg2,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 18, color: LutangaiColors.accent),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: LutangaiColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Soft drifting highlight for the menu stage — cheap vs a live Flame race.
class _MenuParallaxShimmer extends StatefulWidget {
  const _MenuParallaxShimmer();

  @override
  State<_MenuParallaxShimmer> createState() => _MenuParallaxShimmerState();
}

class _MenuParallaxShimmerState extends State<_MenuParallaxShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1.2 + t * 2.4, -0.4),
                end: Alignment(0.2 + t * 2.4, 1.0),
                colors: <Color>[
                  Colors.transparent,
                  LutangaiColors.accent.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
