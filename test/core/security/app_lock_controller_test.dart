import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/security/app_lock_controller.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class _LoadingSettingsController extends SettingsController {
  @override
  Future<AppSettings> build() => Completer<AppSettings>().future;
}

void main() {
  group('AppLockNotifier & PIN Security Tests', () {
    late Directory tempDir;
    late AppDirectories appDirectories;
    late LocalAppSettingsRepository settingsRepo;
    late ProviderContainer container;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('masroofi_lock_test_');
      appDirectories = AppDirectories(overrideBaseDir: tempDir);
      settingsRepo = LocalAppSettingsRepository(appDirectories: appDirectories);

      container = ProviderContainer(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(settingsRepo),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('الحالة الابتدائية تكون غير مقفلة وغير مهيأة للـ PIN عند عدم وجود إعدادات', () async {
      // ننتظر تحميل الإعدادات
      await container.read(settingsControllerProvider.future);

      final state = container.read(appLockControllerProvider);
      expect(state.isPinConfigured, isFalse);
      expect(state.isLocked, isFalse);
      expect(state.failedAttempts, equals(0));
      expect(state.isRateLimited, isFalse);
    });

    test('تعيين رمز PIN جديد يحفظ الملح والهاش ويضبط الحالة على مهيأة وغير مقفلة فورياً', () async {
      await container.read(settingsControllerProvider.future);

      final notifier = container.read(appLockControllerProvider.notifier);
      await notifier.setPin('1234');

      final state = container.read(appLockControllerProvider);
      expect(state.isPinConfigured, isTrue);
      expect(state.isLocked, isFalse);

      final settings = await settingsRepo.loadSettings();
      expect(settings.appLockEnabled, isTrue);
      expect(settings.appLockPinHash, isNotNull);
      expect(settings.appLockSalt, isNotNull);
    });

    test('رفض تعيين رمز PIN أقل من 4 أرقام برمي ArgumentError', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(appLockControllerProvider.notifier);

      expect(() => notifier.setPin('12'), throwsArgumentError);
    });

    test('القفل وإعادة الفتح بالرمز الصحيح تنجح وتصفر المحاولات الفاشلة', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(appLockControllerProvider.notifier);
      await notifier.setPin('5678');

      // قفل التطبيق
      notifier.lock();
      expect(container.read(appLockControllerProvider).isLocked, isTrue);

      // محاولة فتح برمز خاطئ
      final failResult = notifier.unlock('0000');
      expect(failResult, isFalse);
      expect(container.read(appLockControllerProvider).isLocked, isTrue);
      expect(container.read(appLockControllerProvider).failedAttempts, equals(1));

      // فتح بالرمز الصحيح
      final successResult = notifier.unlock('5678');
      expect(successResult, isTrue);
      expect(container.read(appLockControllerProvider).isLocked, isFalse);
      expect(container.read(appLockControllerProvider).failedAttempts, equals(0));
    });

    test('تجاوز 5 محاولات خاطئة يفعّل القفل الزمني (Rate Limiting Lockout)', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(appLockControllerProvider.notifier);
      await notifier.setPin('9876');

      notifier.lock();

      // 4 محاولات خاطئة
      for (var i = 0; i < 4; i++) {
        expect(notifier.unlock('0000'), isFalse);
        expect(container.read(appLockControllerProvider).isRateLimited, isFalse);
      }

      // المحاولة الخامسة
      expect(notifier.unlock('0000'), isFalse);
      final stateAfter5 = container.read(appLockControllerProvider);
      expect(stateAfter5.failedAttempts, equals(5));
      expect(stateAfter5.isRateLimited, isTrue);
      expect(stateAfter5.remainingLockSeconds, greaterThan(0));

      // أثناء فترة القفل الزمني، الرمز الصحيح نفسه يُرفض لحماية التطبيق من الهجوم
      expect(notifier.unlock('9876'), isFalse);
    });

    test('مبدأ Fail-Closed: عدم فتح قفل التطبيق تلقائياً إذا فشلت قراءة بيانات PIN أو كانت null', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(appLockControllerProvider.notifier);
      await notifier.setPin('1234');
      notifier.lock();

      expect(container.read(appLockControllerProvider).isLocked, isTrue);

      // إنشاء حاوية مع مزود إعدادات غير محمل (AsyncLoading/null)
      final isolatedContainer = ProviderContainer(
        overrides: [
          settingsControllerProvider.overrideWith(() => _LoadingSettingsController()),
        ],
      );
      addTearDown(isolatedContainer.dispose);

      final isolatedNotifier = isolatedContainer.read(appLockControllerProvider.notifier);
      // ضبط الحالة يدوياً كمقفلة ومعينة
      isolatedNotifier.state = const AppLockState(isLocked: true, isPinConfigured: true);

      // محاولة الفتح أثناء عدم توفر بيانات الـ PIN
      final result = isolatedNotifier.unlock('1234');

      // يجب أن يرفض الفتح ويبقى مقفلاً
      expect(result, isFalse);
      expect(isolatedContainer.read(appLockControllerProvider).isLocked, isTrue);
    });

    test('إلغاء رمز PIN يزيل القفل ويعيد الإعدادات إلى الوضع غير المفعل', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(appLockControllerProvider.notifier);
      await notifier.setPin('1111');

      await notifier.removePin();
      final state = container.read(appLockControllerProvider);
      expect(state.isPinConfigured, isFalse);
      expect(state.isLocked, isFalse);

      final settings = await settingsRepo.loadSettings();
      expect(settings.appLockEnabled, isFalse);
      expect(settings.appLockPinHash, isNull);
      expect(settings.appLockSalt, isNull);
    });
  });
}
