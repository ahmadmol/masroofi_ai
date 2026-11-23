/// بيان النسخة الاحتياطية (Backup Manifest)
class BackupManifest {
  const BackupManifest({
    required this.backupVersion,
    required this.appVersion,
    required this.createdAtUtc,
    required this.eventCount,
    required this.transactionCount,
    required this.accountCount,
    required this.debtCount,
    required this.budgetCount,
    required this.obligationCount,
    required this.eventsHash,
    this.description,
  });

  final int backupVersion;
  final String appVersion;
  final DateTime createdAtUtc;
  final int eventCount;
  final int transactionCount;
  final int accountCount;
  final int debtCount;
  final int budgetCount;
  final int obligationCount;
  final String eventsHash;
  final String? description;

  Map<String, dynamic> toJson() => {
        'backupVersion': backupVersion,
        'appVersion': appVersion,
        'createdAtUtc': createdAtUtc.toIso8601String(),
        'eventCount': eventCount,
        'transactionCount': transactionCount,
        'accountCount': accountCount,
        'debtCount': debtCount,
        'budgetCount': budgetCount,
        'obligationCount': obligationCount,
        'eventsHash': eventsHash,
        'description': description,
      };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    return BackupManifest(
      backupVersion: (json['backupVersion'] as int?) ?? 1,
      appVersion: (json['appVersion'] as String?) ?? '1.0.0+8',
      createdAtUtc: DateTime.parse(json['createdAtUtc'] as String),
      eventCount: (json['eventCount'] as int?) ?? 0,
      transactionCount: (json['transactionCount'] as int?) ?? 0,
      accountCount: (json['accountCount'] as int?) ?? 0,
      debtCount: (json['debtCount'] as int?) ?? 0,
      budgetCount: (json['budgetCount'] as int?) ?? 0,
      obligationCount: (json['obligationCount'] as int?) ?? 0,
      eventsHash: (json['eventsHash'] as String?) ?? '',
      description: json['description'] as String?,
    );
  }
}

/// معاينة شاملة للنسخة الاحتياطية قبل تأكيد الاستعادة (Backup Preview)
class BackupPreview {
  const BackupPreview({
    required this.manifest,
    required this.earliestDateUtc,
    required this.latestDateUtc,
    required this.totalIncomeNewSypQirsh,
    required this.totalExpenseNewSypQirsh,
    required this.totalNetWealthNewSypQirsh,
    required this.isCompatible,
    required this.integrityVerified,
    this.compatibilityWarning,
  });

  final BackupManifest manifest;
  final DateTime? earliestDateUtc;
  final DateTime? latestDateUtc;
  final int totalIncomeNewSypQirsh;
  final int totalExpenseNewSypQirsh;
  final int? totalNetWealthNewSypQirsh;
  final bool isCompatible;
  final bool integrityVerified;
  final String? compatibilityWarning;
}
