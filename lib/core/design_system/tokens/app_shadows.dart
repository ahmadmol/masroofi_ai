import 'package:flutter/material.dart';

import 'app_colors.dart';

/// ظلال شبه خفية (المدرسة): العمق يأتي من حدود 1px لا من الارتفاع.
class AppShadows {
  const AppShadows._();

  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 16, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x0F086B56), spreadRadius: 1),
  ];

  /// توهج زمردي أسفل البطاقة البطلة.
  static const List<BoxShadow> hero = [
    BoxShadow(
      color: Color(0x40073028),
      blurRadius: 28,
      spreadRadius: -8,
      offset: Offset(0, 14),
    ),
  ];

  /// توهج الأزرار الرئيسية (blur 18, spread -6).
  static List<BoxShadow> glow(Color color, {double alpha = 0.35}) => [
        BoxShadow(
          color: color.withValues(alpha: alpha),
          blurRadius: 18,
          spreadRadius: -6,
          offset: const Offset(0, 8),
        ),
      ];

  static const List<BoxShadow> navigation = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static const List<BoxShadow> darkCard = [
    BoxShadow(color: Color(0x59000000), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x40000000),
      blurRadius: 16,
      spreadRadius: -4,
      offset: Offset(0, 4),
    ),
  ];

  static List<BoxShadow> goldRing = [
    BoxShadow(
      color: AppColors.gold.withValues(alpha: 0.45),
      blurRadius: 16,
      spreadRadius: -2,
    ),
  ];
}
