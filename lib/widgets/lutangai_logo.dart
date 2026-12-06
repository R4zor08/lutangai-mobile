import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'arcade_widgets.dart';

enum LogoSize { sm, md, lg }

/// Official LUTANGAI logo widget matching `src/shared/ui/Logo.tsx` & `server/public/icon.svg`.
class LutangaiLogo extends StatelessWidget {
  const LutangaiLogo({
    super.key,
    this.size = LogoSize.lg,
    this.showTagline = true,
  });

  final LogoSize size;
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    final short = isShortLandscape(context);
    final double fontSize;
    final double markSize;
    final double indent;
    switch (size) {
      case LogoSize.lg:
        fontSize = short ? 46 : 72;
        markSize = short ? 40 : 64;
        indent = short ? 48 : 76;
      case LogoSize.md:
        fontSize = short ? 36 : 48;
        markSize = short ? 32 : 40;
        indent = short ? 40 : 50;
      case LogoSize.sm:
        fontSize = 30;
        markSize = 28;
        indent = 36;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: markSize,
              height: markSize,
              child: const CustomPaint(painter: _RunnerMarkPainter()),
            ),
            const SizedBox(width: 10),
            RichText(
              text: TextSpan(
                style: TextStyle(
                  fontFamily: LutangaiFonts.display,
                  fontSize: fontSize,
                  height: 0.85,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: -0.5,
                  shadows: const <Shadow>[
                    Shadow(offset: Offset(3, 3), color: LutangaiColors.ink),
                    Shadow(offset: Offset(5, 5), color: Color(0xFF0B0E12)),
                  ],
                ),
                children: const <TextSpan>[
                  TextSpan(
                    text: 'LUTANG',
                    style: TextStyle(color: LutangaiColors.text),
                  ),
                  TextSpan(
                    text: 'AI',
                    style: TextStyle(color: LutangaiColors.accent),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: short ? 4 : 8),
        Padding(
          padding: EdgeInsets.only(left: indent),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Transform(
                transform: Matrix4.skewX(-0.55),
                child: Container(
                  width: fontSize * 2.05,
                  height: 6,
                  color: LutangaiColors.accent,
                ),
              ),
              const SizedBox(width: 6),
              Transform(
                transform: Matrix4.skewX(-0.55),
                child: Container(
                  width: 24,
                  height: 6,
                  color: LutangaiColors.accent.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(width: 6),
              Transform(
                transform: Matrix4.skewX(-0.55),
                child: Container(
                  width: 12,
                  height: 6,
                  color: LutangaiColors.accent.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ),
        if (showTagline) ...<Widget>[
          SizedBox(height: short ? 4 : 10),
          Padding(
            padding: EdgeInsets.only(left: indent),
            child: Text(
              'Flip. Run. Survive. Win.',
              style: TextStyle(
                fontFamily: LutangaiFonts.display,
                fontSize: size == LogoSize.lg && !short ? 20 : 16,
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.italic,
                letterSpacing: 0.6,
                color: LutangaiColors.muted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RunnerMarkPainter extends CustomPainter {
  const _RunnerMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 48.0;
    final sy = size.height / 48.0;
    canvas.save();
    canvas.scale(sx, sy);

    final goldStroke = Paint()
      ..color = LutangaiColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    final goldFill = Paint()..color = LutangaiColors.accent;
    final whiteStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    final whiteFill = Paint()..color = Colors.white;
    final inkStroke = Paint()
      ..color = LutangaiColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final topArc = Path()
      ..moveTo(8, 18)
      ..arcToPoint(
        const Offset(38, 12),
        radius: const Radius.circular(18),
        clockwise: true,
      );
    canvas.drawPath(topArc, goldStroke);

    final topHead = Path()
      ..moveTo(34, 6)
      ..lineTo(42, 12)
      ..lineTo(33, 16)
      ..close();
    canvas.drawPath(topHead, goldFill);

    final botArc = Path()
      ..moveTo(40, 30)
      ..arcToPoint(
        const Offset(10, 36),
        radius: const Radius.circular(18),
        clockwise: true,
      );
    canvas.drawPath(botArc, whiteStroke);

    final botHead = Path()
      ..moveTo(14, 42)
      ..lineTo(6, 36)
      ..lineTo(15, 32)
      ..close();
    canvas.drawPath(botHead, whiteFill);

    const head = Rect.fromLTWH(21, 13, 7, 7);
    canvas.drawRect(head, whiteFill);
    canvas.drawRect(head, inkStroke);

    final body = Path()
      ..moveTo(20, 21)
      ..relativeLineTo(8, 0)
      ..relativeLineTo(2, 7)
      ..relativeLineTo(-3, 0)
      ..relativeLineTo(-1, -3)
      ..relativeLineTo(-2, 4)
      ..relativeLineTo(3, 6)
      ..relativeLineTo(-3, 0)
      ..relativeLineTo(-3, -5)
      ..relativeLineTo(-3, 5)
      ..relativeLineTo(-3, 0)
      ..relativeLineTo(4, -8)
      ..close();
    canvas.drawPath(body, whiteFill);
    canvas.drawPath(body, inkStroke);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
