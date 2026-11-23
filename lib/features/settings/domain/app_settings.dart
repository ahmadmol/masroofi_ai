import 'package:flutter/material.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/storage/storage_version.dart';

/// وضع المظهر (Theme Mode)
enum AppThemeMode {
  system('system', 'حسب النظام', ThemeMode.system),
  light('light', 'فاتح', ThemeMode.light),
  dark('dark', 'داكن', ThemeMode.dark);

  const AppThemeMode(this.code, this.displayName, this.flutterThemeMode);

  final String code;
  final String displayName;
  final ThemeMode flutterThemeMode;

  static AppThemeMode fromCode(String? code) {
    switch (code) {
      case 'light':
        return AppThemeMode.light;
      case 'dark':
        return AppThemeMode.dark;
      default:
        return AppThemeMode.system;
    }
  }
}

/// يوم بداية الأسبوع
enum WeekStartDay {
  saturday('saturday', 'السبت', DateTime.saturday),
  sunday('sunday', 'الأحد', DateTime.sunday),
  monday('monday', 'الاثنين', DateTime.monday);

  const WeekStartDay(this.code, this.displayName, this.weekdayNumber);

  final String code;
  final String displayName;
  final int weekdayNumber;

  static WeekStartDay fromCode(String? code) {
    switch (code) {
      case 'sunday':
        return WeekStartDay.sunday;
      case 'monday':
        return WeekStartDay.monday;
      default:
        return WeekStartDay.saturday;
    }
  }
}

/// مسودة الرصيد والميزانية الافتتاحيين من خطوة التهيئة (Onboarding)
///
/// هذه مسودة فقط وليست حساباً بنكياً أو حركة مالية بعد؛
/// سيتم ترحيلها إلى حساب مالي فعلي في Script 02.
class OnboardingDraft {
  const OnboardingDraft({
    this.openingBalanceNewQirsh,
    this.monthlyBudgetNewQirsh,
    this.note = 'Pending Script 02 migration into real financial entities',
  });

  final int? openingBalanceNewQirsh;
  final int? monthlyBudgetNewQirsh;
  final String note;

  Map<String, dynamic> toJson() => {
        'openingBalanceNewQirsh': openingBalanceNewQirsh,
        'monthlyBudgetNewQirsh': monthlyBudgetNewQirsh,
        'note': note,
      };

  factory OnboardingDraft.fromJson(Map<String, dynamic> json) {
    return OnboardingDraft(
      openingBalanceNewQirsh: json['openingBalanceNewQirsh'] as int?,
      monthlyBudgetNewQirsh: json['monthlyBudgetNewQirsh'] as int?,
      note: (json['note'] as String?) ??
          'Pending Script 02 migration into real financial entities',
    );
  }

  OnboardingDraft copyWith({
    int? openingBalanceNewQirsh,
    int? monthlyBudgetNewQirsh,
    String? note,
  }) {
    return OnboardingDraft(
      openingBalanceNewQirsh:
          openingBalanceNewQirsh ?? this.openingBalanceNewQirsh,
      monthlyBudgetNewQirsh:
          monthlyBudgetNewQirsh ?? this.monthlyBudgetNewQirsh,
      note: note ?? this.note,
    );
  }
}

/// إعدادات التطبيق المحفوظة محلياً
class AppSettings {
  const AppSettings({
    this.schemaVersion = StorageVersion.currentSettingsSchemaVersion,
    this.onboardingCompleted = false,
    this.themeMode = AppThemeMode.system,
    this.preferredCurrencyEra = CurrencyEra.newEra,
    this.weekStartsOn = WeekStartDay.saturday,
    this.reducedMotion = false,
    this.onboardingDraft,
    this.appLockEnabled = false,
    this.appLockPinHash,
    this.appLockSalt,
    this.biometricsEnabled = false,
    this.autoLockDurationSeconds = 0,
    this.maskAmountsOnDashboard = false,
    this.notificationsEnabled = true,
    this.dailyReminderEnabled = true,
    this.dailyReminderHour = 21,
    this.dailyReminderMinute = 0,
    this.budgetAlertsEnabled = true,
    this.debtAlertsEnabled = true,
    this.hideSensitiveAmountsInNotifications = true,
    this.autoDeleteAudioAfterConfirmation = true,
    this.fcmPushEnabled = false,
  });

  final int schemaVersion;
  final bool onboardingCompleted;
  final AppThemeMode themeMode;
  final CurrencyEra preferredCurrencyEra;
  final WeekStartDay weekStartsOn;
  final bool reducedMotion;
  final OnboardingDraft? onboardingDraft;

  // الأمان وقفل التطبيق (Script 05)
  final bool appLockEnabled;
  final String? appLockPinHash;
  final String? appLockSalt;
  final bool biometricsEnabled;
  final int autoLockDurationSeconds;
  final bool maskAmountsOnDashboard;

  // الإشعارات والتنبيهات (Script 05)
  final bool notificationsEnabled;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool budgetAlertsEnabled;
  final bool debtAlertsEnabled;
  final bool hideSensitiveAmountsInNotifications;

  // الخصوصية والصوت وFCM (Script 05)
  final bool autoDeleteAudioAfterConfirmation;
  final bool fcmPushEnabled;

  static const AppSettings defaultSettings = AppSettings();

  AppSettings copyWith({
    int? schemaVersion,
    bool? onboardingCompleted,
    AppThemeMode? themeMode,
    CurrencyEra? preferredCurrencyEra,
    WeekStartDay? weekStartsOn,
    bool? reducedMotion,
    OnboardingDraft? onboardingDraft,
    bool? appLockEnabled,
    String? appLockPinHash,
    String? appLockSalt,
    bool? biometricsEnabled,
    int? autoLockDurationSeconds,
    bool? maskAmountsOnDashboard,
    bool? notificationsEnabled,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? budgetAlertsEnabled,
    bool? debtAlertsEnabled,
    bool? hideSensitiveAmountsInNotifications,
    bool? autoDeleteAudioAfterConfirmation,
    bool? fcmPushEnabled,
    bool clearPin = false,
  }) {
    return AppSettings(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      themeMode: themeMode ?? this.themeMode,
      preferredCurrencyEra: preferredCurrencyEra ?? this.preferredCurrencyEra,
      weekStartsOn: weekStartsOn ?? this.weekStartsOn,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      onboardingDraft: onboardingDraft ?? this.onboardingDraft,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockPinHash: clearPin ? null : (appLockPinHash ?? this.appLockPinHash),
      appLockSalt: clearPin ? null : (appLockSalt ?? this.appLockSalt),
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      autoLockDurationSeconds:
          autoLockDurationSeconds ?? this.autoLockDurationSeconds,
      maskAmountsOnDashboard:
          maskAmountsOnDashboard ?? this.maskAmountsOnDashboard,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      budgetAlertsEnabled: budgetAlertsEnabled ?? this.budgetAlertsEnabled,
      debtAlertsEnabled: debtAlertsEnabled ?? this.debtAlertsEnabled,
      hideSensitiveAmountsInNotifications:
          hideSensitiveAmountsInNotifications ??
              this.hideSensitiveAmountsInNotifications,
      autoDeleteAudioAfterConfirmation:
          autoDeleteAudioAfterConfirmation ??
              this.autoDeleteAudioAfterConfirmation,
      fcmPushEnabled: fcmPushEnabled ?? this.fcmPushEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'onboardingCompleted': onboardingCompleted,
        'themeMode': themeMode.code,
        'preferredCurrencyEra': preferredCurrencyEra.code,
        'weekStartsOn': weekStartsOn.code,
        'reducedMotion': reducedMotion,
        'onboardingDraft': onboardingDraft?.toJson(),
        'appLockEnabled': appLockEnabled,
        'appLockPinHash': appLockPinHash,
        'appLockSalt': appLockSalt,
        'biometricsEnabled': biometricsEnabled,
        'autoLockDurationSeconds': autoLockDurationSeconds,
        'maskAmountsOnDashboard': maskAmountsOnDashboard,
        'notificationsEnabled': notificationsEnabled,
        'dailyReminderEnabled': dailyReminderEnabled,
        'dailyReminderHour': dailyReminderHour,
        'dailyReminderMinute': dailyReminderMinute,
        'budgetAlertsEnabled': budgetAlertsEnabled,
        'debtAlertsEnabled': debtAlertsEnabled,
        'hideSensitiveAmountsInNotifications':
            hideSensitiveAmountsInNotifications,
        'autoDeleteAudioAfterConfirmation': autoDeleteAudioAfterConfirmation,
        'fcmPushEnabled': fcmPushEnabled,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      schemaVersion: (json['schemaVersion'] as int?) ??
          StorageVersion.currentSettingsSchemaVersion,
      onboardingCompleted: (json['onboardingCompleted'] as bool?) ?? false,
      themeMode: AppThemeMode.fromCode(json['themeMode'] as String?),
      preferredCurrencyEra:
          CurrencyEra.fromCode(json['preferredCurrencyEra'] as String?),
      weekStartsOn: WeekStartDay.fromCode(json['weekStartsOn'] as String?),
      reducedMotion: (json['reducedMotion'] as bool?) ?? false,
      onboardingDraft: json['onboardingDraft'] != null
          ? OnboardingDraft.fromJson(
              json['onboardingDraft'] as Map<String, dynamic>)
          : null,
      appLockEnabled: (json['appLockEnabled'] as bool?) ?? false,
      appLockPinHash: json['appLockPinHash'] as String?,
      appLockSalt: json['appLockSalt'] as String?,
      biometricsEnabled: (json['biometricsEnabled'] as bool?) ?? false,
      autoLockDurationSeconds:
          (json['autoLockDurationSeconds'] as int?) ?? 0,
      maskAmountsOnDashboard:
          (json['maskAmountsOnDashboard'] as bool?) ?? false,
      notificationsEnabled: (json['notificationsEnabled'] as bool?) ?? true,
      dailyReminderEnabled: (json['dailyReminderEnabled'] as bool?) ?? true,
      dailyReminderHour: (json['dailyReminderHour'] as int?) ?? 21,
      dailyReminderMinute: (json['dailyReminderMinute'] as int?) ?? 0,
      budgetAlertsEnabled: (json['budgetAlertsEnabled'] as bool?) ?? true,
      debtAlertsEnabled: (json['debtAlertsEnabled'] as bool?) ?? true,
      hideSensitiveAmountsInNotifications:
          (json['hideSensitiveAmountsInNotifications'] as bool?) ?? true,
      autoDeleteAudioAfterConfirmation:
          (json['autoDeleteAudioAfterConfirmation'] as bool?) ?? true,
      fcmPushEnabled: (json['fcmPushEnabled'] as bool?) ?? false,
    );
  }
}
