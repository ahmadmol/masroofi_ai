import 'package:flutter/material.dart';

/// نظام الألوان المستوحى من Liquid Glass و Material Design 3 لتطبيق مصروفي.
class AppColors {
  const AppColors._();

  // === الوضع الفاتح (Light) ===
  static const Color lightPrimary = Color(0xFF0D9488); // Teal
  static const Color lightOnPrimary = Colors.white;
  static const Color lightPrimaryContainer = Color(0xFFCCFBF1);
  static const Color lightOnPrimaryContainer = Color(0xFF115E59);

  static const Color lightBackground = Color(0xFFF5F7FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFF1F5F9);
  static const Color lightTextMain = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF64748B);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color lightIncome = Color(0xFF0D9488);
  static const Color lightIncomeContainer = Color(0xFFD1FAE5);
  static const Color lightExpense = Color(0xFFDC6B57);
  static const Color lightExpenseContainer = Color(0xFFFFE4E0);

  static const Color lightGlassSurface = Color(0xB3FFFFFF); // 70% white
  static const Color lightGlassBorder = Color(0x66FFFFFF); // 40% white

  // === الوضع الداكن (Dark) ===
  static const Color darkPrimary = Color(0xFF2DD4BF); // Bright Teal
  static const Color darkOnPrimary = Color(0xFF003833);
  static const Color darkPrimaryContainer = Color(0xFF0D4742);
  static const Color darkOnPrimaryContainer = Color(0xFF99F6E4);

  static const Color darkBackground = Color(0xFF0C1422);
  static const Color darkSurface = Color(0xFF1A2938);
  static const Color darkSurfaceVariant = Color(0xFF223547);
  static const Color darkTextMain = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFFA5B4C4);
  static const Color darkBorder = Color(0xFF334155);

  static const Color darkIncome = Color(0xFF2DD4BF);
  static const Color darkIncomeContainer = Color(0xFF064E3B);
  static const Color darkExpense = Color(0xFFFB9989);
  static const Color darkExpenseContainer = Color(0xFF4C1D18);

  static const Color darkGlassSurface = Color(0xBF1A2938); // 75% dark surface
  static const Color darkGlassBorder = Color(0x4D334155); // 30% border

  /// توليد ColorScheme للوضع الفاتح
  static ColorScheme get lightColorScheme => const ColorScheme(
        brightness: Brightness.light,
        primary: lightPrimary,
        onPrimary: lightOnPrimary,
        primaryContainer: lightPrimaryContainer,
        onPrimaryContainer: lightOnPrimaryContainer,
        secondary: lightPrimary,
        onSecondary: lightOnPrimary,
        surface: lightSurface,
        onSurface: lightTextMain,
        error: lightExpense,
        onError: Colors.white,
        errorContainer: lightExpenseContainer,
        onErrorContainer: Color(0xFF7F1D1D),
        outline: lightBorder,
        outlineVariant: Color(0xFFCBD5E1),
      );

  /// توليد ColorScheme للوضع الداكن
  static ColorScheme get darkColorScheme => const ColorScheme(
        brightness: Brightness.dark,
        primary: darkPrimary,
        onPrimary: darkOnPrimary,
        primaryContainer: darkPrimaryContainer,
        onPrimaryContainer: darkOnPrimaryContainer,
        secondary: darkPrimary,
        onSecondary: darkOnPrimary,
        surface: darkSurface,
        onSurface: darkTextMain,
        error: darkExpense,
        onError: Color(0xFF3B0D08),
        errorContainer: darkExpenseContainer,
        onErrorContainer: Color(0xFFFECDD3),
        outline: darkBorder,
        outlineVariant: Color(0xFF475569),
      );
}
