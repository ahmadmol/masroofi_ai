import 'package:flutter/material.dart';

/// علامة مصروفي: محفظة تحمل موجة صوتية.
enum LogoVariant { full, round, foreground, monochrome }

class MasroofiLogo extends StatelessWidget {
  const MasroofiLogo({
    super.key,
    this.size = 96,
    this.variant = LogoVariant.full,
  });

  final double size;
  final LogoVariant variant;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: MasroofiLogoPainter(variant: variant)),
  );
}

/// المصدر المشترك للشعار داخل التطبيق وأيقونات Android.
class MasroofiLogoPainter extends CustomPainter {
  const MasroofiLogoPainter({this.variant = LogoVariant.full});

  final LogoVariant variant;
  static const _jade = Color(0xFF174E42);
  static const _deep = Color(0xFF0A211C);
  static const _mint = Color(0xFFABEDCF);
  static const _gold = Color(0xFFF9BD70);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Offset.zero & size;
    final adaptive =
        variant == LogoVariant.foreground || variant == LogoVariant.monochrome;

    if (!adaptive) {
      final background = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_jade, _deep],
        ).createShader(rect);
      if (variant == LogoVariant.round) {
        canvas.drawOval(rect, background);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(s * 0.235)),
          background,
        );
      }
    }

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final scale = s * (adaptive ? 0.86 : 1.16);
    canvas.scale(scale);
    final mono = variant == LogoVariant.monochrome;
    final outline = Paint()
      ..color = mono ? Colors.white : _mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.025
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final flap = Path()
      ..moveTo(-0.233, -0.116)
      ..lineTo(0.126, -0.221)
      ..quadraticBezierTo(0.177, -0.236, 0.194, -0.184)
      ..lineTo(0.213, -0.114);
    canvas.drawPath(flap, outline);
    final wallet = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-0.275, -0.12, 0.275, 0.197),
      const Radius.circular(0.059),
    );
    canvas.drawRRect(wallet, outline);

    final wave = Paint()
      ..color = mono ? Colors.white : _gold
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.025;
    const heights = [0.026, 0.072, 0.148, 0.102, 0.052];
    for (var i = 0; i < heights.length; i++) {
      final x = (i - 2) * 0.051;
      final half = heights[i] / 2;
      canvas.drawLine(Offset(x, 0.038 - half), Offset(x, 0.038 + half), wave);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MasroofiLogoPainter old) =>
      old.variant != variant;
}
