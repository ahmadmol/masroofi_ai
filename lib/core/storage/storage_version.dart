/// ثوابت إصدارات التخزين المحلي لتطبيق مصروفي
class StorageVersion {
  const StorageVersion._();

  /// إصدار المخطط الحالي لإعدادات التطبيق
  static const int currentSettingsSchemaVersion = 1;

  /// إصدار المخطط الحالي لسجل الأحداث (Event Store)
  static const int currentEventStoreSchemaVersion = 1;

  /// مسار التخزين الفرعي
  static const String storageSubDir = 'masroofi/v1';
}
