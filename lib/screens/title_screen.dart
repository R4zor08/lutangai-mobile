import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../characters/character_catalog.dart';
import '../config/asset_manifest.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../services/system_ui_service.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/runner_sprite.dart';

/// Official Title screen ported from `TitleScreen.tsx` (`stage === 'title'`).
class TitleScreen extends ConsumerStatefulWidget {
  const TitleScreen({super.key});

  @override
  ConsumerState<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends ConsumerState<TitleScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _start() {
    ref.read(audioServiceProvider).playSfx('click');
    ref.read(navigationProvider.notifier).startFromTitle();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final selected = CharacterCatalog.byId(profile.charId);
    final short = isShortLandscape(context);

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.space ||
                e.logicalKey == LogicalKeyboardKey.enter)) {
          _start();
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _start,
        child: Scaffold(
          backgroundColor: LutangaiColors.ink,
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Key art backdrop matching menu.jpg + dark vignette
              Opacity(
                opacity: 0.28,
                child: Image.asset(
                  LutangaiAssets.menuBackground,
                  fit: BoxFit.cover,
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.15),
                    radius: 1.05,
                    colors: <Color>[
                      LutangaiColors.ink.withValues(alpha: 0.45),
                      LutangaiColors.ink.withValues(alpha: 0.92),
                    ],
                  ),
                ),
              ),
              // Parade of chibi runners along the bottom baseline
              Positioned(
                left: 0,
                right: 0,
                bottom: short ? 8 : 20,
                child: IgnorePointer(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: SizedBox(
                      width: MediaQuery.sizeOf(context).width,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          for (final c in CharacterCatalog.all)
                            Opacity(
                              opacity: c.id == selected.id ? 0.95 : 0.45,
                              child: RunnerSprite(
                                charId: c.id,
                                outfitId: profile.wornOutfitFor(c.id).id,
                                pose: RunnerPose.run,
                                scale: short ? 2.1 : 2.8,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Center logo + start button + controls hint
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    LutangaiLogo(
                      size: short ? LogoSize.md : LogoSize.lg,
                      showTagline: true,
                    ),
                    SizedBox(height: short ? 14 : 22),
                    FadeTransition(
                      opacity: Tween<double>(
                        begin: 0.72,
                        end: 1.0,
                      ).animate(_pulse),
                      child: ArcadeButton(
                        label: SystemUi.isHandheld
                            ? 'TAP TO START'
                            : 'PRESS SPACE OR TAP TO START',
                        size: short ? ArcadeButtonSize.md : ArcadeButtonSize.lg,
                        onPressed: _start,
                      ),
                    ),
                    SizedBox(height: short ? 10 : 16),
                    Container(
                      color: LutangaiColors.ink.withValues(alpha: 0.8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        SystemUi.isHandheld
                            ? 'Tap Flip to switch gravity · Up to 8 racers'
                            : 'Space, click or tap to switch gravity · Up to 8 racers',
                        style: const TextStyle(
                          fontFamily: LutangaiFonts.sans,
                          fontSize: 12,
                          color: LutangaiColors.muted,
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
