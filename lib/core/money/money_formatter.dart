import 'package:intl/intl.dart';
import 'currency_era.dart';
import 'money_amount.dart';

/// منسق المبالغ المالية مع دعم كامل للغة العربية وRTL والعملتين السوريتين.
class MoneyFormatter {
  const MoneyFormatter();

  static final NumberFormat _westernFormat = NumberFormat('#,##0', 'en_US');

  /// تحويل الأرقام الإنجليزية إلى أرقام عربية مشرقية (٠١٢٣٤٥٦٧٨٩)
  static String toEasternArabicDigits(String input) {
    const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    var result = input;
    for (var i = 0; i < western.length; i++) {
      result = result.replaceAll(western[i], eastern[i]);
    }
    return result;
  }

  /// تحويل الأرقام العربية إلى أرقام غربية (0123456789)
  static String toWesternDigits(String input) {
    const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const eastern = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    return input.replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (match) => western[eastern.indexOf(match[0]!) % 10],
    );
  }

  /// تنسيق المبلغ وفق الحقبة المحددة
  ///
  /// [era]: الحقبة المختارة (جديدة أو قديمة)
  /// [includeCurrency]: هل يتم إدراج اسم العملة؟ (افتراضياً: true)
  /// [useEasternArabicDigits]: استخدام الأرقام العربية المشرقية (افتراضياً: false لدقة القراءة المالية الحديثة)
  /// [showSign]: إظهار إشارة + للموجب صراحةً
  static String format({
    required MoneyAmount amount,
    CurrencyEra era = CurrencyEra.newEra,
    bool includeCurrency = true,
    bool useEasternArabicDigits = false,
    bool showSign = false,
    bool abbreviateCurrency = false,
    bool spellOutCurrency = false,
  }) {
    final isNegative = amount.isNegative;
    final absAmount = amount.abs();

    String numberPart;
    String currencyLabel;

    switch (era) {
      case CurrencyEra.oldEra:
        numberPart = _westernFormat.format(absAmount.oldSypValue);
        currencyLabel = CurrencyEra.oldEra.displayName;
        break;
      case CurrencyEra.newEra:
      case CurrencyEra.unknown:
      case CurrencyEra.usd:
        final whole = absAmount.newSypWhole;
        final qirsh = absAmount.newSypQirshPart;
        final wholeStr = _westernFormat.format(whole);
        if (qirsh > 0) {
          final qirshStr = qirsh.toString().padLeft(2, '0');
          numberPart = '$wholeStr.$qirshStr';
        } else {
          numberPart = wholeStr;
        }
        currencyLabel = era == CurrencyEra.usd
            ? era.displayName
            : CurrencyEra.newEra.displayName;
        break;
    }

    if (useEasternArabicDigits) {
      numberPart = toEasternArabicDigits(numberPart);
    }

    // صياغة الإشارة
    String signedNumber;
    if (isNegative) {
      signedNumber = '- $numberPart';
    } else if (showSign && !amount.isZero) {
      signedNumber = '+ $numberPart';
    } else {
      signedNumber = numberPart;
    }

    if (includeCurrency) {
      final displayEra = era == CurrencyEra.unknown ? CurrencyEra.newEra : era;
      if (abbreviateCurrency) {
        currencyLabel = displayEra == CurrencyEra.newEra
            ? 'ل.س'
            : displayEra.abbreviation;
      }
      if (spellOutCurrency) currencyLabel = displayEra.fullName;
      return '$signedNumber $currencyLabel';
    }
    return signedNumber;
  }

  /// تنسيق مختصر ومساعد للبطاقات (مثال: 20 ألف أو 1.5 مليون)
  static String formatCompact({
    required MoneyAmount amount,
    CurrencyEra era = CurrencyEra.newEra,
  }) {
    if (era == CurrencyEra.usd) return format(amount: amount, era: era);
    final value = era == CurrencyEra.oldEra
        ? amount.oldSypValue
        : amount.newSypWhole;

    final absValue = value.abs();
    final sign = amount.isNegative ? '-' : '';
    final eraLabel = era == CurrencyEra.oldEra ? 'قديمة' : 'جديدة';

    if (absValue >= 1000000) {
      final millions = (absValue / 1000000).toStringAsFixed(1);
      final cleanMillions = millions.endsWith('.0')
          ? millions.substring(0, millions.length - 2)
          : millions;
      return '$sign$cleanMillions مليون ل.س $eraLabel';
    } else if (absValue >= 1000) {
      final thousands = (absValue / 1000).toStringAsFixed(1);
      final cleanThousands = thousands.endsWith('.0')
          ? thousands.substring(0, thousands.length - 2)
          : thousands;
      return '$sign$cleanThousands ألف ل.س $eraLabel';
    } else {
      return format(amount: amount, era: era);
    }
  }
}
