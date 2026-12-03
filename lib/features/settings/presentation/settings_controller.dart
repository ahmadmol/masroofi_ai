import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/notifications/push_notification_adapter.dart';
import '../../../core/storage/app_directories.dart';
import '../data/app_settings_repository.dart';
import '../domain/app_settings.dart';

/// مزود مجلدات التطبيق
final appDirectoriesProvider = Provider<AppDirectories>((ref) {
  return AppDirectories();
});

/// مزود مستودع الإعدادات
final appSettingsRepositoryProvider = Provider<AppSettingsRepository>((ref) {
  final directories = ref.watch(appDirectoriesProvider);
  return LocalAppSettingsRepository(appDirectories: directories);
});

/// متحكم ومزود إعدادات التطبيق التفاعلي
final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
      SettingsController.new,
      retry: (_, _) => null,
    );

enum FcmStatus {
  pending,
  enabled,
  disabled,
  permissionDenied,
  activationFailed,
  revocationFailed,
  consentSaveFailed,
  unsupported,
}

final fcmStatusProvider = NotifierProvider<FcmStatusNotifier, FcmStatus>(
  FcmStatusNotifier.new,
);

class FcmStatusNotifier extends Notifier<FcmStatus> {
  @override
  FcmStatus build() => FcmStatus.pending;

  void update(FcmStatus status) => state = status;
}

class SettingsController extends AsyncNotifier<AppSettings> {
  int _fcmRevision = 0;

  @override
  Future<AppSettings> build() async {
    final repository = ref.watch(appSettingsRepositoryProvider);
    try {
      final saved = await repository.loadSettings();
      if (ref.mounted) unawaited(_syncFcm(saved.fcmPushEnabled));
      return saved;
    } catch (_) {
      if (ref.mounted) unawaited(_syncFcm(false));
      rethrow;
    }
  }

  /// تحديث وضع المظهر (فاتح / داكن / النظام)
  Future<void> updateThemeMode(AppThemeMode mode) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(themeMode: mode);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث العملة المفضلة للعرض (جديدة / قديمة)
  Future<void> updatePreferredCurrency(CurrencyEra era) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(preferredCurrencyEra: era);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث يوم بداية الأسبوع
  Future<void> updateWeekStartsOn(WeekStartDay day) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(weekStartsOn: day);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث تفضيل تقليل الحركة
  Future<void> updateReducedMotion(bool reduced) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(reducedMotion: reduced);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// إتمام مرحلة التهيئة (Onboarding) وحفظ الإعدادات الأولية
  Future<void> completeOnboarding({
    required CurrencyEra preferredCurrencyEra,
    int? openingBalanceNewQirsh,
    int? monthlyBudgetNewQirsh,
  }) async {
    final current = state.value ?? await future;
    final updated = current.copyWith(
      onboardingCompleted: true,
      preferredCurrencyEra: preferredCurrencyEra,
      onboardingDraft: OnboardingDraft(
        openingBalanceNewQirsh: openingBalanceNewQirsh,
        monthlyBudgetNewQirsh:
            monthlyBudgetNewQirsh ??
            current.onboardingDraft?.monthlyBudgetNewQirsh,
      ),
    );
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
    if (ref.mounted) state = AsyncData(updated);
  }

  /// تحديث إعدادات قفل التطبيق ورمز PIN (Script 05)
  Future<void> updateAppLock({
    required bool enabled,
    String? pinHash,
    String? salt,
    bool? biometrics,
    int? autoLockDuration,
    bool clearPin = false,
  }) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(
      appLockEnabled: enabled,
      appLockPinHash: clearPin ? null : (pinHash ?? current.appLockPinHash),
      appLockSalt: clearPin ? null : (salt ?? current.appLockSalt),
      biometricsEnabled: biometrics ?? current.biometricsEnabled,
      autoLockDurationSeconds:
          autoLockDuration ?? current.autoLockDurationSeconds,
      clearPin: clearPin,
    );
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث تفضيل حجب/إخفاء المبالغ على الشاشة الرئيسية (Script 05)
  Future<void> updateMaskAmountsOnDashboard(bool mask) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(maskAmountsOnDashboard: mask);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث إعدادات الإشعارات والتذكيرات (Script 05)
  Future<void> updateNotificationSettings({
    bool? enabled,
    bool? dailyReminder,
    int? reminderHour,
    int? reminderMinute,
    bool? budgetAlerts,
    bool? debtAlerts,
    bool? hideSensitive,
  }) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(
      notificationsEnabled: enabled ?? current.notificationsEnabled,
      dailyReminderEnabled: dailyReminder ?? current.dailyReminderEnabled,
      dailyReminderHour: reminderHour ?? current.dailyReminderHour,
      dailyReminderMinute: reminderMinute ?? current.dailyReminderMinute,
      budgetAlertsEnabled: budgetAlerts ?? current.budgetAlertsEnabled,
      debtAlertsEnabled: debtAlerts ?? current.debtAlertsEnabled,
      hideSensitiveAmountsInNotifications:
          hideSensitive ?? current.hideSensitiveAmountsInNotifications,
    );
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث مهلة القفل التلقائي
  Future<void> updateAutoLockDuration(int seconds) async {
    final current = state.value ?? AppSettings.defaultSettings;
    await updateAppLock(
      enabled: current.appLockEnabled,
      autoLockDuration: seconds,
    );
  }

  /// تحديث حالة تفعيل الإشعارات
  Future<void> updateNotificationsEnabled(bool enabled) async {
    await updateNotificationSettings(enabled: enabled);
  }

  /// تحديث تفعيل التذكير اليومي
  Future<void> updateDailyReminderEnabled(bool enabled) async {
    await updateNotificationSettings(dailyReminder: enabled);
  }

  /// تحديث تفعيل تنبيهات الميزانية
  Future<void> updateBudgetAlertsEnabled(bool enabled) async {
    await updateNotificationSettings(budgetAlerts: enabled);
  }

  /// تحديث تفعيل تنبيهات الديون
  Future<void> updateDebtAlertsEnabled(bool enabled) async {
    await updateNotificationSettings(debtAlerts: enabled);
  }

  /// تحديث إخفاء المبالغ في الإشعارات
  Future<void> updateHideSensitiveAmounts(bool hide) async {
    await updateNotificationSettings(hideSensitive: hide);
  }

  /// تحديث الحذف التلقائي للتسجيلات الصوتية بعد التأكيد (Script 05)
  Future<void> updateAutoDeleteAudio(bool autoDelete) async {
    final current = state.value ?? AppSettings.defaultSettings;
    final updated = current.copyWith(
      autoDeleteAudioAfterConfirmation: autoDelete,
    );
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// تحديث تفعيل مهايئ إشعارات Firebase (Script 05)
  Future<void> updateFcmPushEnabled(bool enabled) async {
    final current = state.value ?? await future;
    if (!ref.mounted) return;
    await _saveFcmSettings(current.copyWith(fcmPushEnabled: enabled));
  }

  /// تحديث عام لأي حقل (مفتاح الذكاء الاصطناعي، المحرك الصوتي، نقاط الدخول...).
  Future<void> updateWith(AppSettings Function(AppSettings) change) async {
    final current = state.value ?? await future;
    if (!ref.mounted) return;
    final updated = change(current);
    state = AsyncData(updated);
    await ref.read(appSettingsRepositoryProvider).saveSettings(updated);
  }

  /// إعادة تعيين الإعدادات بالكامل إلى الوضع الافتراضي
  Future<void> resetSettings() async {
    await _saveFcmSettings(AppSettings.defaultSettings);
  }

  Future<void> _saveFcmSettings(AppSettings updated) {
    final repository = ref.read(appSettingsRepositoryProvider);
    final saved = repository.saveSettings(updated);
    final result = _syncFcm(
      updated.fcmPushEnabled,
      savedConsent: saved,
      requestPermission: true,
    );
    state = AsyncData(updated);
    return result;
  }

  Future<void> _syncFcm(
    bool enabled, {
    Future<void>? savedConsent,
    bool requestPermission = false,
  }) async {
    final revision = ++_fcmRevision;
    final adapter = ref.read(firebasePushNotificationAdapterProvider);
    final notifier = ref.read(fcmStatusProvider.notifier);
    notifier.update(FcmStatus.pending);

    var saveFailed = false;
    final persisted = savedConsent?.catchError((Object error) {
      saveFailed = true;
      throw error;
    });
    var result = enabled ? FcmStatus.enabled : FcmStatus.disabled;
    try {
      if (enabled && adapter.isConfigured) {
        await adapter.initialize(
          savedConsent: persisted,
          requestPermission: requestPermission,
        );
      } else {
        await Future.wait([adapter.deleteToken(), ?persisted]);
        if (enabled) result = FcmStatus.unsupported;
      }
    } on FcmPermissionDenied {
      result = FcmStatus.permissionDenied;
    } catch (_) {
      result = saveFailed
          ? FcmStatus.consentSaveFailed
          : enabled
          ? FcmStatus.activationFailed
          : FcmStatus.revocationFailed;
    }
    if (ref.mounted && revision == _fcmRevision) notifier.update(result);
  }
}
