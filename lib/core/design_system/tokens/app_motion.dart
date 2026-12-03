import 'package:flutter/material.dart';

/// ثوابت الحركة (إحسان: 160/240/360 — المدرسة: easeOutCubic مهيمن).
class AppMotion {
  const AppMotion._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 360);
  static const Duration entrance = Duration(milliseconds: 360);
  static const Duration stagger = Duration(milliseconds: 45);

  static const Curve curveDefault = Curves.easeInOutCubic;
  static const Curve curveEnter = Curves.easeOutCubic;
  static const Curve curveExit = Curves.easeInCubic;
  static const Curve curveEmphasized = Curves.easeOutBack;

  /// يحترم إعداد «تقليل الحركة» في النظام.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}
