import 'package:flutter/material.dart';
import '../../money/currency_era.dart';
import '../../money/money_amount.dart';
import '../../money/money_formatter.dart';
import '../tokens/app_colors.dart';

/// ويدجت عرض المبالغ المالية مع ضمان الاتجاه الصحيح RTL ودعم ألوان الدخل والمصروف
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.amount,
    this.era = CurrencyEra.newEra,
    this.style,
    this.includeCurrency = true,
    this.colorType = AmountColorType.standard,
    this.showSign = false,
    this.abbreviateCurrency = false,
  });

  final MoneyAmount amount;
  final CurrencyEra era;
  final TextStyle? style;
  final bool includeCurrency;
  final AmountColorType colorType;
  final bool showSign;
  final bool abbreviateCurrency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Color textColor;
    switch (colorType) {
      case AmountColorType.income:
        textColor = isDark ? AppColors.darkIncome : AppColors.lightIncome;
        break;
      case AmountColorType.expense:
        textColor = isDark ? AppColors.darkExpense : AppColors.lightExpense;
        break;
      case AmountColorType.standard:
        textColor =
            style?.color ?? theme.textTheme.bodyLarge?.color ?? Colors.black;
        break;
    }

    final formatted = MoneyFormatter.format(
      amount: amount,
      era: era,
      includeCurrency: includeCurrency,
      showSign: showSign,
      abbreviateCurrency: abbreviateCurrency,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Text(
        formatted,
        semanticsLabel: abbreviateCurrency && includeCurrency
            ? MoneyFormatter.format(
                amount: amount,
                era: era,
                showSign: showSign,
                spellOutCurrency: true,
              )
            : null,
        style: (style ?? theme.textTheme.titleMedium)?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

enum AmountColorType { standard, income, expense }
