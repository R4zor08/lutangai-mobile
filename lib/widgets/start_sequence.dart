import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/enums.dart';
import '../models/race_ui_models.dart';
import '../services/system_ui_service.dart';
import 'arcade_widgets.dart';
import 'runner_sprite.dart';

/// Checkered starting gate + grid lineup + 3/2/1/GO countdown ported from `StartSequence.tsx`.
class StartSequenceOverlay extends StatelessWidget {
  const StartSequenceOverlay({super.key, required this.hud});

  final HudState hud;

  @override
  Widget build(BuildContext context) {
    final go = hud.phase == RacePhase.racing;
    final lineup = hud.phase == RacePhase.lineup;
    final lit = go
        ? 3
        : hud.phase == RacePhase.countdown
        ? hud.lights.clamp(0, 3)
        : 0;
    final countText = go
        ? 'GO!'
        : (hud.phase == RacePhase.countdown &&
              hud.lights >= 1 &&
              hud.lights <= 3)
        ? '${4 - hud.lights}'
        : null;
    final short = isShortLandscape(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _StartGate(lit: lit, go: go, short: short),
        SizedBox(height: short ? 8 : 14),
        if (lineup)
          _StartingGrid(field: hud.field, short: short)
        else if (countText != null)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              countText,
              key: ValueKey<String>(countText),
              style: TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: short ? 84 : 128,
                height: 0.9,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: go ? LutangaiColors.accent : LutangaiColors.text,
                shadows: const <Shadow>[
                  Shadow(offset: Offset(5, 5), color: LutangaiColors.ink),
                  Shadow(offset: Offset(-2, -2), color: LutangaiColors.ink),
                ],
              ),
            ),
          )
        else
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'READY',
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: short ? 48 : 64,
                  height: 0.95,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: LutangaiColors.text,
                  shadows: const <Shadow>[
                    Shadow(offset: Offset(4, 4), color: LutangaiColors.ink),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                color: LutangaiColors.ink.withValues(alpha: 0.8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                child: Text(
                  SystemUi.isHandheld
                      ? 'Tap Flip to switch gravity'
                      : 'Space, click or tap to flip gravity',
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: LutangaiColors.text,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _StartGate extends StatelessWidget {
  const _StartGate({required this.lit, required this.go, required this.short});

  final int lit;
  final bool go;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final lightSize = short ? 20.0 : 30.0;
    return Container(
      decoration: const BoxDecoration(
        boxShadow: <BoxShadow>[
          BoxShadow(offset: Offset(4, 4), color: LutangaiColors.ink),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(width: short ? 30 : 44, child: const CheckerStrip()),
            Container(
              color: LutangaiColors.ink,
              padding: EdgeInsets.symmetric(
                horizontal: short ? 12 : 16,
                vertical: short ? 6 : 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < 3; i++) ...<Widget>[
                    if (i > 0) SizedBox(width: short ? 8 : 12),
                    _GateLight(
                      size: lightSize,
                      color: go
                          ? LutangaiColors.success
                          : (i < lit
                                ? LutangaiColors.danger
                                : LutangaiColors.surface),
                      glow: go
                          ? LutangaiColors.success.withValues(alpha: 0.35)
                          : (i < lit
                                ? LutangaiColors.danger.withValues(alpha: 0.35)
                                : null),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: short ? 30 : 44, child: const CheckerStrip()),
          ],
        ),
      ),
    );
  }
}

class _GateLight extends StatelessWidget {
  const _GateLight({required this.size, required this.color, this.glow});

  final double size;
  final Color color;
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: const Color(0xFF0B0E12), width: 2),
        boxShadow: glow == null
            ? null
            : <BoxShadow>[
                BoxShadow(color: glow!, spreadRadius: 3, blurRadius: 0),
              ],
      ),
    );
  }
}

class _StartingGrid extends StatelessWidget {
  const _StartingGrid({required this.field, required this.short});

  final List<HudRacer> field;
  final bool short;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: short ? 6 : 10,
      runSpacing: 8,
      children: <Widget>[
        for (var i = 0; i < field.length; i++)
          _GridSlot(index: i, racer: field[i], short: short),
      ],
    );
  }
}

class _GridSlot extends StatelessWidget {
  const _GridSlot({
    required this.index,
    required this.racer,
    required this.short,
  });

  final int index;
  final HudRacer racer;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final slotW = short ? 68.0 : 88.0;
    return SizedBox(
      width: slotW,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: <Widget>[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: racer.isPlayer
                    ? LutangaiColors.accent
                    : LutangaiColors.ink,
                child: Text(
                  racer.isPlayer ? 'YOU' : racer.name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LutangaiFonts.display,
                    fontSize: short ? 11 : 13,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: racer.isPlayer
                        ? LutangaiColors.ink
                        : LutangaiColors.text,
                  ),
                ),
              ),
              Container(width: 1.5, height: 6, color: racer.color),
              Transform(
                transform: Matrix4.skewX(-0.1),
                alignment: Alignment.center,
                child: Container(
                  width: slotW,
                  decoration: BoxDecoration(
                    color: racer.isPlayer
                        ? LutangaiColors.accent.withValues(alpha: 0.9)
                        : LutangaiColors.ink.withValues(alpha: 0.8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(height: 4, color: racer.color),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Transform(
                          transform: Matrix4.skewX(0.1),
                          alignment: Alignment.center,
                          child: RunnerSprite(
                            charId: racer.charId,
                            pose: RunnerPose.ready,
                            scale: short ? 2.0 : 2.6,
                          ),
                        ),
                      ),
                      Transform(
                        transform: Matrix4.skewX(0.1),
                        alignment: Alignment.center,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            'P${index + 1}',
                            style: TextStyle(
                              fontFamily: LutangaiFonts.mono,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: racer.isPlayer
                                  ? LutangaiColors.ink
                                  : LutangaiColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (racer.emoteText != null)
            Positioned(
              top: -22,
              child: Container(
                color: LutangaiColors.text,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  racer.emoteText!.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: LutangaiFonts.mono,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: LutangaiColors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
