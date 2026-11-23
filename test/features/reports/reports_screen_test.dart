import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/debts/domain/financial_debt.dart';
import 'package:masroofi_ai/features/reports/presentation/reports_screen.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

class _MockSettingsNotifier extends SettingsController {
  _MockSettingsNotifier({
    this.era = CurrencyEra.newEra,
    this.weekStartsOn = WeekStartDay.saturday,
  });
  final CurrencyEra era;
  final WeekStartDay weekStartsOn;

  @override
  Future<AppSettings> build() async {
    return AppSettings(
      onboardingCompleted: true,
      preferredCurrencyEra: era,
      weekStartsOn: weekStartsOn,
    );
  }
}

class _MockLedgerNotifier extends LedgerNotifier {
  _MockLedgerNotifier(this._model);
  final LedgerReadModel _model;

  @override
  Future<LedgerReadModel> build() async {
    return _model;
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar', null);
  });

  group('ReportsScreen Tests', () {
    for (final brightness in Brightness.values) {
      testWidgets(
        'selected period drives qirsh totals and categories in $brightness',
        (tester) async {
          final now = DateTime(2026, 11, 18, 12);
          final model = LedgerReadModel(
            accounts: {},
            categories: {},
            transactions: {
              for (final (id, day, qirsh) in [
                ('today', now, 10001),
                ('monday', DateTime(2026, 11, 16), 20002),
                ('saturday', DateTime(2026, 11, 14), 40004),
                ('october', DateTime(2026, 10, 2), 80008),
              ])
                id: FinancialTransaction(
                  id: id,
                  revision: 1,
                  type: TransactionType.expense,
                  amountNewSypQirsh: qirsh,
                  accountId: 'cash',
                  occurredAtUtc: day.toUtc(),
                  createdAtUtc: day.toUtc(),
                ),
            },
            templates: {},
            primaryAccountId: null,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ledgerReadModelProvider.overrideWith(
                  () => _MockLedgerNotifier(model),
                ),
                settingsControllerProvider.overrideWith(
                  () =>
                      _MockSettingsNotifier(weekStartsOn: WeekStartDay.monday),
                ),
              ],
              child: MaterialApp(
                theme: ThemeData(brightness: brightness),
                home: Directionality(
                  textDirection: TextDirection.rtl,
                  child: ReportsScreen(now: () => now),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final (period, qirsh) in [
            (ReportPeriod.month, 70007),
            (ReportPeriod.today, 10001),
            (ReportPeriod.week, 30003),
            (ReportPeriod.year, 150015),
          ]) {
            await tester.tap(find.text(period.label));
            await tester.pumpAndSettle();
            expect(find.text('ملخص ${period.label}'), findsOneWidget);
            final expense = MoneyFormatter.format(
              amount: MoneyAmount.fromQirsh(qirsh),
              era: CurrencyEra.newEra,
              abbreviateCurrency: true,
            );
            expect(find.text(expense), findsNWidgets(2));
            expect(find.text('100.0%'), findsOneWidget);
            expect(find.text('تقرير اليوم'), findsNothing);
            expect(find.textContaining('تقرير الشهر الحالي'), findsNothing);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('1. فتح شاشة التقارير عند عدم وجود حركات (دفتر فارغ)', (
      tester,
    ) async {
      final now = DateTime.now().toUtc();
      final model = LedgerReadModel(
        accounts: {
          'cash': FinancialAccount(
            id: 'cash',
            name: 'نقدي',
            type: AccountType.cash,
            openingBalanceQirsh: 0,
            createdAtUtc: now,
            isPrimary: true,
          ),
        },
        categories: {},
        transactions: {},
        templates: {},
        primaryAccountId: 'cash',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsControllerProvider.overrideWith(_MockSettingsNotifier.new),
            ledgerReadModelProvider.overrideWith(
              () => _MockLedgerNotifier(model),
            ),
          ],
          child: const MaterialApp(home: ReportsScreen()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('التقارير المالية'), findsOneWidget);
      expect(find.text('ملخص هذا الشهر'), findsOneWidget);
      expect(
        find.text('لا توجد مصاريف مسجلة لهذه الفترة حتى الآن.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. التقارير عند وجود مصاريف ودخل وتحويلات وتصنيفات متعددة', (
      tester,
    ) async {
      final now = DateTime.now().toUtc();
      final model = LedgerReadModel(
        accounts: {
          'cash': FinancialAccount(
            id: 'cash',
            name: 'نقدي',
            type: AccountType.cash,
            openingBalanceQirsh: 500000,
            createdAtUtc: now,
            isPrimary: true,
          ),
          'bank': FinancialAccount(
            id: 'bank',
            name: 'حساب بنكي',
            type: AccountType.wallet,
            openingBalanceQirsh: 1000000,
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
          'salary': const Category(
            id: 'salary',
            name: 'راتب شهري',
            iconKey: 'payments',
            colorToken: 'green',
            kind: CategoryKind.income,
          ),
        },
        transactions: {
          'tx_exp_1': FinancialTransaction(
            id: 'tx_exp_1',
            revision: 1,
            type: TransactionType.expense,
            amountNewSypQirsh: 20000,
            accountId: 'cash',
            categoryId: 'food',
            occurredAtUtc: now,
            createdAtUtc: now,
          ),
          'tx_inc_1': FinancialTransaction(
            id: 'tx_inc_1',
            revision: 1,
            type: TransactionType.income,
            amountNewSypQirsh: 300000,
            accountId: 'bank',
            categoryId: 'salary',
            occurredAtUtc: now,
            createdAtUtc: now,
          ),
          'tx_tr_1': FinancialTransaction(
            id: 'tx_tr_1',
            revision: 1,
            type: TransactionType.transfer,
            amountNewSypQirsh: 50000,
            accountId: 'bank',
            toAccountId: 'cash',
            occurredAtUtc: now,
            createdAtUtc: now,
          ),
        },
        templates: {},
        primaryAccountId: 'cash',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsControllerProvider.overrideWith(_MockSettingsNotifier.new),
            ledgerReadModelProvider.overrideWith(
              () => _MockLedgerNotifier(model),
            ),
          ],
          child: const MaterialApp(home: ReportsScreen()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('التقارير المالية'), findsOneWidget);
      expect(find.text('طعام وغذاء'), findsOneWidget);
      expect(find.text('100.0%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '3. عزل الديون والسلف عن الدخل والمصروف مع عرضها في الموقف المالي',
      (tester) async {
        final now = DateTime.now().toUtc();
        final model = LedgerReadModel(
          accounts: {
            'cash': FinancialAccount(
              id: 'cash',
              name: 'نقدي',
              type: AccountType.cash,
              openingBalanceQirsh: 200000,
              createdAtUtc: now,
              isPrimary: true,
            ),
          },
          categories: {},
          transactions: {},
          debts: {
            'debt_lend': FinancialDebt(
              id: 'debt_lend',
              revision: 1,
              contactName: 'أحمد',
              type: DebtType.lend,
              amountNewSypQirsh: 50000,
              settledAmountNewSypQirsh: 10000,
              occurredAtUtc: now,
              createdAtUtc: now,
              status: DebtStatus.partiallySettled,
            ),
            'debt_borrow': FinancialDebt(
              id: 'debt_borrow',
              revision: 1,
              contactName: 'سعيد',
              type: DebtType.borrow,
              amountNewSypQirsh: 30000,
              settledAmountNewSypQirsh: 0,
              occurredAtUtc: now,
              createdAtUtc: now,
              status: DebtStatus.open,
            ),
          },
          templates: {},
          primaryAccountId: 'cash',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsControllerProvider.overrideWith(
                _MockSettingsNotifier.new,
              ),
              ledgerReadModelProvider.overrideWith(
                () => _MockLedgerNotifier(model),
              ),
            ],
            child: const MaterialApp(home: ReportsScreen()),
          ),
        );

        await tester.pumpAndSettle();

        // الديون لا تظهر كمصاريف أو دخل عادي
        expect(
          model.getExpensesInWindowQirsh(
            now.subtract(const Duration(days: 1)),
            now.add(const Duration(days: 1)),
          ),
          0,
        );
        expect(
          model.getIncomeInWindowQirsh(
            now.subtract(const Duration(days: 1)),
            now.add(const Duration(days: 1)),
          ),
          0,
        );

        // تظهر في بطاقة الموقف المالي بعد التمرير
        await tester.scrollUntilVisible(
          find.text('الموقف المالي وصافي الثروة'),
          200,
        );
        expect(find.text('الموقف المالي وصافي الثروة'), findsOneWidget);
        expect(find.text('أموال لنا عند الآخرين (ذمم مدينة)'), findsOneWidget);
        expect(find.text('ديون علينا للآخرين (ذمم دائنة)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '4. التعامل الآمن مع الأرصدة الافتتاحية غير المحددة والتصنيفات المحذوفة',
      (tester) async {
        final now = DateTime.now().toUtc();
        final model = LedgerReadModel(
          accounts: {
            'unknown_acc': FinancialAccount(
              id: 'unknown_acc',
              name: 'حساب مجهول الرصيد',
              type: AccountType.cash,
              openingBalanceQirsh: null, // غير محدد
              createdAtUtc: now,
              isPrimary: true,
            ),
          },
          categories: {
            // لا توجد تصنيفات مسجلة لهذا الـ ID المحذوف
          },
          transactions: {
            'tx_orphan_cat': FinancialTransaction(
              id: 'tx_orphan_cat',
              revision: 1,
              type: TransactionType.expense,
              amountNewSypQirsh: 12000,
              accountId: 'unknown_acc',
              categoryId: 'deleted_cat_123',
              occurredAtUtc: now,
              createdAtUtc: now,
            ),
          },
          templates: {},
          primaryAccountId: 'unknown_acc',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsControllerProvider.overrideWith(
                _MockSettingsNotifier.new,
              ),
              ledgerReadModelProvider.overrideWith(
                () => _MockLedgerNotifier(model),
              ),
            ],
            child: const MaterialApp(home: ReportsScreen()),
          ),
        );

        await tester.pumpAndSettle();

        // يظهر 'غير محدد بدقة' في بطاقة الموقف المالي بعد التمرير
        await tester.scrollUntilVisible(
          find.text('غير محدد بدقة'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('غير محدد بدقة'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '5. التبديل بين الفترات الزمنية (اليوم / هذا الأسبوع / هذا الشهر / هذا العام)',
      (tester) async {
        final now = DateTime.now().toUtc();
        final model = LedgerReadModel(
          accounts: {
            'cash': FinancialAccount(
              id: 'cash',
              name: 'نقدي',
              type: AccountType.cash,
              openingBalanceQirsh: 100000,
              createdAtUtc: now,
              isPrimary: true,
            ),
          },
          categories: {},
          transactions: {},
          templates: {},
          primaryAccountId: 'cash',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsControllerProvider.overrideWith(
                _MockSettingsNotifier.new,
              ),
              ledgerReadModelProvider.overrideWith(
                () => _MockLedgerNotifier(model),
              ),
            ],
            child: const MaterialApp(home: ReportsScreen()),
          ),
        );

        await tester.pumpAndSettle();

        // النقر على "اليوم"
        await tester.tap(find.text('اليوم'));
        await tester.pumpAndSettle();
        expect(find.text('ملخص اليوم'), findsOneWidget);

        // النقر على "هذا الأسبوع"
        await tester.tap(find.text('هذا الأسبوع'));
        await tester.pumpAndSettle();
        expect(find.text('ملخص هذا الأسبوع'), findsOneWidget);

        // النقر على "هذا العام"
        await tester.tap(find.text('هذا العام'));
        await tester.pumpAndSettle();
        expect(find.text('ملخص هذا العام'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '6. العرض في الليرة السورية القديمة والجديدة وتكبير الخط 1.5x دون Overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360 * 2.0, 640 * 2.0);
        tester.view.devicePixelRatio = 2.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        final now = DateTime.now().toUtc();
        final model = LedgerReadModel(
          accounts: {
            'cash': FinancialAccount(
              id: 'cash',
              name: 'نقدي',
              type: AccountType.cash,
              openingBalanceQirsh: 500000,
              createdAtUtc: now,
              isPrimary: true,
            ),
          },
          categories: {
            'cat_1': const Category(
              id: 'cat_1',
              name: 'اسم تصنيف طويل جداً لفحص التجاوزات والتخطيط',
              iconKey: 'shopping_bag',
              colorToken: 'blue',
              kind: CategoryKind.expense,
            ),
          },
          transactions: {
            'tx_1': FinancialTransaction(
              id: 'tx_1',
              revision: 1,
              type: TransactionType.expense,
              amountNewSypQirsh: 85000000, // مبلغ ضخم
              accountId: 'cash',
              categoryId: 'cat_1',
              occurredAtUtc: now,
              createdAtUtc: now,
            ),
          },
          templates: {},
          primaryAccountId: 'cash',
        );

        // تشغيل بالليرة السورية القديمة
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsControllerProvider.overrideWith(
                () => _MockSettingsNotifier(era: CurrencyEra.oldEra),
              ),
              ledgerReadModelProvider.overrideWith(
                () => _MockLedgerNotifier(model),
              ),
            ],
            child: const MaterialApp(
              locale: Locale('ar'),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: ReportsScreen(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('التقارير المالية'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
