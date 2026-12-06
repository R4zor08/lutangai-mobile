import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/difficulty_graph.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/map_thumb.dart';

/// Dedicated Map Selection screen showcasing all 6 official maps & difficulty curves.
class MapSelectionScreen extends ConsumerWidget {
  const MapSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mapId = ref.watch(selectedMapIdProvider);
    final selectedMap = MapCatalog.byId(mapId);
    final profile = ref.watch(profileProvider);
    final config = ref.watch(raceSessionProvider).config;
    final short = NonMenuLayout.useCompact(context);

    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: short
                ? NonMenuLayout.pagePadCompact
                : NonMenuLayout.pagePadComfortable,
            vertical: short
                ? NonMenuLayout.sectionGapCompact
                : NonMenuLayout.sectionGapComfortable,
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
                    label: const Text('Menu'),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'SELECT TRACK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        color: LutangaiColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const LutangaiLogo(size: LogoSize.sm, showTagline: false),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Left 2-column grid of all 6 maps
                    Expanded(
                      flex: 6,
                      child: GridView.builder(
                        itemCount: MapCatalog.all.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: short ? 3 : 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          // Taller tiles so two-line map names stay readable.
                          childAspectRatio: short ? 1.05 : 1.35,
                        ),
                        itemBuilder: (_, i) {
                          final m = MapCatalog.all[i];
                          final active = m.id == selectedMap.id;
                          return InkWell(
                            onTap: () {
                              ref.read(audioServiceProvider).playSfx('click');
                              ref
                                  .read(selectedMapIdProvider.notifier)
                                  .select(m.id);
                              ref
                                  .read(raceSessionProvider.notifier)
                                  .updateConfig(config.copyWith(mapId: m.id));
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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: MapThumb(mapId: m.id),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          m.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: LutangaiFonts.sans,
                                            fontSize: short ? 11 : 13,
                                            height: 1.15,
                                            fontWeight: FontWeight.w700,
                                            color: LutangaiColors.text,
                                          ),
                                        ),
                                      ),
                                      if (!profile.hasSeen(m.id))
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          color: LutangaiColors.accent,
                                          child: const Text(
                                            'NEW',
                                            style: TextStyle(
                                              fontFamily: LutangaiFonts.mono,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color: LutangaiColors.ink,
                                            ),
                                          ),
                                        ),
                                    ],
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
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 20),
                    // Right Map Detail + DifficultyGraph + Race action
                    Expanded(
                      flex: 5,
                      child: Container(
                        padding: EdgeInsets.all(short ? 14 : 20),
                        color: LutangaiColors.bg2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    SizedBox(
                                      height: short ? 100 : 150,
                                      child: MapThumb(mapId: selectedMap.id),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      selectedMap.name.toUpperCase(),
                                      style: const TextStyle(
                                        fontFamily: LutangaiFonts.display,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        fontStyle: FontStyle.italic,
                                        color: LutangaiColors.text,
                                      ),
                                    ),
                                    Text(
                                      selectedMap.blurb,
                                      style: const TextStyle(
                                        fontFamily: LutangaiFonts.sans,
                                        fontSize: 13,
                                        color: LutangaiColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    DifficultyGraph(
                                      map: selectedMap,
                                      track: config.track,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            ArcadeButton(
                              label: 'Race on ${selectedMap.name}',
                              size: short
                                  ? ArcadeButtonSize.sm
                                  : ArcadeButtonSize.md,
                              onPressed: () {
                                ref.read(audioServiceProvider).playSfx('click');
                                ref
                                    .read(raceSessionProvider.notifier)
                                    .updateConfig(
                                      config.copyWith(mapId: selectedMap.id),
                                    );
                                ref
                                    .read(navigationProvider.notifier)
                                    .goTo(AppScreen.soloSetup);
                              },
                            ),
                          ],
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
}
