import 'package:flutter/material.dart';

/// ألوان مصروفي للأسطح وعناصر التحكم والدلالات المالية.
class AppColors {
  const AppColors._();

  // ─────────────────────────── العلامة (Brand) ───────────────────────────
  /// الزمردي العميق — خلفية البطاقة البطلة والأسطح المميزة.
  static const Color brandDeep = Color(0xFF073028);

  /// الزمردي المتوسط — منتصف التدرج.
  static const Color brandMid = Color(0xFF0B4A3D);

  /// اللون الرئيسي للعناصر التفاعلية (فاتح).
  static const Color brand = Color(0xFF087761);

  /// درجة أفتح للتدرج وحالات التمرير.
  static const Color brand400 = Color(0xFF14937A);

  /// النعناعي — اللون الرئيسي في الوضع الداكن ومؤشرات التقدم.
  static const Color mint = Color(0xFF58DCC1);
  static const Color onMint = Color(0xFF102C25);
  static const Color mintDeep = Color(0xFF33C6AE);

  /// الذهبي — لمسات الفخامة (حلقة زر الصوت، الشارات المميزة).
  static const Color gold = Color(0xFFC4A568);
  static const Color goldLight = Color(0xFFE4C78E);
  static const Color goldDeep = Color(0xFF85601E);

  // ─────────────────────────── الوضع الفاتح ───────────────────────────
  static const Color lightPrimary = brand;
  static const Color lightOnPrimary = Colors.white;
  static const Color lightPrimaryContainer = Color(0xFFE2F2EB);
  static const Color lightOnPrimaryContainer = Color(0xFF05392E);

  static const Color lightBackground = Color(0xFFF3F7F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFE8EFEC);
  static const Color lightSurfaceMint = Color(0xFFF1F8F6);
  static const Color lightSurfaceWarm = Color(0xFFF8F4EE);
  static const Color lightTextMain = Color(0xFF142C29);
  static const Color lightTextSecondary = Color(0xFF526D68);
  static const Color lightTextTertiary = Color(0xFF596F6B);
  static const Color lightBorder = Color(0xFFD8E4DF);
  static const Color lightBorderStrong = Color(0xFF91A7A1);

  static const Color lightIncome = brand;
  static const Color lightIncomeContainer = Color(0xFFE7F6EC);
  static const Color lightExpense = Color(0xFFAD434B);
  static const Color lightExpenseContainer = Color(0xFFFDECEA);
  static const Color lightTransfer = Color(0xFF285F97);
  static const Color lightTransferContainer = Color(0xFFEAF2F9);
  static const Color lightWarning = goldDeep;
  static const Color lightWarningContainer = Color(0xFFFEF1E6);

  static const Color lightGlassSurface = Color(0xCCFFFFFF);
  static const Color lightGlassBorder = Color(0x99FFFFFF);

  // ─────────────────────────── الوضع الداكن ───────────────────────────
  static const Color darkPrimary = mint;
  static const Color darkOnPrimary = onMint;
  static const Color darkPrimaryContainer = Color(0xFF15513F);
  static const Color darkOnPrimaryContainer = Color(0xFFC9F2E4);

  static const Color darkBackground = Color(0xFF0D1518);
  static const Color darkSurface = Color(0xFF162125);
  static const Color darkSurfaceVariant = Color(0xFF1D2B30);
  static const Color darkSurfaceHigh = Color(0xFF26373C);
  static const Color darkTextMain = Color(0xFFECF5F2);
  static const Color darkTextSecondary = Color(0xFF9BB1AE);
  static const Color darkTextTertiary = Color(0xFF91A6A4);
  static const Color darkBorder = Color(0xFF293A3E);
  static const Color darkBorderStrong = Color(0xFF556B71);

  static const Color darkIncome = mint;
  static const Color darkIncomeContainer = Color(0x2458DCC1);
  static const Color darkExpense = Color(0xFFF48B8D);
  static const Color darkExpenseContainer = Color(0x24F48B8D);
  static const Color darkTransfer = Color(0xFF91BDF2);
  static const Color darkTransferContainer = Color(0x2491BDF2);
  static const Color darkWarning = Color(0xFFE6BB74);
  static const Color darkWarningContainer = Color(0x24E6BB74);

  static const Color darkGlassSurface = Color(0xB3181C1E);
  static const Color darkGlassBorder = Color(0x26FFFFFF);

  /// ColorScheme للوضع الفاتح — كل الحاويات مسطحة دون صبغة البذرة.
  static ColorScheme get lightColorScheme => const ColorScheme(
    brightness: Brightness.light,
    primary: lightPrimary,
    onPrimary: lightOnPrimary,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: brand400,
    onSecondary: Colors.white,
    secondaryContainer: lightSurfaceMint,
    onSecondaryContainer: lightOnPrimaryContainer,
    tertiary: goldDeep,
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFF5EBDD),
    onTertiaryContainer: Color(0xFF523D1A),
    surface: lightSurface,
    onSurface: lightTextMain,
    onSurfaceVariant: lightTextSecondary,
    surfaceContainerLowest: lightSurface,
    surfaceContainerLow: Color(0xFFFAFBFA),
    surfaceContainer: lightSurfaceVariant,
    surfaceContainerHigh: Color(0xFFEDF1EF),
    surfaceContainerHighest: Color(0xFFE5EAE7),
    surfaceTint: Colors.transparent,
    error: lightExpense,
    onError: Colors.white,
    errorContainer: lightExpenseContainer,
    onErrorContainer: Color(0xFF7F1D1D),
    outline: lightBorderStrong,
    outlineVariant: lightBorder,
    shadow: Color(0xFF0F172A),
    scrim: Color(0x73071A16),
    inverseSurface: Color(0xFF1C2321),
    onInverseSurface: Color(0xFFF2F5F2),
    inversePrimary: mint,
  );

  /// ColorScheme للوضع الداكن.
  static ColorScheme get darkColorScheme => const ColorScheme(
    brightness: Brightness.dark,
    primary: darkPrimary,
    onPrimary: darkOnPrimary,
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: mintDeep,
    onSecondary: darkOnPrimary,
    secondaryContainer: Color(0xFF1B3A33),
    onSecondaryContainer: darkOnPrimaryContainer,
    tertiary: goldLight,
    onTertiary: Color(0xFF3D2E10),
    tertiaryContainer: Color(0xFF302A22),
    onTertiaryContainer: goldLight,
    surface: darkSurface,
    onSurface: darkTextMain,
    onSurfaceVariant: darkTextSecondary,
    surfaceContainerLowest: Color(0xFF0B0E0F),
    surfaceContainerLow: Color(0xFF15191A),
    surfaceContainer: darkSurfaceVariant,
    surfaceContainerHigh: darkSurfaceHigh,
    surfaceContainerHighest: Color(0xFF333A3D),
    surfaceTint: Colors.transparent,
    error: darkExpense,
    onError: Color(0xFF3B0D08),
    errorContainer: Color(0xFF4C1D18),
    onErrorContainer: Color(0xFFFECDD3),
    outline: darkBorderStrong,
    outlineVariant: darkBorder,
    shadow: Colors.black,
    scrim: Color(0xCC0F1213),
    inverseSurface: Color(0xFFE5E9E7),
    onInverseSurface: Color(0xFF151A18),
    inversePrimary: brand,
  );
}
