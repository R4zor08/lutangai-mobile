import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/runner_sprite.dart';

/// Credits screen ported from `fFXqUbfwE7tf8FECHS1sZ9.frame/index.tsx`.
class CreditsScreen extends ConsumerWidget {
  const CreditsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: LutangaiColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Opacity(
            opacity: 0.14,
            child: Image.asset(
              LutangaiAssets.menuBackground,
              fit: BoxFit.cover,
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 56, 24, 48),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: <Widget>[
                      const LutangaiLogo(size: LogoSize.md, showTagline: false),
                      const SizedBox(height: 12),
                      const Text(
                        'Flip. Run. Survive. Win.',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.muted,
                        ),
                      ),
                      const SizedBox(height: 32),
                      const _Heading('THE RUNNERS'),
                      const SizedBox(height: 14),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: CharacterCatalog.all.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 14,
                              childAspectRatio: 1.05,
                            ),
                        itemBuilder: (_, i) {
                          final c = CharacterCatalog.all[i];
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              RunnerSprite(
                                charId: c.id,
                                pose: RunnerPose.victory,
                                scale: 2.2,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                c.name,
                                style: TextStyle(
                                  fontFamily: LutangaiFonts.display,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  fontStyle: FontStyle.italic,
                                  color: c.color,
                                ),
                              ),
                              Text(
                                c.identity,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: LutangaiFonts.sans,
                                  fontSize: 11,
                                  color: LutangaiColors.muted,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const _CreditBlock(
                        title: 'Game design & direction',
                        lines: <String>['The LUTANGAI team'],
                      ),
                      const _CreditBlock(
                        title: 'Character art',
                        lines: <String>[
                          'Official LUTANGAI chibi runner sheet',
                          'Eight runners, nine poses each',
                        ],
                      ),
                      _CreditBlock(
                        title: 'Maps',
                        lines: <String>[
                          ...MapCatalog.raceMaps.map(
                            (m) => '${m.num} · ${m.name}',
                          ),
                          '∞ · ${MapCatalog.byId('endless-run').name}',
                        ],
                      ),
                      const _CreditBlock(
                        title: 'Engine',
                        lines: <String>[
                          'Flutter & Flame Engine, 60 Hz fixed step',
                          'Predictive look-ahead rivals',
                          'Seeded, validated track generation',
                        ],
                      ),
                      const _CreditBlock(
                        title: 'Sound',
                        lines: <String>[
                          'Official Lutangai SFX & BPM audio suite',
                        ],
                      ),
                      const _CreditBlock(
                        title: 'Type',
                        lines: <String>[
                          'Barlow Condensed · Inter · JetBrains Mono',
                        ],
                      ),
                      const _CreditBlock(
                        title: 'Rival names',
                        lines: <String>[
                          'Bolt · Kidlat · Hangin · Tala · Alon',
                          'Dagat · Ulan · Bituin · Sinag · Agos',
                        ],
                      ),
                      const SizedBox(height: 36),
                      const Text(
                        'THANKS FOR RUNNING',
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: LutangaiColors.accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        GameConstants.gameVersion,
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.mono,
                          fontSize: 12,
                          color: LutangaiColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            child: SafeArea(
              child: InkWell(
                onTap: () {
                  ref.read(audioServiceProvider).playSfx('click');
                  ref
                      .read(navigationProvider.notifier)
                      .goTo(AppScreen.mainMenu);
                },
                child: Container(
                  width: 40,
                  height: 40,
                  color: LutangaiColors.surface,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_back,
                    size: 20,
                    color: LutangaiColors.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontFamily: LutangaiFonts.display,
        fontSize: 14,
        letterSpacing: 2.0,
        fontWeight: FontWeight.w700,
        color: LutangaiColors.accent,
      ),
    );
  }
}

class _CreditBlock extends StatelessWidget {
  const _CreditBlock({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        children: <Widget>[
          _Heading(title),
          const SizedBox(height: 6),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                l,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.text,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
