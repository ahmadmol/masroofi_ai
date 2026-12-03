import 'package:flutter/material.dart';

/// طباعة «مصروفي»: خط Cairo المضمّن (من تطبيق المدرسة) مع سلم أحجام إحسان.
/// تباعد الأحرف صفر دائماً (العربية تتشوه بالتباعد) وارتفاع السطر صريح.
class AppTypography {
  const AppTypography._();

  static const String fontName = 'Cairo';

  static TextStyle _ts(double size, double lineHeight, FontWeight weight,
          Color color) =>
      TextStyle(
        fontFamily: fontName,
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        letterSpacing: 0,
        color: color,
      );

  /// بناء TextTheme متوافق مع RTL. [secondary] للنصوص الثانوية.
  static TextTheme createTextTheme(Color textColor, {Color? secondary}) {
    final muted = secondary ?? textColor.withValues(alpha: 0.72);
    return TextTheme(
      displayLarge: _ts(44, 56, FontWeight.w700, textColor),
      displayMedium: _ts(38, 48, FontWeight.w700, textColor),
      displaySmall: _ts(32, 42, FontWeight.w700, textColor),
      headlineLarge: _ts(28, 38, FontWeight.w700, textColor),
      headlineMedium: _ts(24, 34, FontWeight.w700, textColor),
      headlineSmall: _ts(21, 30, FontWeight.w700, textColor),
      titleLarge: _ts(18, 26, FontWeight.w700, textColor),
      titleMedium: _ts(16, 24, FontWeight.w600, textColor),
      titleSmall: _ts(14, 21, FontWeight.w600, textColor),
      bodyLarge: _ts(15, 24, FontWeight.w400, textColor),
      bodyMedium: _ts(14, 22, FontWeight.w400, textColor),
      bodySmall: _ts(12, 18, FontWeight.w400, muted),
      labelLarge: _ts(14, 20, FontWeight.w600, textColor),
      labelMedium: _ts(12, 17, FontWeight.w600, textColor),
      labelSmall: _ts(11, 16, FontWeight.w500, muted),
    );
  }

  /// قيمة مالية بارزة (وزن ثقيل كما في بطاقات المدرسة).
  static const TextStyle moneyHero = TextStyle(
    fontFamily: fontName,
    fontSize: 32,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle moneyStat = TextStyle(
    fontFamily: fontName,
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// عنوان صغير فوق الأقسام (eyebrow).
  static const TextStyle eyebrow = TextStyle(
    fontFamily: fontName,
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );
}
