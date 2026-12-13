import 'package:masroofi_ai/features/voice_capture/presentation/voice_drafts.dart';
import 'dart:io';
import '../../helpers/fake_voice.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/app/masroofi_app.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/notifications/push_notification_adapter.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/local_event_store_provider.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class _FakeSettingsRepository implements AppSettingsRepository {
  AppSettings _settings = const AppSettings(
    onboardingCompleted: false,
    onboardingDraft: OnboardingDraft(monthlyBudgetNewQirsh: 40450),
  );

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }
}

class _TestLedgerNotifier extends LedgerNotifier {
  @override
  Future<LedgerReadModel> build() async {
    return LedgerReadModel(
      accounts: {
        'acc_cash': FinancialAccount(
          id: 'acc_cash',
          name: 'نقدي',
          type: AccountType.cash,
          openingBalanceQirsh: null,
          createdAtUtc: DateTime.now().toUtc(),
          isPrimary: true,
        ),
      },
      transactions: {},
      categories: {},
      templates: {},
      primaryAccountId: 'acc_cash',
    );
  }
}

void main() {
  test(
    'cash account is initialized after onboarding with the entered balance',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'onboarding_cash_',
      );
      final store = LocalEventStore(directory);
      final container = ProviderContainer(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(
            _FakeSettingsRepository(),
          ),
          localEventStoreProvider.overrideWithValue(store),
          firebasePushNotificationAdapterProvider.overrideWith((ref) {
            final adapter = FirebasePushNotificationAdapter(
              isConfigured: false,
            );
            ref.onDispose(adapter.dispose);
            return adapter;
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await store.dispose();
        await directory.delete(recursive: true);
      });

      await container.read(settingsControllerProvider.future);
      final before = await container.read(ledgerReadModelProvider.future);
      expect(before.accounts, isEmpty);
      expect(await store.readAll(), isEmpty);

      await container
          .read(settingsControllerProvider.notifier)
          .completeOnboarding(
            preferredCurrencyEra: CurrencyEra.newEra,
            openingBalanceNewQirsh: 20055,
          );
      final after = await container.read(ledgerReadModelProvider.future);
      const cashId = EventSourcedAccountsRepository.defaultCashAccountId;
      expect(after.primaryAccountId, cashId);
      expect(after.accounts[cashId]!.openingBalanceQirsh, 20055);
      expect(after.budgets, isEmpty);
      expect(await store.readAll(), hasLength(1));
    },
  );

  testWidgets('تدفق التهيئة (Onboarding) والانتقال للرئيسية دون بيانات وهمية', (
    tester,
  ) async {
    late Directory tempDir;
    late AppDirectories appDirs;
    late LocalEventStore fakeStore;

    await tester.runAsync(() async {
      tempDir = Directory.systemTemp.createTempSync('ui_test_onboarding_');
      appDirs = AppDirectories(overrideBaseDir: tempDir);
      final eventLogDir = await appDirs.getEventLogDir();
      fakeStore = LocalEventStore(eventLogDir);
      await fakeStore.init();
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        await fakeStore.dispose();
      });
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final repository = _FakeSettingsRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceDraftDirectoryProvider.overrideWithValue(Future.value(tempDir)),
          audioRecorderServiceProvider.overrideWithValue(
            FakeAudioRecorderService(),
          ),
          appDirectoriesProvider.overrideWithValue(appDirs),
          appSettingsRepositoryProvider.overrideWithValue(repository),
          localEventStoreProvider.overrideWithValue(fakeStore),
          ledgerReadModelProvider.overrideWith(() => _TestLedgerNotifier()),
        ],
        child: const MasroofiApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pump(const Duration(milliseconds: 500));
    // 1. التحقق من ظهور الخطوة الأولى: شاشة الترحيب
    expect(find.text('خلّي مصروفك واضح'), findsOneWidget);
    expect(find.text('ابدأ الإعداد'), findsOneWidget);

    // النقر على ابدأ الإعداد
    await tester.ensureVisible(find.text('ابدأ الإعداد'));
    await tester.pump();
    await tester.tap(find.text('ابدأ الإعداد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 2. التحقق من ظهور الخطوة الثانية: اختيار العملة
    expect(find.text('الليرة السورية الجديدة'), findsOneWidget);
    expect(find.text('الليرة السورية القديمة'), findsNothing);

    // النقر على المتابعة
    await tester.ensureVisible(find.text('متابعة'));
    await tester.pump();
    await tester.tap(find.text('متابعة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 3. التحقق من ظهور الخطوة الثالثة: الإعداد المالي الاختياري
    expect(find.text('إعدادك المالي المبدئي (اختياري)'), findsOneWidget);
    expect(find.text('تخطي حالياً والدخول للرئيسية'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.text('يمكنك تحديد ميزانيات لكل تصنيف من أموالي ← الميزانيات.'),
      findsOneWidget,
    );

    // النقر على تخطي والدخول للرئيسية
    await tester.ensureVisible(find.text('تخطي حالياً والدخول للرئيسية'));
    await tester.pump();
    await tester.tap(find.text('تخطي حالياً والدخول للرئيسية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.pump(const Duration(milliseconds: 600));
    // 4. التحقق من الوصول للرئيسية بنجاح
    expect(find.text('سجّل بصوتك'), findsNothing);
    expect(repository._settings.onboardingCompleted, isTrue);
    expect(
      repository._settings.onboardingDraft!.openingBalanceNewQirsh,
      isNull,
    );
    expect(repository._settings.onboardingDraft!.monthlyBudgetNewQirsh, 40450);
    expect(find.text('صافي الأموال'), findsNothing);
    expect(find.text('بجملة'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('مصروف اليوم'), 180);
    expect(find.text('مصروف اليوم'), findsOneWidget);
    expect(find.text('دخل الشهر'), findsOneWidget);
    expect(find.text('مصروف الشهر'), findsOneWidget);

    // 5. ضغط مطوّل على زر الصوت المركزي ← بطاقة الكتابة الزجاجية
    await tester.longPress(find.bySemanticsLabel('تسجيل صوتي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('اكتب كما تتكلم'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'دفعت تكسي 20000');
    await tester.pump();
    await tester.tap(find.text('حلّل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('راجع العملية'), findsOneWidget);
    expect(find.text('تأكيد وحفظ'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق').first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
