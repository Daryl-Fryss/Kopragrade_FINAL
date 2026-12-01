import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The KopraGrade wordmark: the product name, split into ink and gold.
class KopraWordmark extends StatelessWidget {
  const KopraWordmark({
    super.key,
    this.fontSize = 26,
    this.color = KopraPalette.paper,
    this.accent = KopraPalette.sunshine,
    this.showUnderline = true,
  });

  final double fontSize;
  final Color color;
  final Color accent;
  final bool showUnderline;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Kopra',
                style: TextStyle(
                  color: color,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                  height: 1.12,
                ),
              ),
              TextSpan(
                text: 'Grade',
                style: TextStyle(
                  color: accent,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.9,
                  height: 1.12,
                ),
              ),
            ],
          ),
        ),
        if (showUnderline) ...[
          const SizedBox(height: 6),
          Container(
            width: fontSize * 1.9,
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                colors: [
                  accent.withAlpha(0),
                  accent,
                  accent.withAlpha(0),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A stylised copra landscape drawn entirely in Dart.
///
/// It uses only the shared palette, so the artwork follows the app theme and
/// never depends on a network image or an extra asset.
class CopraScene extends StatelessWidget {
  const CopraScene({super.key, this.alignment = Alignment.center});

  /// Which part of the 4:3 scene stays visible when the panel is a different
  /// shape. `cover` scales uniformly, so the sun and copra never turn into
  /// stretched ellipses on tall or wide panels.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        alignment: alignment,
        child: const SizedBox(
          width: 400,
          height: 300,
          child: CustomPaint(painter: _CopraScenePainter()),
        ),
      ),
    );
  }
}

class _CopraScenePainter extends CustomPainter {
  const _CopraScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 400;
    final sy = size.height / 300;
    canvas.save();
    canvas.scale(sx, sy);

    const rect = Rect.fromLTWH(0, 0, 400, 300);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF061A12),
            KopraPalette.leafDark,
            KopraPalette.leaf,
          ],
          stops: [0, 0.56, 1],
        ).createShader(rect),
    );

    const sun = Offset(318, 74);
    canvas.drawCircle(
      sun,
      86,
      Paint()
        ..shader = RadialGradient(
          colors: [
            KopraPalette.sunshine.withAlpha(150),
            KopraPalette.sunshine.withAlpha(0),
          ],
        ).createShader(Rect.fromCircle(center: sun, radius: 86)),
    );
    canvas.drawCircle(
      sun,
      34,
      Paint()..color = KopraPalette.sunshine.withAlpha(26),
    );
    canvas.drawCircle(
      sun,
      24,
      Paint()..color = KopraPalette.sunshine.withAlpha(235),
    );

    // Three soft hills, back to front.
    final backHill = Path()
      ..moveTo(0, 198)
      ..quadraticBezierTo(110, 158, 220, 196)
      ..quadraticBezierTo(320, 220, 400, 176)
      ..lineTo(400, 300)
      ..lineTo(0, 300)
      ..close();
    canvas.drawPath(backHill, Paint()..color = const Color(0xFF1B4D3A));

    final midHill = Path()
      ..moveTo(0, 224)
      ..quadraticBezierTo(120, 194, 245, 224)
      ..quadraticBezierTo(335, 244, 400, 214)
      ..lineTo(400, 300)
      ..lineTo(0, 300)
      ..close();
    canvas.drawPath(midHill, Paint()..color = const Color(0xFF143D2E));

    final frontHill = Path()
      ..moveTo(0, 252)
      ..quadraticBezierTo(140, 232, 262, 254)
      ..quadraticBezierTo(342, 266, 400, 244)
      ..lineTo(400, 300)
      ..lineTo(0, 300)
      ..close();
    canvas.drawPath(frontHill, Paint()..color = const Color(0xFF0D3024));

    // Field rows.
    final rowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = KopraPalette.sunshine.withAlpha(40);
    for (var i = 0; i < 3; i++) {
      final y = 258.0 + i * 14;
      canvas.drawPath(
        Path()
          ..moveTo(0, y)
          ..quadraticBezierTo(120, y - 10, 240, y + 2)
          ..quadraticBezierTo(330, y + 10, 400, y - 4),
        rowPaint,
      );
    }

    _palm(canvas, const Offset(52, 214), 0.95);
    _palm(canvas, const Offset(350, 222), 0.72);

    _copra(canvas, const Offset(330, 276), 0.85, -0.18);
    _copra(canvas, const Offset(358, 288), 0.7, 0.28);
    _copra(canvas, const Offset(302, 290), 0.65, 0.12);

    _leaf(canvas, const Offset(70, 62), 0.9, -0.5, KopraPalette.sunshine.withAlpha(70));
    _leaf(canvas, const Offset(128, 116), 0.7, 0.4, KopraPalette.sunshine.withAlpha(50));
    _leaf(canvas, const Offset(286, 46), 0.6, -0.2, KopraPalette.paper.withAlpha(38));

    canvas.restore();
  }

  void _palm(Canvas canvas, Offset base, double s) {
    final trunkTop = base.translate(2 * s, -52 * s);
    canvas.drawLine(
      base,
      trunkTop,
      Paint()
        ..color = const Color(0xFF09241A)
        ..strokeWidth = 4.5 * s
        ..strokeCap = StrokeCap.round,
    );
    final frond = Paint()
      ..color = const Color(0xFF0D3124)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4 * s
      ..strokeCap = StrokeCap.round;
    for (final angle in <double>[-1.25, -0.7, -0.15, 0.45, 1.05]) {
      final end = trunkTop.translate(
        28 * s * math.sin(angle),
        -16 * s * math.cos(angle) + 4 * s,
      );
      final control = trunkTop.translate(
        14 * s * math.sin(angle),
        -22 * s * math.cos(angle),
      );
      canvas.drawPath(
        Path()
          ..moveTo(trunkTop.dx, trunkTop.dy)
          ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy),
        frond,
      );
    }
  }

  void _copra(Canvas canvas, Offset center, double s, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: 38 * s,
        height: 26 * s,
      ),
      Paint()..color = KopraPalette.shell,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, -1.5 * s),
        width: 31 * s,
        height: 20 * s,
      ),
      Paint()..color = KopraPalette.flesh,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: 15 * s,
        height: 9 * s,
      ),
      Paint()..color = KopraPalette.leafDark,
    );
    canvas.restore();
  }

  void _leaf(Canvas canvas, Offset at, double s, double angle, Color color) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(9 * s, -8 * s, 17 * s, 0)
        ..quadraticBezierTo(9 * s, 8 * s, 0, 0)
        ..close(),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CopraScenePainter oldDelegate) => false;
}

/// A glowing arc with a star, used behind the splash wordmark.
class GlowArc extends StatelessWidget {
  const GlowArc({super.key, this.width = 240, this.height = 110});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: const _GlowArcPainter(),
    );
  }
}

class _GlowArcPainter extends CustomPainter {
  const _GlowArcPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * 0.06,
      size.height * 0.48,
      size.width * 0.88,
      size.height * 1.12,
    );
    final path = Path()
      ..addArc(rect, math.pi * 1.08, math.pi * 0.84);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            KopraPalette.sunshine,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0, 0.35, 0.82, 1],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    const angle = math.pi * 1.08 + math.pi * 0.84;
    final center = rect.center;
    final end = Offset(
      center.dx + rect.width / 2 * math.cos(angle),
      center.dy + rect.height / 2 * math.sin(angle),
    );
    canvas.drawCircle(
      end,
      16,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withAlpha(150), Colors.transparent],
        ).createShader(Rect.fromCircle(center: end, radius: 16)),
    );
    _star(canvas, end, 5.5);
  }

  void _star(Canvas canvas, Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = -math.pi / 2 + i * math.pi / 4;
      final reach = i.isEven ? radius : radius * 0.32;
      final point = Offset(
        center.dx + math.cos(angle) * reach,
        center.dy + math.sin(angle) * reach,
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _GlowArcPainter oldDelegate) => false;
}
