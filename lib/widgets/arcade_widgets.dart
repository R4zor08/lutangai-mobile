import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../providers/app_providers.dart';

/// Shared ease-out curve matching `EASE = [0.23, 1, 0.32, 1]` from React/Framer Motion.
abstract final class LutangaiMotion {
  static const Cubic ease = Cubic(0.23, 1, 0.32, 1);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 220);
}

/// Shared non-menu layout tokens used to keep web and mobile screens aligned.
abstract final class NonMenuLayout {
  static const double compactWidth = 980;
  static const double compactHeight = 620;
  static const double sectionGapCompact = 10;
  static const double sectionGapComfortable = 16;
  static const double pagePadCompact = 16;
  static const double pagePadComfortable = 28;

  static bool useCompact(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width <= compactWidth || size.height <= compactHeight;
  }
}

bool isShortLandscape(BuildContext context) {
  return NonMenuLayout.useCompact(context);
}

bool isUprightPhone(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.height > size.width && size.width < 600;
}

class AngleClipper extends CustomClipper<Path> {
  const AngleClipper({this.inset = 14});
  final double inset;

  @override
  Path getClip(Size size) {
    final cut = inset.clamp(0.0, size.width / 3);
    return Path()
      ..moveTo(cut, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width - cut, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant AngleClipper oldClipper) =>
      oldClipper.inset != inset;
}

enum ArcadeButtonVariant { primary, secondary, ghost }

enum ArcadeButtonSize { sm, md, lg }

/// Angled arcade button ported from `src/shared/ui/ArcadeButton.tsx`.
class ArcadeButton extends ConsumerStatefulWidget {
  const ArcadeButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = ArcadeButtonVariant.secondary,
    this.size = ArcadeButtonSize.md,
    this.icon,
    this.trailing,
    this.expand = false,
    this.pendingTag,
  });

  final String label;
  final VoidCallback? onPressed;
  final ArcadeButtonVariant variant;
  final ArcadeButtonSize size;
  final IconData? icon;
  final Widget? trailing;
  final bool expand;
  final String? pendingTag;

  @override
  ConsumerState<ArcadeButton> createState() => _ArcadeButtonState();
}

class _ArcadeButtonState extends ConsumerState<ArcadeButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final short = isShortLandscape(context);

    final double height;
    final double fontSize;
    final double hPad;
    switch (widget.size) {
      case ArcadeButtonSize.lg:
        height = short ? 46 : 56;
        fontSize = short ? 20 : 24;
        hPad = 28;
      case ArcadeButtonSize.md:
        height = 44;
        fontSize = 18;
        hPad = 24;
      case ArcadeButtonSize.sm:
        height = 36;
        fontSize = 15;
        hPad = 16;
    }

    final Color bg;
    final Color fg;
    switch (widget.variant) {
      case ArcadeButtonVariant.primary:
        bg = _hovered ? LutangaiColors.accentHi : LutangaiColors.accent;
        fg = LutangaiColors.ink;
      case ArcadeButtonVariant.secondary:
        bg = _hovered ? LutangaiColors.surfaceHi : LutangaiColors.surface;
        fg = LutangaiColors.text;
      case ArcadeButtonVariant.ghost:
        bg = _hovered ? LutangaiColors.bg2 : Colors.transparent;
        fg = _hovered ? LutangaiColors.text : LutangaiColors.muted;
    }

    return Opacity(
      opacity: disabled ? 0.4 : 1.0,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
          onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: disabled
              ? null
              : () {
                  ref.read(audioServiceProvider).playSfx('click');
                  widget.onPressed?.call();
                },
          child: AnimatedScale(
            scale: _pressed ? 0.98 : 1.0,
            duration: LutangaiMotion.fast,
            curve: LutangaiMotion.ease,
            child: ClipPath(
              clipper: const AngleClipper(inset: 14),
              child: AnimatedContainer(
                duration: LutangaiMotion.fast,
                curve: LutangaiMotion.ease,
                height: height,
                width: widget.expand ? double.infinity : null,
                padding: EdgeInsets.symmetric(horizontal: hPad),
                color: bg,
                child: Row(
                  mainAxisSize: widget.expand
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (widget.icon != null) ...<Widget>[
                      Icon(widget.icon, size: fontSize * 0.85, color: fg),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        widget.label.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: LutangaiFonts.display,
                          fontSize: fontSize,
                          fontWeight: FontWeight.w800,
                          fontStyle: FontStyle.italic,
                          letterSpacing: 0.7,
                          color: fg,
                        ),
                      ),
                    ),
                    if (widget.pendingTag != null) ...<Widget>[
                      const SizedBox(width: 8),
                      PendingPhaseBadge(
                        label: widget.pendingTag!,
                        darkText: widget.variant == ArcadeButtonVariant.primary,
                      ),
                    ],
                    if (widget.trailing != null) ...<Widget>[
                      const SizedBox(width: 8),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Square - / + button beside numeric settings (`src/shared/ui/StepButton.tsx`).
class StepButton extends ConsumerWidget {
  const StepButton({
    super.key,
    required this.icon,
    required this.semanticsLabel,
    this.onPressed,
  });

  final IconData icon;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disabled = onPressed == null;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Opacity(
        opacity: disabled ? 0.3 : 1.0,
        child: InkWell(
          onTap: disabled
              ? null
              : () {
                  ref.read(audioServiceProvider).playSfx('click');
                  onPressed?.call();
                },
          child: Container(
            width: 36,
            height: 36,
            color: LutangaiColors.surface,
            alignment: Alignment.center,
            child: Icon(icon, size: 16, color: LutangaiColors.text),
          ),
        ),
      ),
    );
  }
}

/// Paired `- value +` stepper built from two [StepButton]s.
class StepCounter extends StatelessWidget {
  const StepCounter({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        StepButton(
          icon: Icons.remove,
          semanticsLabel: 'Decrease',
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        Container(
          width: 34,
          height: 36,
          color: LutangaiColors.bg,
          alignment: Alignment.center,
          child: Text(
            '$value',
            style: const TextStyle(
              fontFamily: LutangaiFonts.mono,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: LutangaiColors.text,
            ),
          ),
        ),
        StepButton(
          icon: Icons.add,
          semanticsLabel: 'Increase',
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

/// Segmented control matching React `Segmented` in RaceSetup & Lobby.
class SegmentedBar<T> extends ConsumerWidget {
  const SegmentedBar({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.dangerValue,
    this.compact = false,
  });

  final T value;
  final List<({T value, String label})> options;
  final ValueChanged<T> onChanged;
  final T? dangerValue;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: LutangaiColors.bg,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < options.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _SegmentItem(
                label: options[i].label,
                selected: options[i].value == value,
                isDanger:
                    dangerValue != null && options[i].value == dangerValue,
                compact: compact,
                onTap: () {
                  ref.read(audioServiceProvider).playSfx('click');
                  onChanged(options[i].value);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.label,
    required this.selected,
    required this.isDanger,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDanger;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (isDanger ? LutangaiColors.danger : LutangaiColors.accent)
        : Colors.transparent;
    final fg = selected ? LutangaiColors.ink : LutangaiColors.muted;
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: LutangaiMotion.fast,
        height: compact ? 32 : 36,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        color: bg,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: LutangaiFonts.sans,
            fontSize: compact ? 12 : 13,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );
  }
}

/// Clear indicator for UI controls awaiting Phase 5B.3 gameplay engine or Phase 5B.4 networking.
class PendingPhaseBadge extends StatelessWidget {
  const PendingPhaseBadge({
    super.key,
    required this.label,
    this.darkText = false,
    this.color,
  });

  final String label;
  final bool darkText;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? LutangaiColors.shield;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: darkText
            ? LutangaiColors.ink.withValues(alpha: 0.16)
            : LutangaiColors.ink.withValues(alpha: 0.85),
        border: Border.all(
          color: darkText
              ? LutangaiColors.ink.withValues(alpha: 0.45)
              : accent.withValues(alpha: 0.7),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: LutangaiFonts.mono,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: darkText ? LutangaiColors.ink : accent,
        ),
      ),
    );
  }
}

/// Checkered start/finish band matching CSS `.checker`.
class CheckerStrip extends StatelessWidget {
  const CheckerStrip({super.key, this.cellSize = 6});
  final double cellSize;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _CheckerPainter(cellSize: cellSize));
  }
}

class _CheckerPainter extends CustomPainter {
  const _CheckerPainter({required this.cellSize});
  final double cellSize;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = LutangaiColors.text);
    final dark = Paint()..color = LutangaiColors.ink;
    final cols = (size.width / cellSize).ceil();
    final rows = (size.height / cellSize).ceil();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if ((r + c).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(c * cellSize, r * cellSize, cellSize, cellSize),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerPainter oldDelegate) =>
      oldDelegate.cellSize != cellSize;
}

/// Diagonal yellow/charcoal hazard stripe matching CSS `.hazard`.
class HazardStripe extends StatelessWidget {
  const HazardStripe({super.key, this.stripeWidth = 8});
  final double stripeWidth;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: CustomPaint(painter: _HazardPainter(stripeWidth: stripeWidth)),
    );
  }
}

class _HazardPainter extends CustomPainter {
  const _HazardPainter({required this.stripeWidth});
  final double stripeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = LutangaiColors.ink);
    final yellow = Paint()..color = LutangaiColors.accent;
    final step = stripeWidth * 2;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeWidth, size.height)
        ..lineTo(x + stripeWidth + size.height, 0)
        ..lineTo(x + size.height, 0)
        ..close();
      canvas.drawPath(path, yellow);
    }
  }

  @override
  bool shouldRepaint(covariant _HazardPainter oldDelegate) =>
      oldDelegate.stripeWidth != stripeWidth;
}
