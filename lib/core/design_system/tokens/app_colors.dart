import 'package:flutter/material.dart';

/// لوحة ألوان «مصروفي» — دمج هوية تطبيقي «إحسان» (زاد) و«المدرسة».
///
/// - من «إحسان»: الزمردي العميق (#073028) للبطاقة البطلة، الذهبي الدافئ
///   للمسات الفخامة، خلفية كريمية دافئة، وداكن «فحمي» مصمم بشكل مستقل.
/// - من «المدرسة»: حدود 1px بدل الظلال الثقيلة، ألوان دلالية بأربع درجات
///   (رئيسي/ناعم)، تدرج ثلاثي للبطاقات والأزرار الرئيسية، وأرقام بوزن ثقيل.
class AppColors {
  const AppColors._();

  // ─────────────────────────── العلامة (Brand) ───────────────────────────
  /// الزمردي العميق — خلفية البطاقة البطلة والأسطح المميزة.
  static const Color brandDeep = Color(0xFF073028);

  /// الزمردي المتوسط — منتصف التدرج.
  static const Color brandMid = Color(0xFF0B4A3D);

  /// اللون الرئيسي للعناصر التفاعلية (فاتح).
  static const Color brand = Color(0xFF086B56);

  /// درجة أفتح للتدرج وحالات التمرير.
  static const Color brand400 = Color(0xFF14937A);

  /// النعناعي — اللون الرئيسي في الوضع الداكن ومؤشرات التقدم.
  static const Color mint = Color(0xFF6DDBC0);
  static const Color mintDeep = Color(0xFF33C6AE);

  /// الذهبي — لمسات الفخامة (حلقة زر الصوت، الشارات المميزة).
  static const Color gold = Color(0xFFC4A568);
  static const Color goldLight = Color(0xFFE4C78E);
  static const Color goldDeep = Color(0xFF785B25);

  // ─────────────────────────── الوضع الفاتح ───────────────────────────
  static const Color lightPrimary = brand;
  static const Color lightOnPrimary = Colors.white;
  static const Color lightPrimaryContainer = Color(0xFFE2F2EB);
  static const Color lightOnPrimaryContainer = Color(0xFF05392E);

  /// خلفية كريمية دافئة (إحسان).
  static const Color lightBackground = Color(0xFFF7F5EF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFF3F6F4);
  static const Color lightSurfaceMint = Color(0xFFF1F8F6);
  static const Color lightSurfaceWarm = Color(0xFFF8F4EE);
  static const Color lightTextMain = Color(0xFF111827);
  static const Color lightTextSecondary = Color(0xFF59645F);
  static const Color lightTextTertiary = Color(0xFF8A948F);
  static const Color lightBorder = Color(0xFFE3E6E3);
  static const Color lightBorderStrong = Color(0xFFD1D5DB);

  static const Color lightIncome = Color(0xFF1F9D57);
  static const Color lightIncomeContainer = Color(0xFFE7F6EC);
  static const Color lightExpense = Color(0xFFE0483E);
  static const Color lightExpenseContainer = Color(0xFFFDECEA);
  static const Color lightTransfer = Color(0xFF2C6D9E);
  static const Color lightTransferContainer = Color(0xFFEAF2F9);
  static const Color lightWarning = Color(0xFFE07A1F);
  static const Color lightWarningContainer = Color(0xFFFEF1E6);

  static const Color lightGlassSurface = Color(0xCCFFFFFF);
  static const Color lightGlassBorder = Color(0x99FFFFFF);

  // ─────────────────────────── الوضع الداكن ───────────────────────────
  static const Color darkPrimary = mint;
  static const Color darkOnPrimary = Color(0xFF00382C);
  static const Color darkPrimaryContainer = Color(0xFF15513F);
  static const Color darkOnPrimaryContainer = Color(0xFFC9F2E4);

  /// فحمي زمردي (إحسان داكن).
  static const Color darkBackground = Color(0xFF0F1213);
  static const Color darkSurface = Color(0xFF181C1E);
  static const Color darkSurfaceVariant = Color(0xFF202427);
  static const Color darkSurfaceHigh = Color(0xFF2A2F32);
  static const Color darkTextMain = Color(0xFFF2F5F2);
  static const Color darkTextSecondary = Color(0xFFAFBFB8);
  static const Color darkTextTertiary = Color(0xFF7F8F88);
  static const Color darkBorder = Color(0xFF2E3436);
  static const Color darkBorderStrong = Color(0xFF3B4242);

  static const Color darkIncome = Color(0xFF5BC98A);
  static const Color darkIncomeContainer = Color(0x295BC98A);
  static const Color darkExpense = Color(0xFFF2746B);
  static const Color darkExpenseContainer = Color(0x29F2746B);
  static const Color darkTransfer = Color(0xFF7FB4E0);
  static const Color darkTransferContainer = Color(0x297FB4E0);
  static const Color darkWarning = Color(0xFFF0A657);
  static const Color darkWarningContainer = Color(0x29F0A657);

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
