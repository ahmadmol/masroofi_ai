import 'dart:io';
import 'package:flutter/material.dart';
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
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_drafts.dart';

import '../voice_capture/voice_capture_ui_test.dart'
    show DummyTranscriptionEngine;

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
            speechTranscriptionEngineProvider.overrideWithValue(
              DummyTranscriptionEngine(),
            ),
          ],
          child: const MasroofiApp(),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 1. شاشة الرئيسية مفتوحة
      expect(find.text('مصروفي'), findsOneWidget);
      final router = ProviderScope.containerOf(
        tester.element(find.text('مصروفي')),
      ).read(appRouterProvider);

      // Dashboard shortcut and old deep links share the same branch.
      final all = find.text('عرض الكل');
      await tester.scrollUntilVisible(all.hitTestable(), 180);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.text('سجل العمليات'), findsOneWidget);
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
      await tester.tap(find.text('السجل'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('سجل العمليات'), findsOneWidget);

      // 3. الانتقال إلى تبويب التقارير
      await tester.tap(find.text('التقارير'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('التقارير المالية'), findsOneWidget);

      // العودة إلى الرئيسية ثم العودة إلى التقارير مجدداً
      await tester.tap(find.text('الرئيسية'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('مصروفي'), findsOneWidget);

      await tester.tap(find.text('التقارير'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('التقارير المالية'), findsOneWidget);

      // 4. الانتقال إلى تبويب أموالي
      await tester.tap(find.text('أموالي'));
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
      final metricAmount = find.text(amount).first;
      await tester.scrollUntilVisible(metricAmount, 140);
      expect(tester.widget<Text>(metricAmount).maxLines, isNull);
      expect(tester.widget<Text>(metricAmount).overflow, isNull);
      final list = find.byType(ListView).first;
      expect(
        tester.getBottomLeft(list).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(AppNavigationBar)).dy),
      );
      final balanceAction = find.text('مراجعة أرصدة الحسابات');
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

      router.go(RouteNames.voiceCapture);
      await tester.pumpAndSettle();
      expect(find.text('التسجيل الصوتي الذكي'), findsOneWidget);
      expect(find.text('الإضافة بالصوت تحتاج إلى تجهيز'), findsOneWidget);
      expect(find.byTooltip('تشخيص الصوت المحلي'), findsNothing);
      await tester.tap(find.byType(BackButtonIcon));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, RouteNames.dashboard);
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
