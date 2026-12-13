import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:masroofi_ai/app/masroofi_app.dart';
import 'package:masroofi_ai/app/router/app_router.dart';
import 'package:masroofi_ai/app/router/route_names.dart';
import 'package:masroofi_ai/core/design_system/components/app_buttons.dart';
import 'package:masroofi_ai/core/design_system/components/amount_text.dart';
import 'package:masroofi_ai/core/design_system/components/app_navigation_bar.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/local_event_store_provider.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/transactions/presentation/transaction_editor_screen.dart';
import 'package:masroofi_ai/features/transactions/presentation/transactions_screen.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_drafts.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_providers.dart';

import '../../helpers/fake_voice.dart';

class _FakeSettingsRepository implements AppSettingsRepository {
  AppSettings _settings = const AppSettings(onboardingCompleted: true);

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }
}

class _TestLedgerNotifier extends LedgerNotifier {
  _TestLedgerNotifier({this.days = 1});

  final int days;

  @override
  Future<LedgerReadModel> build() async {
    final now = DateTime.now().toUtc();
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
      transactions: {
        for (var day = 0; day < days; day++)
          'tx_${day + 1}': FinancialTransaction(
            id: 'tx_${day + 1}',
            revision: 1,
            type: TransactionType.expense,
            amountNewSypQirsh: 20380009,
            enteredCurrencyEra: CurrencyEra.oldEra,
            spokenOrEnteredAmount: 'عشرين مليون وتلاتمية ألف وتسعين قديمة',
            accountId: 'acc_cash',
            categoryId: 'food',
            occurredAtUtc: now.subtract(Duration(days: day)),
            createdAtUtc: now,
          ),
      },
      categories: {
        'food': const Category(
          id: 'food',
          name: 'طعام وغذاء',
          iconKey: 'restaurant',
          colorToken: 'orange',
          kind: CategoryKind.expense,
        ),
      },
      templates: {},
      primaryAccountId: 'acc_cash',
    );
  }
}

void main() {
  testWidgets('the history mounts only visible groups for a year of data', (
    tester,
  ) async {
    final drafts = Directory.systemTemp.createTempSync('history_widget_');
    addTearDown(() => drafts.deleteSync(recursive: true));
    await initializeDateFormatting('ar_SY');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(
            _FakeSettingsRepository(),
          ),
          ledgerReadModelProvider.overrideWith(
            () => _TestLedgerNotifier(days: 365),
          ),
          voiceDraftDirectoryProvider.overrideWithValue(Future.value(drafts)),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TransactionsScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final context = tester.element(find.byType(TransactionsScreen));
      await ProviderScope.containerOf(context).read(voiceDraftsProvider.future);
    });
    await tester.pumpAndSettle();
    final rows = find.byType(AmountText);
    expect(rows.evaluate().length, inInclusiveRange(1, 15));
    await tester.fling(find.byType(ListView).last, const Offset(0, -500), 1800);
    await tester.pumpAndSettle();
    expect(rows.evaluate().length, inInclusiveRange(1, 15));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'اختبار التبويبات الأربعة وعدم حدوث Overflow مع تكبير الخط والشاشات الصغيرة',
    (tester) async {
      late Directory tempDir;
      late AppDirectories appDirs;
      late LocalEventStore fakeStore;

      await tester.runAsync(() async {
        tempDir = Directory.systemTemp.createTempSync('ui_test_store_');
        appDirs = AppDirectories(overrideBaseDir: tempDir);
        final eventLogDir = await appDirs.getEventLogDir();
        fakeStore = LocalEventStore(eventLogDir);
        await fakeStore.init();
      });

      // محاكاة شاشة موبايل صغيرة مع تكبير الخط 1.2x
      tester.view.physicalSize = const Size(360 * 2.5, 640 * 2.5);
      tester.view.devicePixelRatio = 2.5;
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;

      addTearDown(() async {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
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
            appDirectoriesProvider.overrideWithValue(appDirs),
            appSettingsRepositoryProvider.overrideWithValue(repository),
            localEventStoreProvider.overrideWithValue(fakeStore),
            ledgerReadModelProvider.overrideWith(() => _TestLedgerNotifier()),
            voiceDraftDirectoryProvider.overrideWithValue(
              Future.value(tempDir),
            ),
            audioRecorderServiceProvider.overrideWithValue(
              FakeAudioRecorderService(),
            ),
          ],
          child: const MasroofiApp(),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 1. شاشة الرئيسية مفتوحة
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('سجّل بصوتك'), findsOneWidget);
      final router = ProviderScope.containerOf(
        tester.element(find.byType(AppNavigationBar)),
      ).read(appRouterProvider);

      const fingerprint = MethodChannel('masroofi/fingerprint');
      final messenger = tester.binding.defaultBinaryMessenger;
      var attempts = 0;
      messenger.setMockMethodCallHandler(fingerprint, (call) async {
        expect(call.method, 'authenticate');
        return ++attempts == 1 ? 'cancelled' : 'verified';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(fingerprint, null));
      final settings = ProviderScope.containerOf(
        tester.element(find.byType(AppNavigationBar)),
      ).read(settingsControllerProvider.notifier);
      await settings.updateMaskAmountsOnDashboard(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('إظهار المبالغ').first);
      await tester.pumpAndSettle();
      expect(repository._settings.maskAmountsOnDashboard, isTrue);
      await tester.tap(find.byTooltip('إظهار المبالغ').first);
      await tester.pumpAndSettle();
      expect(repository._settings.maskAmountsOnDashboard, isFalse);

      // Dashboard shortcut and old deep links share the same branch.
      final all = find.text('السجل الكامل');
      await tester.scrollUntilVisible(all.hitTestable(), 180);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-title')), findsOneWidget);
      expect(router.state.uri.path, RouteNames.transactions);
      expect(
        tester
            .widget<AppNavigationBar>(find.byType(AppNavigationBar))
            .currentIndex,
        1,
      );

      router.go('${RouteNames.legacyRecords}?source=legacy');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, RouteNames.transactions);
      expect(router.state.uri.queryParameters['source'], 'legacy');

      await tester.tap(find.text('الرئيسية'));
      await tester.pumpAndSettle();

      // 2. الانتقال إلى تبويب السجل
      await tester.tap(find.bySemanticsLabel('السجل').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('history-title')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('history-add')));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionEditorScreen), findsOneWidget);
      expect(find.byType(AppNavigationBar), findsNothing);
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(find.byType(AppNavigationBar), findsOneWidget);

      // 3. الانتقال إلى تبويب التقارير
      await tester.tap(find.text('التقارير'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('التقارير المالية'), findsOneWidget);

      // العودة إلى الرئيسية ثم العودة إلى التقارير مجدداً
      await tester.tap(find.text('الرئيسية'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(router.state.uri.path, RouteNames.dashboard);

      await tester.tap(find.text('التقارير'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('التقارير المالية'), findsOneWidget);

      // 4. الانتقال إلى تبويب أموالي
      await tester.tap(find.bySemanticsLabel('أموالي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('أموالي والحسابات'), findsOneWidget);

      await tester.tap(find.text('الرئيسية'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
      await tester.pumpAndSettle();
      final amount = MoneyFormatter.format(
        amount: const MoneyAmount.fromQirsh(20380009),
        era: CurrencyEra.newEra,
        abbreviateCurrency: true,
      );
      final metricAmount = find.textContaining(amount.split(' ').first).first;
      await tester.scrollUntilVisible(metricAmount, 140);
      final list = find.byType(ListView).first;
      final balanceAction = find.text('مراجعة الحسابات');
      await tester.drag(list, const Offset(0, 1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(balanceAction);
      await tester.tap(balanceAction);
      await tester.pumpAndSettle();
      expect(find.text('أموالي والحسابات'), findsOneWidget);
      {
        final exception = tester.takeException();
        expect(exception, isNull, reason: exception.toString());
      }
      router.go(RouteNames.settings);
      await tester.pumpAndSettle();
      expect(find.text('الإعدادات والخصوصية'), findsOneWidget);

      // المسار القديم يفتح البطاقة الصوتية العائمة فوق الرئيسية.
      router.go(RouteNames.voiceCapture);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 300));
      expect(router.state.uri.path, RouteNames.dashboard);
      // لا مفتاح ولا محرك تعرف في الاختبار ← رسالة واضحة مع بدائل.
      expect(find.text('لم يكتمل'), findsOneWidget);
      expect(find.text('اكتبها'), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق').first);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      // Exercise add and edit with the same isolated ledger.
      final model = await _TestLedgerNotifier().build();
      final original = model.transactions['tx_1']!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ledgerReadModelProvider.overrideWith(_TestLedgerNotifier.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TransactionEditorScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final input = find.widgetWithText(TextField, 'المبلغ بالليرة الجديدة');
      final save = find.widgetWithText(AppButton, 'تأكيد وحفظ الحركة');
      for (final invalid in [
        '',
        '٠٫٠٠',
        '-3',
        '1.234',
        '553402322211286549',
        '2000 ق',
      ]) {
        await tester.enterText(input, invalid);
        await tester.pumpAndSettle();
        await tester.ensureVisible(save);
        expect(
          tester.widget<AppButton>(save).onPressed,
          isNull,
          reason: invalid,
        );
        await tester.ensureVisible(input);
      }
      await tester.enterText(input, '٠٫٠١');
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      expect(tester.widget<AppButton>(save).onPressed, isNotNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ledgerReadModelProvider.overrideWith(_TestLedgerNotifier.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TransactionEditorScreen(
                key: const ValueKey('edit-existing'),
                initialTransaction: original,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, '203800.09');
      final amend = find.widgetWithText(AppButton, 'حفظ التعديلات');
      await tester.ensureVisible(amend);
      expect(tester.widget<AppButton>(amend).onPressed, isNotNull);
      {
        final exception = tester.takeException();
        expect(exception, isNull, reason: exception.toString());
      }
    },
  );
}
