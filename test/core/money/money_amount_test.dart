import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';

void main() {
  group('MoneyAmount — اختبارات دقة المال والتحويل الرسمي 100:1', () {
    test('100 قديمة = 1 جديدة و 800,000 قديمة = 8,000 جديدة وليست 80,000', () {
      final oldAmount = MoneyAmount.fromOldSyp(800000);
      expect(oldAmount.newSypQirsh, equals(800000));
      expect(oldAmount.newSypWhole, equals(8000));
      expect(oldAmount.newSypQirshPart, equals(0));
      expect(oldAmount.oldSypValue, equals(800000));

      // 800,000 قديمة لا تساوي 80,000 جديدة
      final eightyThousandNew = MoneyAmount.fromNewSyp(80000);
      expect(oldAmount, isNot(equals(eightyThousandNew)));
      expect(eightyThousandNew.oldSypValue, equals(8000000));
    });

    test('20,000 جديدة = 2,000,000 قرش جديد و 20,000 قديمة = 20,000 قرش جديد', () {
      final twentyThousandNew = MoneyAmount.fromNewSyp(20000);
      expect(twentyThousandNew.newSypQirsh, equals(2000000));
      expect(twentyThousandNew.newSypWhole, equals(20000));
      expect(twentyThousandNew.oldSypValue, equals(2000000));

      final twentyThousandOld = MoneyAmount.fromOldSyp(20000);
      expect(twentyThousandOld.newSypQirsh, equals(20000));
      expect(twentyThousandOld.newSypWhole, equals(200));
      expect(twentyThousandOld.oldSypValue, equals(20000));
    });

    test('0.01 جديدة = 1 قرش جديد و 1.50 جديدة = 150 قرش جديد', () {
      final oneQirsh = MoneyAmount.fromNewSypWithQirsh(wholeNewSyp: 0, qirshPart: 1);
      expect(oneQirsh.newSypQirsh, equals(1));
      expect(oneQirsh.newSypWhole, equals(0));
      expect(oneQirsh.newSypQirshPart, equals(1));

      final oneFifty = MoneyAmount.fromNewSypWithQirsh(wholeNewSyp: 1, qirshPart: 50);
      expect(oneFifty.newSypQirsh, equals(150));
      expect(oneFifty.newSypWhole, equals(1));
      expect(oneFifty.newSypQirshPart, equals(50));
      expect(oneFifty.oldSypValue, equals(150));
    });

    test('العمليات الحسابية بدقة صحيحة تامة دون double', () {
      final a = MoneyAmount.fromNewSyp(150);
      final b = MoneyAmount.fromNewSyp(50);

      expect((a + b).newSypWhole, equals(200));
      expect((a - b).newSypWhole, equals(100));
      expect((a * 3).newSypWhole, equals(450));
      expect((-b).newSypWhole, equals(-50));
      expect((-b).isNegative, isTrue);
      expect(a.isPositive, isTrue);
    });

    test('المقارنة والترتيب (Comparable)', () {
      final small = MoneyAmount.fromNewSyp(10);
      final big = MoneyAmount.fromNewSyp(20);

      expect(small < big, isTrue);
      expect(big > small, isTrue);
      expect(small.compareTo(big), isNegative);
      expect(big.compareTo(small), isPositive);
      expect(small == MoneyAmount.fromNewSyp(10), isTrue);
    });

    test('التحويل من وإلى JSON مع إصدار قاعدة التحويل', () {
      final amount = MoneyAmount.fromNewSyp(500);
      final json = amount.toJson();

      expect(json['newSypQirsh'], equals(50000));
      expect(json['conversionRuleVersion'], equals('syp-2026-100-to-1'));

      final restored = MoneyAmount.fromJson(json);
      expect(restored, equals(amount));
      expect(restored.conversionRuleVersion, equals(MoneyAmount.defaultConversionRuleVersion));
    });

    test('رفض المبالغ التي تتجاوز النطاق الآمن', () {
      expect(
        () => MoneyAmount.fromNewSyp(1000000000000000),
        throwsArgumentError,
      );
    });
  });
}
