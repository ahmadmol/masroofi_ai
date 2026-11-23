/// تمثيل مالي دقيق بالأعداد الصحيحة فقط (دون استخدام double نهائياً).
///
/// وحدة التخزين الدقيقة: [newSypQirsh] كعدد صحيح.
/// - 1 ليرة سورية جديدة = 100 قرش جديد.
/// - 1 ليرة سورية قديمة = 1 قرش جديد (استناداً إلى المرسوم رقم 293 لعام 2025: 100 قديمة = 1 جديدة).
///
/// أمثلة مثبتة:
/// - 20,000 جديدة = 2,000,000 قرش جديد.
/// - 20,000 قديمة = 20,000 قرش جديد (= 200 جديدة).
/// - 800,000 قديمة = 800,000 قرش جديد (= 8,000 جديدة، وليست 80,000).
/// - 80,000 جديدة = 8,000,000 قرش جديد (= 8,000,000 قديمة).
/// - 0.01 جديدة = 1 قرش جديد.
/// - 1.50 جديدة = 150 قرش جديد.
class MoneyAmount implements Comparable<MoneyAmount> {
  const MoneyAmount.fromQirsh(this.newSypQirsh)
    : conversionRuleVersion = defaultConversionRuleVersion;

  const MoneyAmount._internal({
    required this.newSypQirsh,
    required this.conversionRuleVersion,
  });

  /// إنشاء مبلغ من الليرات السورية الجديدة الكاملة (1 ليرة جديدة = 100 قرش)
  factory MoneyAmount.fromNewSyp(int newSyp) {
    _checkBounds(newSyp, 'newSyp', qirshPerNewSyp);
    return MoneyAmount.fromQirsh(newSyp * qirshPerNewSyp);
  }

  /// إنشاء مبلغ من الليرات السورية القديمة (1 ليرة قديمة = 1 قرش جديد)
  factory MoneyAmount.fromOldSyp(int oldSyp) {
    _checkBounds(oldSyp, 'oldSyp', qirshPerOldSyp);
    return MoneyAmount.fromQirsh(oldSyp * qirshPerOldSyp);
  }

  /// إنشاء مبلغ من الليرات الجديدة مع القروش (مثال: 15 ليرة و 50 قرش)
  factory MoneyAmount.fromNewSypWithQirsh({
    required int wholeNewSyp,
    required int qirshPart,
  }) {
    if (qirshPart < 0 || qirshPart >= qirshPerNewSyp) {
      throw ArgumentError.value(
        qirshPart,
        'qirshPart',
        'القروش يجب أن تكون بين 0 و 99',
      );
    }
    _checkBounds(wholeNewSyp, 'wholeNewSyp', qirshPerNewSyp, qirshPart);
    final sign = wholeNewSyp < 0 ? -1 : 1;
    final totalQirsh = (wholeNewSyp.abs() * qirshPerNewSyp + qirshPart) * sign;
    return MoneyAmount.fromQirsh(totalQirsh);
  }

  /// صفر ليرة
  static const MoneyAmount zero = MoneyAmount.fromQirsh(0);

  /// عدد القروش في الليرة السورية الجديدة الواحدة
  static const int qirshPerNewSyp = 100;

  /// عدد القروش الجديدة في الليرة القديمة الواحدة (100 قديمة = 1 جديدة = 100 قرش)
  static const int qirshPerOldSyp = 1;

  /// نسبة الليرة القديمة إلى الجديدة (100 قديمة = 1 جديدة)
  static const int oldSypPerNewSyp = 100;

  /// إصدار قاعدة التحويل الرسمية
  static const String defaultConversionRuleVersion = 'syp-2026-100-to-1';

  /// أقصى قيمة آمنة لمنع overflow
  static const int maxSafeQirsh =
      9000000000000000; // 9e15 قرش (أكثر من 90 تريليون ليرة جديدة)

  /// القيمة المخزنة بوحدة القرش السوري الجديد (عدد صحيح)
  final int newSypQirsh;

  /// إصدار قاعدة التحويل
  final String conversionRuleVersion;

  static void _checkBounds(
    int value,
    String paramName,
    int multiplier, [
    int qirshPart = 0,
  ]) {
    final maxWhole = (maxSafeQirsh - qirshPart) ~/ multiplier;
    if (value < -maxWhole || value > maxWhole) {
      throw ArgumentError.value(
        value,
        paramName,
        'المبلغ يتجاوز الحد الأقصى المالي المدعوم',
      );
    }
  }

  /// الجزء الصحيح من الليرة الجديدة (مثال: 1550 قرش -> 15 ليرة)
  int get newSypWhole => newSypQirsh ~/ qirshPerNewSyp;

  /// كسر القروش من الليرة الجديدة (مثال: 1550 قرش -> 50 قرش)
  int get newSypQirshPart => newSypQirsh.abs() % qirshPerNewSyp;

  /// القيمة المعادلة بالليرة السورية القديمة (كل 1 قرش جديد = 1 ليرة قديمة)
  int get oldSypValue => newSypQirsh;

  /// هل المبلغ سالب؟
  bool get isNegative => newSypQirsh < 0;

  /// هل المبلغ صفر؟
  bool get isZero => newSypQirsh == 0;

  /// هل المبلغ موجب؟
  bool get isPositive => newSypQirsh > 0;

  /// القيمة المطلقة للمبلغ
  MoneyAmount abs() => MoneyAmount.fromQirsh(newSypQirsh.abs());

  /// الجمع الدقيق
  MoneyAmount operator +(MoneyAmount other) {
    return MoneyAmount.fromQirsh(newSypQirsh + other.newSypQirsh);
  }

  /// الطرح الدقيق
  MoneyAmount operator -(MoneyAmount other) {
    return MoneyAmount.fromQirsh(newSypQirsh - other.newSypQirsh);
  }

  /// الضرب في عدد صحيح
  MoneyAmount operator *(int multiplier) {
    return MoneyAmount.fromQirsh(newSypQirsh * multiplier);
  }

  /// السالب
  MoneyAmount operator -() => MoneyAmount.fromQirsh(-newSypQirsh);

  @override
  int compareTo(MoneyAmount other) {
    return newSypQirsh.compareTo(other.newSypQirsh);
  }

  bool operator >(MoneyAmount other) => newSypQirsh > other.newSypQirsh;
  bool operator >=(MoneyAmount other) => newSypQirsh >= other.newSypQirsh;
  bool operator <(MoneyAmount other) => newSypQirsh < other.newSypQirsh;
  bool operator <=(MoneyAmount other) => newSypQirsh <= other.newSypQirsh;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MoneyAmount && other.newSypQirsh == newSypQirsh;
  }

  @override
  int get hashCode => newSypQirsh.hashCode;

  @override
  String toString() {
    return 'MoneyAmount(newSypQirsh: $newSypQirsh, wholeNew: $newSypWhole, qirshPart: $newSypQirshPart)';
  }

  Map<String, dynamic> toJson() => {
    'newSypQirsh': newSypQirsh,
    'conversionRuleVersion': conversionRuleVersion,
  };

  factory MoneyAmount.fromJson(Map<String, dynamic> json) {
    return MoneyAmount._internal(
      newSypQirsh: json['newSypQirsh'] as int,
      conversionRuleVersion:
          (json['conversionRuleVersion'] as String?) ??
          defaultConversionRuleVersion,
    );
  }
}
