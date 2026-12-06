import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../providers/app_providers.dart';
import 'arcade_widgets.dart';
import 'runner_sprite.dart';

/// Wraps any screen and overlays [RotatePromptOverlay] automatically on narrow upright phones.
class LandscapeGuard extends ConsumerWidget {
  const LandscapeGuard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isUprightPhone(context)) {
      final charId = ref.watch(profileProvider.select((p) => p.charId));
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          child,
          RotatePromptOverlay(charId: charId),
        ],
      );
    }
    return child;
  }
}

/// Upright prompt overlay matching `RotatePrompt.tsx` when held portrait on narrow phones.
class RotatePromptOverlay extends StatefulWidget {
  const RotatePromptOverlay({super.key, required this.charId});

  final String charId;

  @override
  State<RotatePromptOverlay> createState() => _RotatePromptOverlayState();
}

class _RotatePromptOverlayState extends State<RotatePromptOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _angleFor(double t) {
    if (t < 0.35) return 0;
    if (t < 0.47) {
      final k = LutangaiMotion.ease.transform((t - 0.35) / 0.12);
      return -math.pi / 2 * k;
    }
    if (t < 0.88) return -math.pi / 2;
    final k = LutangaiMotion.ease.transform((t - 0.88) / 0.12);
    return -math.pi / 2 * (1 - k);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Material(
      color: LutangaiColors.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (_, child) => Transform.rotate(
                      angle: reduce ? 0 : _angleFor(_controller.value),
                      child: child,
                    ),
                    child: Container(
                      width: 84,
                      height: 132,
                      decoration: BoxDecoration(
                        color: LutangaiColors.bg2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: LutangaiColors.text,
                          width: 4,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: math.pi / 2,
                        child: RunnerSprite(
                          charId: widget.charId,
                          pose: RunnerPose.run,
                          scale: 2.0,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  RichText(
                    textAlign: TextAlign.center,
                    text: const TextSpan(
                      style: TextStyle(
                        fontFamily: LutangaiFonts.display,
                        fontSize: 40,
                        height: 0.9,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                      ),
                      children: <TextSpan>[
                        TextSpan(
                          text: 'TURN YOUR\n',
                          style: TextStyle(color: LutangaiColors.text),
                        ),
                        TextSpan(
                          text: 'SCREEN SIDEWAYS',
                          style: TextStyle(color: LutangaiColors.accent),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'LUTANGAI plays in landscape on phones and tablets, so the track ahead always fits.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: LutangaiFonts.sans,
                      fontSize: 14,
                      color: LutangaiColors.muted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ArcadeButton(
                    variant: ArcadeButtonVariant.primary,
                    size: ArcadeButtonSize.md,
                    icon: Icons.screen_rotation,
                    label: 'Lock landscape',
                    onPressed: () {
                      SystemChrome.setPreferredOrientations(<DeviceOrientation>[
                        DeviceOrientation.landscapeLeft,
                        DeviceOrientation.landscapeRight,
                      ]);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
