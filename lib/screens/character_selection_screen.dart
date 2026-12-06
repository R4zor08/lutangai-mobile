import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../providers/app_providers.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/runner_picker_grid.dart';
import '../widgets/runner_sprite.dart';

/// Full Character Selection & Outfits screen featuring all 8 official HD chibi runners.
class CharacterSelectionScreen extends ConsumerWidget {
  const CharacterSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final selected = CharacterCatalog.byId(profile.charId);
    final worn = profile.wornOutfitFor(selected.id);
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
                      'SELECT YOUR RUNNER',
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
                    // Left: 8-runner grid + outfit selector
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const Text(
                              'RUNNERS',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                fontStyle: FontStyle.italic,
                                color: LutangaiColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            RunnerPickerGrid(
                              selectedId: selected.id,
                              columns: short ? 3 : 4,
                              outfitForChar: (id) =>
                                  profile.wornOutfitFor(id).id,
                              onSelect: (id) {
                                ref.read(audioServiceProvider).playSfx('click');
                                ref
                                    .read(profileProvider.notifier)
                                    .selectCharacter(id);
                              },
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'OUTFITS',
                              style: TextStyle(
                                fontFamily: LutangaiFonts.display,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                fontStyle: FontStyle.italic,
                                color: LutangaiColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                for (final o in ProfileCatalog.outfits)
                                  _OutfitChip(
                                    outfit: o,
                                    charId: selected.id,
                                    unlocked: o.isUnlocked(profile.stats),
                                    active: o.id == worn.id,
                                    onTap: () {
                                      if (!o.isUnlocked(profile.stats)) return;
                                      ref
                                          .read(audioServiceProvider)
                                          .playSfx('click');
                                      ref
                                          .read(profileProvider.notifier)
                                          .selectOutfit(selected.id, o.id);
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    // Right: Hero Preview Card
                    Expanded(
                      flex: 5,
                      child: Container(
                        padding: EdgeInsets.all(short ? 14 : 24),
                        decoration: BoxDecoration(
                          color: LutangaiColors.bg2,
                          border: Border(
                            top: BorderSide(color: selected.color, width: 4),
                          ),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: IntrinsicHeight(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Expanded(
                                        child: Center(
                                          child: RunnerSprite(
                                            key: ValueKey<String>(
                                              'cs-${selected.id}-${worn.id}',
                                            ),
                                            charId: selected.id,
                                            outfitId: worn.id,
                                            pose: RunnerPose.victory,
                                            scale: short ? 3.2 : 5.2,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        selected.name,
                                        style: TextStyle(
                                          fontFamily: LutangaiFonts.display,
                                          fontSize: short ? 28 : 44,
                                          height: 0.9,
                                          fontWeight: FontWeight.w900,
                                          fontStyle: FontStyle.italic,
                                          color: selected.color,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        selected.identity,
                                        style: const TextStyle(
                                          fontFamily: LutangaiFonts.sans,
                                          fontWeight: FontWeight.w600,
                                          color: LutangaiColors.text,
                                        ),
                                      ),
                                      if (!short) ...<Widget>[
                                        const SizedBox(height: 4),
                                        Text(
                                          selected.look,
                                          style: const TextStyle(
                                            fontFamily: LutangaiFonts.sans,
                                            fontSize: 13,
                                            color: LutangaiColors.muted,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      ArcadeButton(
                                        label: 'Confirm Runner',
                                        size: short
                                            ? ArcadeButtonSize.sm
                                            : ArcadeButtonSize.md,
                                        onPressed: () {
                                          ref
                                              .read(audioServiceProvider)
                                              .playSfx('click');
                                          ref
                                              .read(navigationProvider.notifier)
                                              .goTo(AppScreen.soloSetup);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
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

class _OutfitChip extends StatelessWidget {
  const _OutfitChip({
    required this.outfit,
    required this.charId,
    required this.unlocked,
    required this.active,
    required this.onTap,
  });

  final OutfitDef outfit;
  final String charId;
  final bool unlocked;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 86,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? LutangaiColors.surface : LutangaiColors.bg2,
          border: Border.all(
            color: active ? LutangaiColors.accent : LutangaiColors.surface,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Opacity(
                  opacity: unlocked ? 1.0 : 0.3,
                  child: RunnerSprite(
                    charId: charId,
                    outfitId: outfit.id,
                    pose: RunnerPose.idle,
                    scale: 1.5,
                    animate: false,
                  ),
                ),
                if (!unlocked)
                  const Icon(Icons.lock, size: 16, color: LutangaiColors.text),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              outfit.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: unlocked ? LutangaiColors.text : LutangaiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
