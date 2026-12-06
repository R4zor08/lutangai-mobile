import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../models/profile_model.dart';
import '../providers/app_providers.dart';
import 'runner_picker_grid.dart';
import 'runner_sprite.dart';

/// Official tips ported from `TIPS` in `src/shared/game/data.ts`.
const List<String> lutangaiTips = <String>[
  'Time your gravity switches carefully.',
  'Watch the obstacles ahead — the camera always shows the same distance.',
  'The fastest runner is not always the winner.',
  'Every new match brings a different obstacle layout.',
  'You get one switch in mid-air. Save it for a rescue.',
  'Pinned against a wall? Switch gravity to slip past it.',
  'Ceiling spikes mean the floor is safe. Floor spikes mean look up.',
];

/// Player Profile & Outfit Picker panel content shared by the Main Menu drawer and `/profile` screen.
class ProfilePanelContent extends ConsumerStatefulWidget {
  const ProfilePanelContent({
    super.key,
    required this.onClose,
    this.onOpenCharacterSelect,
  });

  final VoidCallback onClose;
  final VoidCallback? onOpenCharacterSelect;

  @override
  ConsumerState<ProfilePanelContent> createState() =>
      _ProfilePanelContentState();
}

class _ProfilePanelContentState extends ConsumerState<ProfilePanelContent> {
  String? _lockedHint;
  late final String _tip;
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    final idx = math.Random().nextInt(lutangaiTips.length);
    _tip = lutangaiTips[idx];
    _nameController = TextEditingController(
      text: ref.read(profileProvider).nickname,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final runner = CharacterCatalog.byId(profile.charId);
    final wornOutfit = profile.wornOutfitFor(runner.id);

    final lockedWithProgress =
        ProfileCatalog.outfits
            .where((o) => !o.isUnlocked(profile.stats) && o.progress != null)
            .map((o) {
              final (have, need) = o.progress!(profile.stats);
              return (outfit: o, have: have, need: need);
            })
            .toList()
          ..sort((a, b) => (b.have / b.need).compareTo(a.have / a.need));
    final nextOutfit = lockedWithProgress.isNotEmpty
        ? lockedWithProgress.first
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Text(
                'YOUR RUNNER',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.text,
                ),
              ),
              IconButton(
                onPressed: widget.onClose,
                tooltip: 'Close',
                icon: const Icon(Icons.close, color: LutangaiColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: runner.color, width: 2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                RunnerSprite(
                  key: ValueKey<String>('${runner.id}-${wornOutfit.id}'),
                  charId: runner.id,
                  pose: RunnerPose.ready,
                  scale: 4.5,
                  outfitId: wornOutfit.id,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        runner.name,
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 44,
                          height: 0.9,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: runner.color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        runner.identity,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: LutangaiColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        runner.look,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontSize: 13,
                          color: LutangaiColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              const Text(
                'Nickname',
                style: TextStyle(
                  fontFamily: LutangaiFonts.sans,
                  fontSize: 13,
                  color: LutangaiColors.muted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _nameController,
                  maxLength: 12,
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontWeight: FontWeight.w600,
                    color: LutangaiColors.text,
                  ),
                  decoration: const InputDecoration(
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: LutangaiColors.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: LutangaiColors.surface),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: LutangaiColors.accent),
                    ),
                  ),
                  onChanged: (val) =>
                      ref.read(profileProvider.notifier).setNickname(val),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          RunnerPickerGrid(
            selectedId: profile.charId,
            outfitForChar: (id) => profile.wornOutfitFor(id).id,
            onSelect: (id) {
              setState(() => _lockedHint = null);
              ref.read(profileProvider.notifier).selectCharacter(id);
            },
          ),
          if (widget.onOpenCharacterSelect != null) ...<Widget>[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: widget.onOpenCharacterSelect,
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Full roster & runner details'),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'OUTFIT',
            style: TextStyle(
              fontFamily: LutangaiFonts.display,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              color: LutangaiColors.text,
            ),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: ProfileCatalog.outfits.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.9,
            ),
            itemBuilder: (_, i) {
              final o = ProfileCatalog.outfits[i];
              final unlocked = o.isUnlocked(profile.stats);
              final active = o.id == wornOutfit.id;
              return InkWell(
                onTap: () {
                  if (!unlocked) {
                    final prog = o.progress?.call(profile.stats);
                    setState(() {
                      _lockedHint =
                          '${o.name}: ${o.unlock}${prog != null ? ' · ${math.min(prog.$1, prog.$2)} of ${prog.$2}' : ''}';
                    });
                    return;
                  }
                  ref.read(audioServiceProvider).playSfx('click');
                  setState(() => _lockedHint = null);
                  ref
                      .read(profileProvider.notifier)
                      .selectOutfit(runner.id, o.id);
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: active ? LutangaiColors.surface : LutangaiColors.bg,
                    border: Border.all(
                      color: active
                          ? LutangaiColors.accent
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          Expanded(
                            child: Center(
                              child: Opacity(
                                opacity: unlocked ? 1.0 : 0.3,
                                child: RunnerSprite(
                                  charId: runner.id,
                                  pose: RunnerPose.idle,
                                  scale: 1.7,
                                  animate: false,
                                  outfitId: o.id,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              o.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: LutangaiFonts.sans,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: unlocked
                                    ? LutangaiColors.text
                                    : LutangaiColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!unlocked)
                        const Positioned(
                          top: 16,
                          child: Icon(
                            Icons.lock,
                            size: 16,
                            color: LutangaiColors.text,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          if (_lockedHint != null)
            Text(
              _lockedHint!,
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 12,
                color: LutangaiColors.muted,
              ),
            )
          else if (nextOutfit != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Next: ${nextOutfit.outfit.name} · ${nextOutfit.outfit.unlock}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontSize: 12,
                          color: LutangaiColors.muted,
                        ),
                      ),
                    ),
                    Text(
                      '${math.min(nextOutfit.have, nextOutfit.need)}/${nextOutfit.need}',
                      style: const TextStyle(
                        fontFamily: LutangaiFonts.mono,
                        fontSize: 12,
                        color: LutangaiColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  height: 4,
                  color: LutangaiColors.bg,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (nextOutfit.have / nextOutfit.need).clamp(
                      0.0,
                      1.0,
                    ),
                    child: Container(color: LutangaiColors.accent),
                  ),
                ),
              ],
            )
          else
            const Text(
              'Every outfit unlocked.',
              style: TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 12,
                color: LutangaiColors.muted,
              ),
            ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: LutangaiColors.surface)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _StatTile(
                    label: 'Races',
                    value: '${profile.stats.races}',
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    label: 'Wins',
                    value: '${profile.stats.wins}',
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    label: 'Best endless',
                    value: '${profile.stats.bestEndless} m',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          RichText(
            text: TextSpan(
              style: const TextStyle(
                fontFamily: LutangaiFonts.sans,
                fontSize: 13,
                color: LutangaiColors.text,
              ),
              children: <TextSpan>[
                const TextSpan(
                  text: 'Tip ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: LutangaiColors.accent,
                  ),
                ),
                TextSpan(text: '· $_tip'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontFamily: LutangaiFonts.sans,
            fontSize: 12,
            color: LutangaiColors.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontFamily: LutangaiFonts.mono,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: LutangaiColors.text,
          ),
        ),
      ],
    );
  }
}
