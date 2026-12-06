import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_atlas.dart';
import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../core/theme.dart';
import '../game/lutangai_preview_game.dart';
import '../maps/map_catalog.dart';
import '../providers/app_providers.dart';
import '../widgets/lutangai_logo.dart';

/// Phase 5B.1 Bootstrap & Asset Verification screen.
/// Verifies Flame sprite-sheet decoding, map backdrop loading, bundled fonts,
/// character portraits, and audio playback without implementing Phase 5B.2/5B.3 flows early.
class Phase5B1ShellScreen extends ConsumerStatefulWidget {
  const Phase5B1ShellScreen({super.key, this.enableFlameCanvas = true});

  final bool enableFlameCanvas;

  @override
  ConsumerState<Phase5B1ShellScreen> createState() =>
      _Phase5B1ShellScreenState();
}

class _Phase5B1ShellScreenState extends ConsumerState<Phase5B1ShellScreen> {
  late final LutangaiPreviewGame _game;

  @override
  void initState() {
    super.initState();
    _game = LutangaiPreviewGame(
      initialCharacterId: ref.read(profileProvider).charId,
      initialMapId: ref.read(selectedMapIdProvider),
    );
    Future<void>.microtask(() => ref.read(audioServiceProvider).preloadAll());
  }

  @override
  Widget build(BuildContext context) {
    final char = ref.watch(selectedCharacterProvider);
    final map = ref.watch(selectedMapProvider);
    final summary = ref.watch(assetSummaryProvider);

    ref.listen<String>(profileProvider.select((p) => p.charId), (_, nextChar) {
      _game.setPreview(
        characterId: nextChar,
        mapId: ref.read(selectedMapIdProvider),
      );
    });
    ref.listen<String>(selectedMapIdProvider, (_, nextMap) {
      _game.setPreview(
        characterId: ref.read(profileProvider).charId,
        mapId: nextMap,
      );
    });

    return Scaffold(
      backgroundColor: LutangaiColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        const LutangaiLogo(
                          size: LogoSize.sm,
                          showTagline: false,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: LutangaiColors.surface,
                            border: Border.all(color: LutangaiColors.accent),
                          ),
                          child: const Text(
                            'PHASE 5B.1 · FLUTTER + FLAME READY',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: LutangaiColors.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: LutangaiColors.ink,
                          border: Border.all(
                            color: LutangaiColors.surfaceHi,
                            width: 2,
                          ),
                        ),
                        child: widget.enableFlameCanvas
                            ? GameWidget<LutangaiPreviewGame>(game: _game)
                            : Image.asset(
                                map.theme.bgAsset,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                height: double.infinity,
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '${char.name} (${char.identity}) · ${map.num} ${map.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.display,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: LutangaiColors.text,
                                ),
                              ),
                              Text(
                                'Atlas ${CharacterAtlasMeta.sheetWidth}x${CharacterAtlasMeta.sheetHeight} · '
                                '${CharacterAtlasMeta.frameCount}x${CharacterAtlasMeta.frameSize}px · '
                                '${GameConstants.gameVersion}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.mono,
                                  fontSize: 11,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: LutangaiColors.accent,
                            foregroundColor: LutangaiColors.ink,
                          ),
                          onPressed: () =>
                              ref.read(audioServiceProvider).playSfx('switch'),
                          child: const Text(
                            'TEST SFX',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.display,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  color: LutangaiColors.bg2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'MIGRATED ASSETS (${summary.characters} RUNNERS · ${summary.maps} MAPS · ${summary.sfx} SFX · ${summary.music} BGM)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: LutangaiColors.accent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'RUNNERS',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: LutangaiColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 64,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: CharacterCatalog.all.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, i) {
                            final c = CharacterCatalog.all[i];
                            final selected = c.id == char.id;
                            return InkWell(
                              onTap: () {
                                ref.read(audioServiceProvider).playSfx('click');
                                ref
                                    .read(profileProvider.notifier)
                                    .selectCharacter(c.id);
                              },
                              child: Container(
                                width: 58,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? LutangaiColors.surfaceHi
                                      : LutangaiColors.surface,
                                  border: Border.all(
                                    color: selected
                                        ? c.color
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Image.asset(
                                      LutangaiAssets.characterPortrait(c.id),
                                      width: 34,
                                      height: 34,
                                      fit: BoxFit.contain,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: LutangaiFonts.display,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'MAPS',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: LutangaiColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: ListView.separated(
                          itemCount: MapCatalog.all.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (_, i) {
                            final m = MapCatalog.all[i];
                            final selected = m.id == map.id;
                            return InkWell(
                              onTap: () {
                                ref.read(audioServiceProvider).playSfx('click');
                                ref
                                    .read(selectedMapIdProvider.notifier)
                                    .select(m.id);
                              },
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? LutangaiColors.surfaceHi
                                      : LutangaiColors.surface,
                                  border: Border.all(
                                    color: selected
                                        ? LutangaiColors.accent
                                        : Colors.transparent,
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Image.asset(
                                      m.theme.bgAsset,
                                      width: 56,
                                      height: 28,
                                      fit: BoxFit.cover,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            '${m.num} ${m.name}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: LutangaiFonts.display,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            '${m.difficultyLabel} · ${m.endless ? 'Infinite' : '${m.chunks} chunks'}',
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
            ],
          ),
        ),
      ),
    );
  }
}
