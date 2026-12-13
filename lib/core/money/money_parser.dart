import 'currency_era.dart';
import 'money_amount.dart';
import 'money_formatter.dart';

class MoneyParseException implements Exception {
  final String message;
  final String input;

  const MoneyParseException(this.message, this.input);

  @override
  String toString() => 'MoneyParseException: $message (input: "$input")';
}

/// محلل المدخلات النصية وتحويلها إلى [MoneyAmount] دون استخدام double.
class MoneyParser {
  const MoneyParser();

  static final _currencySuffix = RegExp(r'[0-9٠-٩۰-۹]\s*([جق])\s*$');

  static CurrencyEra? explicitEra(String input) =>
      switch (_currencySuffix.firstMatch(input)?.group(1)) {
        'ج' => CurrencyEra.newEra,
        'ق' => CurrencyEra.oldEra,
        _ => null,
      };

  static String withoutCurrencySuffix(String input) {
    final suffix = _currencySuffix.firstMatch(input);
    if (suffix == null) return input;
    return input.substring(0, suffix.start + 1);
  }

  /// تطبيع النص واستبدال الأرقام العربية والفواصل
  static String normalizeInput(String input) {
    var text = input.trim().replaceAll('−', '-');
    // تحويل الأرقام العربية والفارسية
    text = MoneyFormatter.toWesternDigits(text);
    // تطبيع الفاصلة العشرية العربية ٫ وفواصل الآلاف ٬
    text = text.replaceAll('٫', '.');
    text = text.replaceAll('٬', '');
    text = text.replaceAll('،', '');
    text = text.replaceAll('_', '');
    text = text.replaceAll(' ', '');
    return text;
  }

  /// الإدخال الرقمي في الواجهات المالية يستخدم الليرة الجديدة حصراً.
  static MoneyAmount? tryParseNewSyp(String input) =>
      tryParseForCurrency(input, CurrencyEra.newEra);

  static MoneyAmount? tryParseForCurrency(String input, CurrencyEra currency) {
    final explicit = explicitEra(input);
    if (explicit != null && explicit != currency) return null;
    return tryParse(input, era: currency);
  }

  /// محاولة تحليل النص وتحويله إلى [MoneyAmount]
  ///
  /// يعيد `null` إذا كان النص غير صالح
  static MoneyAmount? tryParse(
    String input, {
    CurrencyEra era = CurrencyEra.newEra,
    bool allowNegative = false,
  }) {
    try {
      return parse(input, era: era, allowNegative: allowNegative);
    } catch (_) {
      return null;
    }
  }

  /// تحليل النص وتحويله إلى [MoneyAmount] بدقة أعداد صحيحة
  ///
  /// يرمي [MoneyParseException] عند وجود خطأ في الصيغة
  static MoneyAmount parse(
    String input, {
    CurrencyEra era = CurrencyEra.newEra,
    bool allowNegative = false,
  }) {
    era = explicitEra(input) ?? era;
    final normalized = normalizeInput(withoutCurrencySuffix(input));
    if (normalized.isEmpty) {
      throw MoneyParseException('النص فارغ', input);
    }

    var sign = 1;
    var raw = normalized;
    if (raw.startsWith('-')) {
      if (!allowNegative) {
        throw MoneyParseException('المبالغ السالبة غير مسموحة هنا', input);
      }
      sign = -1;
      raw = raw.substring(1);
    } else if (raw.startsWith('+')) {
      raw = raw.substring(1);
    }

    if (raw.isEmpty) {
      throw MoneyParseException('المبلغ غير صالح', input);
    }

    // إزالة فواصل الآلاف المتبقية
    // مثال: 20,000.50
    final parts = raw.split('.');
    if (parts.length > 2) {
      throw MoneyParseException('يحتوي على أكثر من فاصلة عشرية واحدة', input);
    }

    final wholeStr = parts[0].replaceAll(',', '');
    if (wholeStr.isEmpty || !RegExp(r'^\d+$').hasMatch(wholeStr)) {
      throw MoneyParseException('الجزء الصحيح غير صالح', input);
    }

    final whole = int.tryParse(wholeStr);
    if (whole == null) {
      throw MoneyParseException(
        'الرقم كبير جداً ويتجاوز النطاق المدعوم',
        input,
      );
    }

    var qirshPart = 0;
    if (parts.length == 2) {
      final decStr = parts[1];
      if (era == CurrencyEra.oldEra) {
        throw MoneyParseException(
          'الليرة القديمة لا تدعم كسور القروش العشرية',
          input,
        );
      }
      if (decStr.length > 2) {
        throw MoneyParseException(
          'الحد الأقصى للكسور هو منزلتان عشريتان (قروش)',
          input,
        );
      }
      if (decStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(decStr)) {
        throw MoneyParseException('الجزء العشري غير صالح', input);
      }
      // تحويل المنزلة العشرية إلى قروش: .5 -> 50 قرش, .05 -> 5 قروش
      final padded = decStr.padRight(2, '0');
      qirshPart = int.parse(padded);
    }

    final multiplier = era == CurrencyEra.oldEra
        ? MoneyAmount.qirshPerOldSyp
        : MoneyAmount.qirshPerNewSyp;
    if (whole > (MoneyAmount.maxSafeQirsh - qirshPart) ~/ multiplier) {
      throw MoneyParseException(
        'المبلغ يتجاوز الحد الأقصى المالي المدعوم',
        input,
      );
    }
    return MoneyAmount.fromQirsh((whole * multiplier + qirshPart) * sign);
  }
}
