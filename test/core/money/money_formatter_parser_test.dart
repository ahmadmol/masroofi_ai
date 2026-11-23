import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';
import 'package:masroofi_ai/core/money/money_parser.dart';

void main() {
  test('new-lira input handles separators and rejects ambiguous precision', () {
    final cases = <String, int?>{
      '١٬٥٠٠': 150000,
      '1,500': 150000,
      '1.500': null,
      '٢٥٠٠٫٥': 250050,
      ' ۲٬۵۰۰٫۰۵ ج ': 250005,
      '0.005': null,
      '1500 ق': null,
      '-1.5': null,
      '90,000,000,000,000.01': null,
      ' ': null,
    };
    for (final MapEntry(key: input, value: qirsh) in cases.entries) {
      expect(
        MoneyParser.tryParseNewSyp(input)?.newSypQirsh,
        qirsh,
        reason: input,
      );
    }
  });

  test(
    'exact money formatting round-trips across digit sets and amount limits',
    () {
      final random = Random(236);
      final amounts = [
        -MoneyAmount.maxSafeQirsh,
        -1,
        0,
        1,
        99,
        100,
        MoneyAmount.maxSafeQirsh,
        for (var i = 0; i < 160; i++)
          (random.nextInt(90000000) * 100000000 + random.nextInt(100000000)) *
              (i.isEven ? 1 : -1),
      ];
      for (final currency in [CurrencyEra.newEra, CurrencyEra.oldEra]) {
        for (final eastern in [false, true]) {
          for (final qirsh in amounts) {
            final formatted = MoneyFormatter.format(
              amount: MoneyAmount.fromQirsh(qirsh),
              era: currency,
              includeCurrency: false,
              useEasternArabicDigits: eastern,
            );
            expect(
              MoneyParser.parse(
                formatted,
                era: currency,
                allowNegative: true,
              ).newSypQirsh,
              qirsh,
              reason: formatted,
            );
          }
        }
      }
    },
  );

  test('currency suffixes retain exact values across digit sets', () {
    expect(MoneyParser.parse('۲۰٬۰۰۰ق').newSypQirsh, 20000);
    expect(MoneyParser.parse('+٢٠٠٫٠٥ ج').newSypQirsh, 20005);
    expect(MoneyParser.parse('−1.25 ج', allowNegative: true).newSypQirsh, -125);
    expect(MoneyParser.tryParse('50,000 قديم'), isNull);
    expect(MoneyParser.tryParse('200 طريق'), isNull);
    expect(MoneyParser.tryParse('٢٠٠٫٥ ق'), isNull);
    expect(MoneyParser.parse('٠ ق').isZero, isTrue);
    expect(
      MoneyParser.parse('9,000,000,000,000,000 ق').newSypQirsh,
      MoneyAmount.maxSafeQirsh,
    );
    expect(MoneyParser.tryParse('9,000,000,000,000,001 ق'), isNull);
    expect(
      MoneyAmount.fromOldSyp(MoneyAmount.maxSafeQirsh).newSypQirsh,
      MoneyAmount.maxSafeQirsh,
    );
    expect(const MoneyAmount.fromQirsh(-125).newSypQirshPart, 25);
    expect(
      MoneyFormatter.format(
        amount: MoneyParser.parse('۲۰٬۰۰۰ق'),
        abbreviateCurrency: true,
      ),
      '200 ل.س',
    );
  });
  group('MoneyFormatter — تنسيق المبالغ والعرض', () {
    test('تنسيق بالعملة الجديدة والقديمة بدقة', () {
      final amount = MoneyAmount.fromNewSyp(20000);

      // بالليرة الجديدة
      final formattedNew = MoneyFormatter.format(
        amount: amount,
        era: CurrencyEra.newEra,
      );
      expect(formattedNew, equals('20,000 ل.س جديدة'));

      // بالليرة القديمة (100:1 -> 2,000,000)
      final formattedOld = MoneyFormatter.format(
        amount: amount,
        era: CurrencyEra.oldEra,
      );
      expect(formattedOld, equals('2,000,000 ل.س قديمة'));

      // القيمة المخزنة لم تتغير مطلقاً
      expect(amount.newSypQirsh, equals(2000000));
    });

    test('تنسيق القروش العشرية بالليرة الجديدة', () {
      final amount = MoneyAmount.fromNewSypWithQirsh(
        wholeNewSyp: 15,
        qirshPart: 50,
      );
      final formatted = MoneyFormatter.format(
        amount: amount,
        era: CurrencyEra.newEra,
      );
      expect(formatted, equals('15.50 ل.س جديدة'));
    });

    test('تنسيق الأرقام المشرقية (Eastern Arabic Digits)', () {
      final amount = MoneyAmount.fromNewSyp(20000);
      final formatted = MoneyFormatter.format(
        amount: amount,
        era: CurrencyEra.newEra,
        useEasternArabicDigits: true,
      );
      expect(formatted, equals('٢٠,٠٠٠ ل.س جديدة'));
    });

    test('تنسيق المبالغ السالبة مع الحفاظ على الإشارة', () {
      final negative = -MoneyAmount.fromNewSyp(500);
      final formatted = MoneyFormatter.format(
        amount: negative,
        era: CurrencyEra.newEra,
      );
      expect(formatted, equals('- 500 ل.س جديدة'));
    });

    test('التنسيق المختصر للبطاقات (formatCompact)', () {
      final twentyK = MoneyAmount.fromNewSyp(20000);
      expect(
        MoneyFormatter.formatCompact(amount: twentyK, era: CurrencyEra.newEra),
        equals('20 ألف ل.س جديدة'),
      );

      final oneMillion = MoneyAmount.fromNewSyp(1500000);
      expect(
        MoneyFormatter.formatCompact(
          amount: oneMillion,
          era: CurrencyEra.newEra,
        ),
        equals('1.5 مليون ل.س جديدة'),
      );
    });
  });

  group('MoneyParser — تحليل المدخلات النصية وتحويلها للأعداد الصحيحة', () {
    test('تحليل الأرقام اللاتينية والعربية مع فواصل الآلاف', () {
      final parsedLatin = MoneyParser.parse('20,000', era: CurrencyEra.newEra);
      final parsedArabic = MoneyParser.parse('٢٠٬٠٠٠', era: CurrencyEra.newEra);

      expect(parsedLatin.newSypWhole, equals(20000));
      expect(parsedArabic.newSypWhole, equals(20000));
      expect(parsedLatin, equals(parsedArabic));
    });

    test('تحليل الكسور العشرية بدقة قروش صحيحة', () {
      final parsed1 = MoneyParser.parse('15.50', era: CurrencyEra.newEra);
      expect(parsed1.newSypWhole, equals(15));
      expect(parsed1.newSypQirshPart, equals(50));
      expect(parsed1.newSypQirsh, equals(1550));

      final parsed2 = MoneyParser.parse('15.5', era: CurrencyEra.newEra);
      expect(parsed2.newSypQirsh, equals(1550));

      final parsed3 = MoneyParser.parse('15.05', era: CurrencyEra.newEra);
      expect(parsed3.newSypQirsh, equals(1505));
    });

    test('تحليل المبالغ بالليرة القديمة (1 ليرة قديمة = 1 قرش جديد)', () {
      final parsed = MoneyParser.parse('800000', era: CurrencyEra.oldEra);
      expect(parsed.newSypQirsh, equals(800000));
      expect(parsed.newSypWhole, equals(8000));
      expect(parsed.oldSypValue, equals(800000));
    });

    test('رفض الكسور للعملة القديمة ورفض أكثر من منزلتين للجديدة', () {
      expect(
        () => MoneyParser.parse('100.5', era: CurrencyEra.oldEra),
        throwsA(isA<MoneyParseException>()),
      );

      expect(
        () => MoneyParser.parse('100.555', era: CurrencyEra.newEra),
        throwsA(isA<MoneyParseException>()),
      );
    });

    test(
      'رفض النصوص الفارغة أو غير الصالحة أو المبالغ السالبة غير المسموحة',
      () {
        expect(
          () => MoneyParser.parse(''),
          throwsA(isA<MoneyParseException>()),
        );
        expect(
          () => MoneyParser.parse('abc'),
          throwsA(isA<MoneyParseException>()),
        );
        expect(
          () => MoneyParser.parse('10.20.30'),
          throwsA(isA<MoneyParseException>()),
        );
        expect(
          () => MoneyParser.parse('-50', allowNegative: false),
          throwsA(isA<MoneyParseException>()),
        );

        // السماح بالسالب عند تحديد allowNegative: true
        final negative = MoneyParser.parse('-50', allowNegative: true);
        expect(negative.isNegative, isTrue);
        expect(negative.newSypWhole, equals(-50));
      },
    );

    test('tryParse يعيد null عند الخطأ بدلاً من الرمي', () {
      expect(MoneyParser.tryParse('invalid'), isNull);
      expect(MoneyParser.tryParse('20000'), isNotNull);
    });
  });
}
