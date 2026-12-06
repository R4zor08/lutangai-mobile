import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../providers/app_providers.dart';
import '../widgets/arcade_widgets.dart';
import '../widgets/lutangai_logo.dart';

/// Official Splash screen ported from `TitleScreen.tsx` (`stage === 'splash'`).
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.autoAdvance = true});

  final bool autoAdvance;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
    if (widget.autoAdvance) {
      _timer = Timer(const Duration(milliseconds: 1450), () {
        if (mounted) {
          ref.read(navigationProvider.notifier).finishSplash();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _proceed() {
    _timer?.cancel();
    ref.read(navigationProvider.notifier).finishSplash();
  }

  @override
  Widget build(BuildContext context) {
    final short = isShortLandscape(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _proceed,
      child: Container(
        color: LutangaiColors.ink,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: _controller,
            curve: LutangaiMotion.ease,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(
              CurvedAnimation(parent: _controller, curve: LutangaiMotion.ease),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                LutangaiLogo(
                  size: short ? LogoSize.md : LogoSize.lg,
                  showTagline: true,
                ),
                SizedBox(height: short ? 12 : 18),
                const Text(
                  'GRAVITY RUNNER',
                  style: TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 12,
                    letterSpacing: 3.4,
                    color: LutangaiColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
