import 'package:flutter/material.dart';

/// أنصاف أقطار الحواف والانحناءات (Corner Radii)
class AppRadius {
  const AppRadius._();

  static const double r8 = 8.0;
  static const double r12 = 12.0;
  static const double r16 = 16.0;
  static const double r20 = 20.0;
  static const double r24 = 24.0;
  static const double r28 = 28.0;
  static const double pill = 999.0;

  static const BorderRadius br8 = BorderRadius.all(Radius.circular(r8));
  static const BorderRadius br12 = BorderRadius.all(Radius.circular(r12));
  static const BorderRadius br16 = BorderRadius.all(Radius.circular(r16));
  static const BorderRadius br20 = BorderRadius.all(Radius.circular(r20));
  static const BorderRadius br24 = BorderRadius.all(Radius.circular(r24));
  static const BorderRadius br28 = BorderRadius.all(Radius.circular(r28));
  static const BorderRadius brPill = BorderRadius.all(Radius.circular(pill));
}
