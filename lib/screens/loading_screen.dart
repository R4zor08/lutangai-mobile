import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../services/sprite_cache.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/lutangai_logo.dart';
import '../widgets/runner_sprite.dart';

/// Official Loading screen ported from `fAnowYyn841YNq6YdqGhe4.frame/index.tsx`.
class LoadingScreen extends ConsumerStatefulWidget {
  const LoadingScreen({super.key, this.autoStart = true});

  final bool autoStart;

  @override
  ConsumerState<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends ConsumerState<LoadingScreen> {
  double _progress = 0.0;
  String _stageText = 'Loading sprites and tracks';
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runPreload());
    }
  }

  Future<void> _runPreload() async {
    await SpriteAssetCache.instance.preloadAll(
      onProgress: (p) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _stageText = p < 0.65
              ? 'Loading runner atlases'
              : p < 0.99
              ? 'Loading track backdrops'
              : 'Ready';
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _progress = 1.0;
      _stageText = 'Ready';
      _completed = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (mounted) {
      ref.read(navigationProvider.notifier).finishLoading();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final short = isShortLandscape(context);
    final pct = (_progress * 100).round().clamp(0, 100);

    return Scaffold(
      backgroundColor: LutangaiColors.ink,
      body: Stack(
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: LutangaiLogo(
                        size: short ? LogoSize.sm : LogoSize.md,
                      ),
                    ),
                    SizedBox(height: short ? 16 : 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        RunnerSprite(
                          charId: profile.charId,
                          outfitId: profile.wornOutfitFor(profile.charId).id,
                          pose: RunnerPose.run,
                          scale: short ? 2.4 : 3.2,
                        ),
                      ],
                    ),
                    SizedBox(height: short ? 14 : 20),
                    Container(
                      height: 8,
                      width: double.infinity,
                      color: LutangaiColors.surface,
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: _progress.clamp(0.03, 1.0),
                        child: Container(color: LutangaiColors.accent),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          _stageText,
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.sans,
                            fontSize: 13,
                            color: LutangaiColors.muted,
                          ),
                        ),
                        Text(
                          '$pct%',
                          style: const TextStyle(
                            fontFamily: LutangaiFonts.mono,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: LutangaiColors.accent,
                          ),
                        ),
                      ],
                    ),
                    if (_completed) ...<Widget>[
                      const SizedBox(height: 16),
                      ArcadeButton(
                        label: 'Continue',
                        size: ArcadeButtonSize.sm,
                        onPressed: () => ref
                            .read(navigationProvider.notifier)
                            .finishLoading(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
