import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../models/race_ui_models.dart';
import '../networking/room_controller.dart';
import '../providers/app_providers.dart';
import '../utilities/formatters.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/final_standings_widget.dart';
import '../widgets/runner_sprite.dart';

/// Victory & Match Results screen ported from `wMYvKLCWHERmuowtWjjiNf.frame/index.tsx`.
class ResultsScreen extends ConsumerWidget {
  const ResultsScreen({super.key, this.victoryHighlight = false});

  final bool victoryHighlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(raceSessionProvider);
    final cfg = session.config;
    final lobby = cfg.isOnline ? ref.watch(lobbyProvider) : null;
    final onlineRoomOpen =
        cfg.isOnline && lobby != null && lobby.roomStatus == RoomStatus.lobby;
    final map = MapCatalog.byId(
      cfg.mode == GameMode.endless ? 'endless-run' : cfg.mapId,
    );
    final standings = session.standings;
    final me =
        standings.where((s) => s.isPlayer).firstOrNull ?? standings.first;
    final endless = cfg.mode == GameMode.endless;
    final tutorial = cfg.mode == GameMode.tutorial;
    final practice = cfg.mode == GameMode.practice;
    final cup = session.cup;
    final cupDone = cup != null && cup.isOver;
    final cupPos = cup != null
        ? cup.table.indexWhere((r) => r.isPlayer) + 1
        : 0;

    final isWinner =
        victoryHighlight ||
        (cupDone ? cupPos == 1 : me.position == 1 && (me.finished || endless));

    final headline = cupDone
        ? (cupPos == 1
              ? 'Cup champion'
              : '$cupPos${ordinal(cupPos)} in the cup')
        : tutorial
        ? 'Tutorial clear'
        : practice
        ? (me.finished ? 'Run complete' : 'Run over')
        : endless
        ? '${me.distance} m'
        : me.finished
        ? (isWinner
              ? '1st place · Victory!'
              : '${me.position}${ordinal(me.position)} place')
        : 'Did not finish';

    final sub = tutorial
        ? 'You know the basics. Take it to a real race.'
        : endless
        ? '${me.position == 1 ? 'Last runner standing' : 'Outlasted ${standings.length - me.position} rivals'} on Endless Run'
        : cup != null
        ? 'Points cup · race ${cup.round} of ${CupState.totalRaces} · ${map.name}'
        : '${map.name}${cfg.isOnline ? ' · online' : ''}';

    final statsLine = <String>[
      endless
          ? '${formatRaceTime(session.raceTime)} survived'
          : (me.finished ? formatRaceTime(me.finishTime ?? 0) : 'No finish'),
      '${me.perfects} perfect flips',
      '${me.deaths} ${me.deaths == 1 ? 'wipeout' : 'wipeouts'}',
    ].join('  ·  ');

    final short = NonMenuLayout.useCompact(context);

    return Scaffold(
      backgroundColor: LutangaiColors.bg,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Left Hero Answer Column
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (isWinner)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                color: LutangaiColors.accent,
                                child: const Text(
                                  'VICTORY',
                                  style: TextStyle(
                                    fontFamily: LutangaiFonts.display,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    fontStyle: FontStyle.italic,
                                    color: LutangaiColors.ink,
                                  ),
                                ),
                              ),
                            Text(
                              sub.toUpperCase(),
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                fontStyle: FontStyle.italic,
                                color: LutangaiColors.muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                RunnerSprite(
                                  charId: me.charId,
                                  pose: (isWinner || tutorial)
                                      ? RunnerPose.victory
                                      : RunnerPose.idle,
                                  scale: short ? 3.5 : 5.0,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.bottomLeft,
                                    child: Text(
                                      headline.toUpperCase(),
                                      style: TextStyle(
                                        fontFamily: LutangaiFonts.display,
                                        fontSize: short ? 40 : 60,
                                        height: 0.88,
                                        fontWeight: FontWeight.w900,
                                        fontStyle: FontStyle.italic,
                                        color: isWinner
                                            ? LutangaiColors.accent
                                            : LutangaiColors.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              statsLine,
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.mono,
                                fontSize: 14,
                                color: LutangaiColors.text,
                              ),
                            ),
                            if (tutorial && session.lessons != null) ...<Widget>[
                              const SizedBox(height: 8),
                              Text(
                                '${session.lessons!.done} of ${session.lessons!.total} lesson goals done',
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: LutangaiColors.text,
                                ),
                              ),
                              if (session.lessons!.missed.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  'Worth another go: ${session.lessons!.missed.join(', ')}',
                                  style: const TextStyle(
                                    fontFamily: LutangaiFonts.sans,
                                    fontSize: 12,
                                    color: LutangaiColors.muted,
                                  ),
                                ),
                              ],
                            ],
                            if (session.newGhost) ...<Widget>[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                color: LutangaiColors.accent.withValues(
                                  alpha: 0.16,
                                ),
                                child: const Text(
                                  'NEW PERSONAL BEST GHOST SAVED',
                                  style: TextStyle(
                                    fontFamily: LutangaiFonts.mono,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: LutangaiColors.accent,
                                  ),
                                ),
                              ),
                            ],
                            if (session.dailyChallenge != null) ...<Widget>[
                              const SizedBox(height: 8),
                              Text(
                                '${session.dailyChallenge!.done ? 'Daily challenge done' : 'Daily challenge not done yet'} · ${session.dailyChallenge!.text}',
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: session.dailyChallenge!.done
                                      ? LutangaiColors.success
                                      : LutangaiColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (cfg.isOnline && !onlineRoomOpen) ...<Widget>[
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(10),
                            color: LutangaiColors.danger.withValues(
                              alpha: 0.16,
                            ),
                            child: Text(
                              lobby?.closedReason ??
                                  lobby?.errorMessage ??
                                  'The multiplayer room was closed.',
                              style: const TextStyle(
                                fontFamily: LutangaiFonts.sans,
                                fontSize: 12,
                                color: LutangaiColors.danger,
                              ),
                            ),
                          ),
                        ],
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: <Widget>[
                            if (onlineRoomOpen)
                              ArcadeButton(
                                label: lobby.votedRematch
                                    ? 'Rematch (${lobby.rematchVotes}/${lobby.members.length})'
                                    : 'Vote Rematch (${lobby.rematchVotes}/${lobby.members.length})',
                                size: short
                                    ? ArcadeButtonSize.md
                                    : ArcadeButtonSize.lg,
                                onPressed: lobby.votedRematch
                                    ? null
                                    : () {
                                        ref
                                            .read(audioServiceProvider)
                                            .playSfx('click');
                                        ref
                                            .read(lobbyProvider.notifier)
                                            .voteRematch();
                                      },
                              ),
                            ArcadeButton(
                              label: cfg.isOnline
                                  ? (onlineRoomOpen
                                        ? 'Back to room'
                                        : 'Back to multiplayer')
                                  : cup != null
                                  ? (cupDone ? 'New cup' : 'Next race')
                                  : tutorial
                                  ? 'Play again'
                                  : 'Race again',
                              variant: onlineRoomOpen
                                  ? ArcadeButtonVariant.secondary
                                  : ArcadeButtonVariant.primary,
                              size: short
                                  ? ArcadeButtonSize.md
                                  : ArcadeButtonSize.lg,
                              onPressed: () {
                                ref.read(audioServiceProvider).playSfx('click');
                                if (cfg.isOnline) {
                                  if (onlineRoomOpen) {
                                    ref
                                        .read(lobbyProvider.notifier)
                                        .setView(
                                          lobby.isHost
                                              ? LobbyView.lobbyHost
                                              : LobbyView.lobbyGuest,
                                        );
                                    ref
                                        .read(navigationProvider.notifier)
                                        .goTo(AppScreen.multiplayerLobby);
                                  } else {
                                    unawaited(
                                      ref
                                          .read(lobbyProvider.notifier)
                                          .returnToMenu(),
                                    );
                                    ref
                                        .read(navigationProvider.notifier)
                                        .goTo(AppScreen.multiplayerMenu);
                                  }
                                } else {
                                  ref
                                      .read(raceSessionProvider.notifier)
                                      .advanceCupOrReplay();
                                  ref
                                      .read(navigationProvider.notifier)
                                      .goTo(AppScreen.raceIntro);
                                }
                              },
                            ),
                            if (session.hasGhost &&
                                !cfg.isOnline &&
                                !tutorial &&
                                !endless &&
                                cup == null)
                              ArcadeButton(
                                label: 'Race your ghost',
                                variant: ArcadeButtonVariant.secondary,
                                size: ArcadeButtonSize.md,
                                onPressed: () {
                                  ref
                                      .read(audioServiceProvider)
                                      .playSfx('click');
                                  ref
                                      .read(raceSessionProvider.notifier)
                                      .startGhostRace();
                                  ref
                                      .read(navigationProvider.notifier)
                                      .goTo(AppScreen.raceIntro);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: <Widget>[
                            if (!tutorial && !cfg.isOnline && cup == null)
                              TextButton(
                                onPressed: () {
                                  final target = switch (cfg.mode) {
                                    GameMode.practice => AppScreen.practiceSetup,
                                    GameMode.endless => AppScreen.endlessSetup,
                                    _ => AppScreen.soloSetup,
                                  };
                                  ref
                                      .read(navigationProvider.notifier)
                                      .goTo(target);
                                },
                                child: const Text('Change setup'),
                              ),
                            TextButton(
                              onPressed: () {
                                if (cfg.isOnline) {
                                  unawaited(
                                    ref
                                        .read(lobbyProvider.notifier)
                                        .returnToMenu(),
                                  );
                                }
                                final showWelcome = session.showWelcomeOnMenu;
                                if (showWelcome) {
                                  ref
                                      .read(raceSessionProvider.notifier)
                                      .consumeWelcomeNoticeFlag();
                                }
                                ref
                                    .read(navigationProvider.notifier)
                                    .goTo(
                                      AppScreen.mainMenu,
                                      welcomeNotice: showWelcome ? true : null,
                                    );
                              },
                              child: Text(
                                cfg.isOnline
                                    ? 'Leave room'
                                    : (cup != null && !cupDone)
                                    ? 'Quit the cup'
                                    : 'Main menu',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Right Standings & Cup Table Column
            Expanded(
              flex: 6,
              child: SingleChildScrollView(
                padding: EdgeInsets.all(
                  short
                      ? NonMenuLayout.pagePadCompact
                      : NonMenuLayout.pagePadComfortable,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (cup != null && cup.table.isNotEmpty) ...<Widget>[
                      Text(
                        cupDone
                            ? 'FINAL CUP TABLE'
                            : 'CUP TABLE · AFTER RACE ${cup.round} OF ${CupState.totalRaces}',
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.text,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < cup.table.length; i++)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: cup.table[i].isPlayer
                                ? LutangaiColors.surface.withValues(alpha: 0.6)
                                : Colors.transparent,
                            border: const Border(
                              bottom: BorderSide(color: LutangaiColors.surface),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 28,
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontFamily: LutangaiFonts.display,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    fontStyle: FontStyle.italic,
                                    color: i == 0
                                        ? LutangaiColors.accent
                                        : LutangaiColors.text,
                                  ),
                                ),
                              ),
                              RunnerSprite(
                                charId: cup.table[i].charId,
                                pose: cupDone && i == 0
                                    ? RunnerPose.victory
                                    : RunnerPose.idle,
                                scale: 1.5,
                                animate: cupDone && i == 0,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  cup.table[i].name,
                                  style: const TextStyle(
                                    fontFamily: LutangaiFonts.sans,
                                    fontWeight: FontWeight.w600,
                                    color: LutangaiColors.text,
                                  ),
                                ),
                              ),
                              Text(
                                '+${cup.table[i].gained}',
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 12,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Text(
                                '${cup.table[i].points}',
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: LutangaiColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 20),
                    ],
                    FinalStandingsWidget(
                      standings: standings,
                      endless: endless,
                      title: endless
                          ? 'Survival order'
                          : (cup != null ? 'This race' : 'Final standings'),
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
