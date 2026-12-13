/// حقبة العملة السورية: قديمة أو جديدة أو غير محددة
enum CurrencyEra {
  /// الليرة السورية الجديدة (المرسوم 293 لعام 2025)
  newEra('new', 'ل.س جديدة', 'جديدة'),

  /// الليرة السورية القديمة
  oldEra('old', 'ل.س قديمة', 'قديمة'),

  /// غير محدد (يُستخدم عند الالتباس في المدخلات الصوتية لاحقاً)
  unknown('unknown', 'ل.س', 'غير محدد'),

  usd('usd', 'دولار', 'دولار');

  const CurrencyEra(this.code, this.displayName, this.shortName);

  final String code;
  final String displayName;
  final String shortName;

  String get currencyCode => this == usd ? 'USD' : 'SYP';

  static CurrencyEra forCurrency(String code) => code == 'USD' ? usd : newEra;

  String get abbreviation => switch (this) {
    newEra => 'ج',
    oldEra => 'ق',
    unknown => 'ل.س',
    usd => 'دولار',
  };

  String get fullName => switch (this) {
    newEra => 'ليرة سورية جديدة',
    oldEra => 'ليرة سورية قديمة',
    unknown => 'ليرة سورية',
    usd => 'دولار أمريكي',
  };

  static const abbreviationLegend =
      'ج = ليرة سورية جديدة • ق = ليرة سورية قديمة';

  static CurrencyEra fromCode(String? code) {
    switch (code) {
      case 'new':
        return CurrencyEra.newEra;
      case 'usd':
        return CurrencyEra.usd;
      case 'old':
        return CurrencyEra.oldEra;
      default:
        return CurrencyEra.unknown;
    }
  }
}
