import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import 'runner_sprite.dart';

/// Shared 8-runner picker grid used in Profile, Character Select, Race Setup, and Multiplayer Lobby.
class RunnerPickerGrid extends ConsumerWidget {
  const RunnerPickerGrid({
    super.key,
    required this.selectedId,
    required this.onSelect,
    this.columns = 4,
    this.showNames = true,
    this.spriteScale = 2.4,
    this.outfitForChar,
  });

  final String selectedId;
  final ValueChanged<String> onSelect;
  final int columns;
  final bool showNames;
  final double spriteScale;
  final String Function(String charId)? outfitForChar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chars = CharacterCatalog.all;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: chars.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: showNames ? 0.92 : 1.0,
      ),
      itemBuilder: (context, index) {
        final c = chars[index];
        final selected = c.id == selectedId;
        final outfit = outfitForChar?.call(c.id) ?? 'classic';
        return Semantics(
          button: true,
          selected: selected,
          label: c.name,
          child: InkWell(
            onTap: () {
              ref.read(audioServiceProvider).playSfx('click');
              onSelect(c.id);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: selected ? LutangaiColors.surface : LutangaiColors.bg,
                border: Border.all(
                  color: selected ? LutangaiColors.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: RunnerSprite(
                        charId: c.id,
                        pose: selected ? RunnerPose.run : RunnerPose.idle,
                        scale: spriteScale,
                        animate: selected,
                        outfitId: outfit,
                      ),
                    ),
                  ),
                  if (showNames)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      color: c.color,
                      alignment: Alignment.center,
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.ink,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
