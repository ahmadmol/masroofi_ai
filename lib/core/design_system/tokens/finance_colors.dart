import 'package:flutter/material.dart';

import 'app_colors.dart';

/// امتداد ثيم يحمل الألوان المالية الدلالية والتدرجات الخاصة بمصروفي.
///
/// الاستخدام: `context.finance.expense` أو `context.finance.heroGradient`.
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.incomeSoft,
    required this.expense,
    required this.expenseSoft,
    required this.transfer,
    required this.transferSoft,
    required this.warning,
    required this.warningSoft,
    required this.gold,
    required this.goldSoft,
    required this.textMuted,
    required this.textFaint,
    required this.surfaceMint,
    required this.surfaceWarm,
    required this.heroGradient,
    required this.brandGradient,
    required this.glassFill,
    required this.glassBorder,
    required this.cardShadow,
  });

  final Color income;
  final Color incomeSoft;
  final Color expense;
  final Color expenseSoft;
  final Color transfer;
  final Color transferSoft;
  final Color warning;
  final Color warningSoft;
  final Color gold;
  final Color goldSoft;
  final Color textMuted;
  final Color textFaint;
  final Color surfaceMint;
  final Color surfaceWarm;

  /// تدرج البطاقة البطلة (زمردي عميق).
  final Gradient heroGradient;

  /// تدرج ثلاثي للأزرار الرئيسية وزر الصوت.
  final Gradient brandGradient;
  final Color glassFill;
  final Color glassBorder;
  final List<BoxShadow> cardShadow;

  static const light = FinanceColors(
    income: AppColors.lightIncome,
    incomeSoft: AppColors.lightIncomeContainer,
    expense: AppColors.lightExpense,
    expenseSoft: AppColors.lightExpenseContainer,
    transfer: AppColors.lightTransfer,
    transferSoft: AppColors.lightTransferContainer,
    warning: AppColors.lightWarning,
    warningSoft: AppColors.lightWarningContainer,
    gold: AppColors.goldDeep,
    goldSoft: Color(0xFFF5EBDD),
    textMuted: AppColors.lightTextSecondary,
    textFaint: AppColors.lightTextTertiary,
    surfaceMint: AppColors.lightSurfaceMint,
    surfaceWarm: AppColors.lightSurfaceWarm,
    heroGradient: LinearGradient(
      begin: AlignmentDirectional.topStart,
      end: AlignmentDirectional.bottomEnd,
      colors: [Color(0xFF0E5A4A), AppColors.brandMid, AppColors.brandDeep],
      stops: [0, 0.45, 1],
    ),
    brandGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppColors.brand400, AppColors.brand, AppColors.brandMid],
    ),
    glassFill: AppColors.lightGlassSurface,
    glassBorder: AppColors.lightGlassBorder,
    cardShadow: [
      BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
    ],
  );

  static const dark = FinanceColors(
    income: AppColors.darkIncome,
    incomeSoft: AppColors.darkIncomeContainer,
    expense: AppColors.darkExpense,
    expenseSoft: AppColors.darkExpenseContainer,
    transfer: AppColors.darkTransfer,
    transferSoft: AppColors.darkTransferContainer,
    warning: AppColors.darkWarning,
    warningSoft: AppColors.darkWarningContainer,
    gold: AppColors.goldLight,
    goldSoft: Color(0xFF302A22),
    textMuted: AppColors.darkTextSecondary,
    textFaint: AppColors.darkTextTertiary,
    surfaceMint: Color(0xFF1A2A26),
    surfaceWarm: Color(0xFF26231E),
    heroGradient: LinearGradient(
      begin: AlignmentDirectional.topStart,
      end: AlignmentDirectional.bottomEnd,
      colors: [Color(0xFF0F4A3E), Color(0xFF0A372E), Color(0xFF06231D)],
      stops: [0, 0.5, 1],
    ),
    brandGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1FB394), AppColors.brand, AppColors.brandMid],
    ),
    glassFill: AppColors.darkGlassSurface,
    glassBorder: AppColors.darkGlassBorder,
    cardShadow: [
      BoxShadow(color: Color(0x59000000), blurRadius: 3, offset: Offset(0, 1)),
    ],
  );

  @override
  FinanceColors copyWith() => this;

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return FinanceColors(
      income: c(income, other.income),
      incomeSoft: c(incomeSoft, other.incomeSoft),
      expense: c(expense, other.expense),
      expenseSoft: c(expenseSoft, other.expenseSoft),
      transfer: c(transfer, other.transfer),
      transferSoft: c(transferSoft, other.transferSoft),
      warning: c(warning, other.warning),
      warningSoft: c(warningSoft, other.warningSoft),
      gold: c(gold, other.gold),
      goldSoft: c(goldSoft, other.goldSoft),
      textMuted: c(textMuted, other.textMuted),
      textFaint: c(textFaint, other.textFaint),
      surfaceMint: c(surfaceMint, other.surfaceMint),
      surfaceWarm: c(surfaceWarm, other.surfaceWarm),
      heroGradient: Gradient.lerp(heroGradient, other.heroGradient, t)!,
      brandGradient: Gradient.lerp(brandGradient, other.brandGradient, t)!,
      glassFill: c(glassFill, other.glassFill),
      glassBorder: c(glassBorder, other.glassBorder),
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
    );
  }
}

extension FinanceColorsContext on BuildContext {
  FinanceColors get finance =>
      Theme.of(this).extension<FinanceColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? FinanceColors.dark
          : FinanceColors.light);
}
