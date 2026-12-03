import 'dart:math' as math;

import 'package:flutter/material.dart';

/// شعار «مصروفي»: عملة ذهبية في وسطها ميكروفون زمردي، تحيط بها موجتا صوت،
/// فوق خلفية زمردية عميقة مع حلقات خفيفة (لغة إحسان + المدرسة).
///
/// المصدر الوحيد للشعار: يُرسم داخل التطبيق ويُصدَّر منه أيقونات Android
/// عبر `tool/branding/generate_icons_test.dart`.
enum LogoVariant {
  /// الشعار الكامل بخلفية مربعة دائرية الزوايا.
  full,

  /// الشعار بخلفية دائرية (ic_launcher_round).
  round,

  /// المقدمة فقط بخلفية شفافة (طبقة الأيقونة التكيفية 108dp).
  foreground,

  /// صورة ظلية بيضاء للأيقونات الملوّنة بالسمة (Android 13+).
  monochrome,
}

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

class MasroofiLogoPainter extends CustomPainter {
  const MasroofiLogoPainter({this.variant = LogoVariant.full});

  final LogoVariant variant;

  static const _emeraldLight = Color(0xFF17A386);
  static const _emerald = Color(0xFF0B4A3D);
  static const _emeraldDeep = Color(0xFF05241E);
  static const _goldLight = Color(0xFFF6E2AE);
  static const _gold = Color(0xFFD4B36E);
  static const _goldDeep = Color(0xFF9C7A3C);
  static const _ink = Color(0xFF073028);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final rect = Offset.zero & size;

    switch (variant) {
      case LogoVariant.full:
      case LogoVariant.round:
        final shape = variant == LogoVariant.round
            ? (Path()..addOval(rect))
            : (Path()
              ..addRRect(RRect.fromRectAndRadius(
                rect,
                Radius.circular(s * 0.235),
              )));
        canvas.save();
        canvas.clipPath(shape);
        _background(canvas, rect, s);
        _mark(canvas, c, s * 0.80);
        canvas.restore();
      case LogoVariant.foreground:
        // منطقة الأمان في الأيقونة التكيفية = 66/108 من القماش.
        _mark(canvas, c, s * 0.56);
      case LogoVariant.monochrome:
        _mark(canvas, c, s * 0.56, mono: true);
    }
  }

  void _background(Canvas canvas, Rect rect, double s) {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_emeraldLight, _emerald, _emeraldDeep],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );
    // هالة ضوئية وحلقات خفيفة من الزاوية العلوية.
    final halo = Offset(rect.left + s * 0.18, rect.top + s * 0.12);
    canvas.drawCircle(
      halo,
      s * 0.75,
      Paint()
        ..shader = RadialGradient(colors: [
          Colors.white.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: halo, radius: s * 0.75)),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.006;
    for (var i = 0; i < 3; i++) {
      ring.color = Colors.white.withValues(alpha: 0.07 - i * 0.018);
      canvas.drawCircle(halo, s * (0.42 + i * 0.22), ring);
    }
  }

  /// العلامة: عملة + ميكروفون + موجات صوت، داخل مربع ضلعه [w].
  void _mark(Canvas canvas, Offset c, double w, {bool mono = false}) {
    final coinR = w * 0.31;

    // موجات الصوت على الجانبين.
    final wave = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final r = coinR + w * (0.085 + i * 0.075);
      wave
        ..strokeWidth = w * 0.032
        ..color = mono
            ? Colors.white.withValues(alpha: i == 0 ? 1 : 0.7)
            : Colors.white.withValues(alpha: i == 0 ? 0.92 : 0.55);
      const sweep = math.pi * 0.42;
      final box = Rect.fromCircle(center: c, radius: r);
      canvas.drawArc(box, -sweep / 2, sweep, false, wave);
      canvas.drawArc(box, math.pi - sweep / 2, sweep, false, wave);
    }

    // العملة الذهبية.
    final coinRect = Rect.fromCircle(center: c, radius: coinR);
    if (!mono) {
      canvas.drawCircle(
        c.translate(0, w * 0.02),
        coinR,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.03),
      );
      canvas.drawCircle(
        c,
        coinR,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_goldLight, _gold, _goldDeep],
            stops: [0, 0.5, 1],
          ).createShader(coinRect),
      );
      canvas.drawCircle(
        c,
        coinR * 0.86,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.012
          ..color = _goldDeep.withValues(alpha: 0.55),
      );
      // لمعة علوية.
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: coinR * 0.93),
        math.pi * 1.1,
        math.pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.014
          ..color = Colors.white.withValues(alpha: 0.55),
      );
    }

    // الميكروفون (فراغ مقصوص في النسخة الأحادية).
    final micColor = mono ? Colors.black : _ink;
    final mic = Paint()
      ..color = micColor
      ..blendMode = mono ? BlendMode.clear : BlendMode.srcOver;
    final capsuleW = coinR * 0.46;
    final capsuleH = coinR * 0.80;
    final capsuleTop = c.dy - coinR * 0.58;
    final capsule = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx, capsuleTop + capsuleH / 2),
        width: capsuleW,
        height: capsuleH,
      ),
      Radius.circular(capsuleW / 2),
    );
    if (mono) canvas.saveLayer(coinRect.inflate(4), Paint());
    if (mono) canvas.drawCircle(c, coinR, Paint()..color = Colors.white);
    canvas.drawRRect(capsule, mic);
    final holder = Paint()
      ..color = micColor
      ..blendMode = mic.blendMode
      ..style = PaintingStyle.stroke
      ..strokeWidth = coinR * 0.11
      ..strokeCap = StrokeCap.round;
    final holderR = capsuleW * 0.95;
    final holderCenter = Offset(c.dx, capsuleTop + capsuleH * 0.55);
    canvas.drawArc(
      Rect.fromCircle(center: holderCenter, radius: holderR),
      0.15,
      math.pi - 0.3,
      false,
      holder,
    );
    final stemTop = holderCenter.dy + holderR;
    final stemBottom = stemTop + coinR * 0.2;
    canvas.drawLine(
      Offset(c.dx, stemTop),
      Offset(c.dx, stemBottom),
      holder,
    );
    canvas.drawLine(
      Offset(c.dx - coinR * 0.2, stemBottom),
      Offset(c.dx + coinR * 0.2, stemBottom),
      holder,
    );
    if (mono) canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MasroofiLogoPainter old) =>
      old.variant != variant;
}
