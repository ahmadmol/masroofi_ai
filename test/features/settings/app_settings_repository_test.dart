import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/core/storage/storage_version.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';

void main() {
  late Directory tempDir;
  late AppDirectories appDirectories;
  late LocalAppSettingsRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('masroofi_settings_test_');
    appDirectories = AppDirectories(overrideBaseDir: tempDir);
    repository = LocalAppSettingsRepository(appDirectories: appDirectories);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AppSettingsRepository — إعدادات التطبيق والتخزين المحلي', () {
    test(
      'تحميل الإعدادات عند عدم وجود ملف يعيد القيم الافتراضية الآمنة',
      () async {
        final settings = await repository.loadSettings();

        expect(settings.onboardingCompleted, isFalse);
        expect(settings.themeMode, equals(AppThemeMode.dark));
        expect(settings.preferredCurrencyEra, equals(CurrencyEra.newEra));
        expect(settings.weekStartsOn, equals(WeekStartDay.saturday));
        expect(settings.reducedMotion, isFalse);
        expect(settings.onboardingDraft, isNull);
      },
    );

    test('حفظ الإعدادات واسترجاعها بدقة من مثيل جديد للمستودع', () async {
      const customSettings = AppSettings(
        onboardingCompleted: true,
        themeMode: AppThemeMode.dark,
        preferredCurrencyEra: CurrencyEra.oldEra,
        weekStartsOn: WeekStartDay.sunday,
        reducedMotion: true,
        onboardingDraft: OnboardingDraft(
          openingBalanceNewQirsh: 5000000,
          monthlyBudgetNewQirsh: 20000000,
        ),
      );

      await repository.saveSettings(customSettings);

      // مثيل جديد تماماً للمستودع
      final newRepository = LocalAppSettingsRepository(
        appDirectories: appDirectories,
      );
      final loaded = await newRepository.loadSettings();

      expect(loaded.onboardingCompleted, isTrue);
      expect(loaded.themeMode, equals(AppThemeMode.dark));
      expect(loaded.preferredCurrencyEra, equals(CurrencyEra.oldEra));
      expect(loaded.weekStartsOn, equals(WeekStartDay.sunday));
      expect(loaded.reducedMotion, isTrue);
      expect(loaded.onboardingDraft?.openingBalanceNewQirsh, equals(5000000));
      expect(loaded.onboardingDraft?.monthlyBudgetNewQirsh, equals(20000000));
    });

    test(
      'رفض إصدار مخطط أعلى ورمي UnsupportedSchemaVersionFailure دون مسح الملف',
      () async {
        final baseDir = await appDirectories.getBaseStorageDir();
        final settingsFile = File('${baseDir.path}/settings.json');
        await settingsFile.writeAsString(
          '{"schemaVersion": ${StorageVersion.currentSettingsSchemaVersion + 1}, "onboardingCompleted": true}',
        );

        expect(
          () => repository.loadSettings(),
          throwsA(isA<UnsupportedSchemaVersionFailure>()),
        );

        // التأكد من أن الملف لم يُحذف أو يُصفّر
        expect(await settingsFile.exists(), isTrue);
      },
    );

    test(
      'ملف إعدادات فارغ لا يعامل كأول تشغيل ويرمي CorruptDataFailure عند انعدام النسخة الاحتياطية (Regression Test)',
      () async {
        final baseDir = await appDirectories.getBaseStorageDir();
        final settingsFile = File('${baseDir.path}/settings.json');
        await settingsFile.writeAsString('   ');

        expect(
          () => repository.loadSettings(),
          throwsA(isA<CorruptDataFailure>()),
        );
      },
    );

    test(
      'استعادة الإعدادات بنجاح من النسخة الاحتياطية عند تفريغ أو تلف الملف الأساسي (Regression Test)',
      () async {
        // 1. حفظ إعدادات معينة
        const initialSettings = AppSettings(
          onboardingCompleted: true,
          themeMode: AppThemeMode.dark,
          preferredCurrencyEra: CurrencyEra.newEra,
        );
        await repository.saveSettings(initialSettings);

        // 2. تحديث الإعدادات لإنشاء .bak
        const updatedSettings = AppSettings(
          onboardingCompleted: true,
          themeMode: AppThemeMode.light,
          preferredCurrencyEra: CurrencyEra.oldEra,
        );
        await repository.saveSettings(updatedSettings);

        // 3. إفراغ الملف الأساسي
        final baseDir = await appDirectories.getBaseStorageDir();
        final settingsFile = File('${baseDir.path}/settings.json');
        await settingsFile.writeAsString('');

        // 4. تحميل الإعدادات -> يجب أن يستعيد من .bak (initialSettings) بأمان ولا يعود لأول تشغيل
        final loaded = await repository.loadSettings();
        expect(loaded.onboardingCompleted, isTrue);
        expect(loaded.themeMode, equals(AppThemeMode.dark));
      },
    );

    test(
      'حفظ واسترجاع إعدادات الأمان والإشعارات المضافة في Script 05 مع التوافقية العكسية',
      () async {
        const script05Settings = AppSettings(
          onboardingCompleted: true,
          appLockEnabled: true,
          appLockPinHash: 'dummy_hash',
          appLockSalt: 'dummy_salt',
          biometricsEnabled: true,
          autoLockDurationSeconds: 60,
          maskAmountsOnDashboard: true,
          notificationsEnabled: true,
          dailyReminderEnabled: true,
          dailyReminderHour: 20,
          dailyReminderMinute: 30,
          budgetAlertsEnabled: true,
          debtAlertsEnabled: true,
          hideSensitiveAmountsInNotifications: true,
          autoDeleteAudioAfterConfirmation: true,
          fcmPushEnabled: true,
        );

        await repository.saveSettings(script05Settings);

        final loaded = await repository.loadSettings();
        expect(loaded.appLockEnabled, isTrue);
        expect(loaded.appLockPinHash, equals('dummy_hash'));
        expect(loaded.appLockSalt, equals('dummy_salt'));
        expect(loaded.biometricsEnabled, isTrue);
        expect(loaded.autoLockDurationSeconds, equals(60));
        expect(loaded.maskAmountsOnDashboard, isTrue);
        expect(loaded.notificationsEnabled, isTrue);
        expect(loaded.dailyReminderEnabled, isTrue);
        expect(loaded.dailyReminderHour, equals(20));
        expect(loaded.dailyReminderMinute, equals(30));
        expect(loaded.budgetAlertsEnabled, isTrue);
        expect(loaded.debtAlertsEnabled, isTrue);
        expect(loaded.hideSensitiveAmountsInNotifications, isTrue);
        expect(loaded.autoDeleteAudioAfterConfirmation, isTrue);
        expect(loaded.fcmPushEnabled, isTrue);
      },
    );

    test(
      'قراءة ملف إعدادات قديم من مرحلة Script 01 لا يحتوي على مفاتيح Script 05 يعين القيم الافتراضية بأمان',
      () async {
        final baseDir = await appDirectories.getBaseStorageDir();
        final settingsFile = File('${baseDir.path}/settings.json');
        // ملف قديم لا يحتوي على أي من حقول الأمان والإشعارات
        await settingsFile.writeAsString(
          '{"schemaVersion": 1, "onboardingCompleted": true, "themeMode": "system", "preferredCurrencyEra": "new"}',
        );

        final loaded = await repository.loadSettings();
        expect(loaded.onboardingCompleted, isTrue);
        expect(loaded.appLockEnabled, isFalse);
        expect(loaded.appLockPinHash, isNull);
        expect(loaded.maskAmountsOnDashboard, isFalse);
        expect(loaded.notificationsEnabled, isTrue);
        expect(loaded.budgetAlertsEnabled, isTrue);
        expect(loaded.fcmPushEnabled, isFalse);
      },
    );
  });
}
