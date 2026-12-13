import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/accounts/presentation/accounts_screen.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/reports/presentation/reports_screen.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/transactions/presentation/day_details_screen.dart';

class _MockSettingsNotifier extends SettingsController {
  _MockSettingsNotifier({
    this.era = CurrencyEra.newEra,
    this.weekStartsOn = WeekStartDay.saturday,
    this.masked = false,
  });
  final CurrencyEra era;
  final WeekStartDay weekStartsOn;
  final bool masked;

  @override
  Future<AppSettings> build() async {
    return AppSettings(
      onboardingCompleted: true,
      preferredCurrencyEra: era,
      weekStartsOn: weekStartsOn,
      maskAmountsOnDashboard: masked,
    );
  }
}

class _MockLedgerNotifier extends LedgerNotifier {
  _MockLedgerNotifier(this._model);
  final LedgerReadModel _model;

  @override
  Future<LedgerReadModel> build() async => _model;
}

// الأربعاء 18 تشرين الثاني 2026.
final _now = DateTime(2026, 11, 18, 12);

FinancialTransaction _tx(
  String id,
  DateTime at,
  int qirsh, {
  TransactionType type = TransactionType.expense,
  String? categoryId,
  String accountId = 'cash',
  String? toAccountId,
  CurrencyEra era = CurrencyEra.newEra,
}) => FinancialTransaction(
  id: id,
  revision: 1,
  type: type,
  amountNewSypQirsh: qirsh,
  enteredCurrencyEra: era,
  accountId: accountId,
  toAccountId: toAccountId,
  categoryId: categoryId,
  occurredAtUtc: at.toUtc(),
  createdAtUtc: at.toUtc(),
);

LedgerReadModel _model({
  Map<String, FinancialTransaction> transactions = const {},
  Map<String, Category> categories = const {},
}) {
  final created = DateTime(2026).toUtc();
  return LedgerReadModel(
    accounts: {
      'cash': FinancialAccount(
        id: 'cash',
        name: 'نقدي',
        type: AccountType.cash,
        openingBalanceQirsh: 500000,
        createdAtUtc: created,
        isPrimary: true,
      ),
      if (transactions.values.any((tx) => tx.accountId == 'usd'))
        'usd': FinancialAccount(
          id: 'usd',
          name: 'صندوق الدولار',
          type: AccountType.cash,
          currencyCode: 'USD',
          openingBalanceQirsh: 30000,
          createdAtUtc: created,
        ),
      'bank': FinancialAccount(
        id: 'bank',
        name: 'حساب بنكي',
        type: AccountType.wallet,
        openingBalanceQirsh: 1000000,
        createdAtUtc: created,
      ),
    },
    categories: categories,
    transactions: transactions,
    templates: const {},
    primaryAccountId: 'cash',
  );
}

Future<void> _pump(
  WidgetTester tester,
  LedgerReadModel model, {
  _MockSettingsNotifier Function()? settings,
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ledgerReadModelProvider.overrideWith(() => _MockLedgerNotifier(model)),
        settingsControllerProvider.overrideWith(
          settings ?? _MockSettingsNotifier.new,
        ),
      ],
      child: MaterialApp(
        theme: theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ReportsScreen(now: () => _now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _fmt(int qirsh, {CurrencyEra era = CurrencyEra.newEra}) =>
    MoneyFormatter.format(
      amount: MoneyAmount.fromQirsh(qirsh),
      era: era,
      abbreviateCurrency: true,
    );

void main() {
  group('ReportsScreen', () {
    for (final brightness in Brightness.values) {
      testWidgets('period selector drives totals in $brightness', (
        tester,
      ) async {
        final model = _model(
          transactions: {
            for (final (id, day, qirsh) in [
              ('today', _now, 10001),
              ('monday', DateTime(2026, 11, 16, 9), 20002),
              ('saturday', DateTime(2026, 11, 14, 9), 40004),
              ('october', DateTime(2026, 10, 2, 9), 80008),
            ])
              id: _tx(id, day, qirsh),
          },
        );
        await _pump(
          tester,
          model,
          settings: () =>
              _MockSettingsNotifier(weekStartsOn: WeekStartDay.monday),
          theme: ThemeData(brightness: brightness),
        );

        // الافتراضي: شهري.
        expect(find.text('تشرين الثاني 2026'), findsOneWidget);
        expect(find.text('هذا الشهر'), findsOneWidget);
        expect(find.text(_fmt(70007)), findsWidgets);

        for (final (period, qirsh, label) in [
          (ReportPeriod.day, 10001, 'الأربعاء 18 تشرين الثاني'),
          (ReportPeriod.week, 30003, '16 – 22 تشرين الثاني'),
          (ReportPeriod.month, 70007, 'تشرين الثاني 2026'),
          (ReportPeriod.year, 150015, '2026'),
        ]) {
          await tester.tap(find.text(period.label));
          await tester.pumpAndSettle();
          expect(find.text(label), findsOneWidget);
          expect(find.text(_fmt(qirsh)), findsWidgets);
        }
        expect(find.text('يومي'), findsOneWidget);
        expect(find.text('سنوي'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final masked in [true, false]) {
      testWidgets(
        'two currencies stay separate and respect masking ($masked)',
        (tester) async {
          final ledger = _model(
            transactions: {
              'syp': _tx('syp', _now, 24000),
              'usd': _tx(
                'usd',
                _now,
                1325,
                accountId: 'usd',
                era: CurrencyEra.usd,
              ),
            },
          );
          expect(cashOnHandQirsh(ledger), 500000 - 24000);
          await _pump(
            tester,
            ledger,
            settings: () => _MockSettingsNotifier(masked: masked),
          );
          expect(find.byKey(const ValueKey('report-SYP')), findsOneWidget);
          expect(find.byKey(const ValueKey('report-USD')), findsOneWidget);
          for (final key in ['report-USD', 'report-SYP']) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pumpAndSettle();
            for (final (code, amount, other) in [
              ('SYP', '240', '13.25'),
              ('USD', '13.25', '240'),
            ]) {
              final row = find.byKey(ValueKey('report-$code'));
              expect(
                find.descendant(of: row, matching: find.text(amount)),
                masked ? findsNothing : findsOneWidget,
              );
              expect(
                find.descendant(of: row, matching: find.text(other)),
                findsNothing,
              );
              expect(
                find.descendant(of: row, matching: find.text('253.25')),
                findsNothing,
              );
            }
            expect(
              find.text(
                key == 'report-USD'
                    ? 'تفاصيل الدولار'
                    : 'تفاصيل الليرة السورية',
              ),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
    testWidgets(
      'only the selected currency is empty and the other is reachable',
      (tester) async {
        await _pump(
          tester,
          _model(
            transactions: {
              'syp': _tx('syp', _now, 24000),
              'usd': _tx(
                'usd',
                _now.subtract(const Duration(days: 1)),
                1325,
                accountId: 'usd',
                era: CurrencyEra.usd,
              ),
            },
          ),
        );
        await tester.tap(find.text(ReportPeriod.day.label));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('report-USD')));
        await tester.pumpAndSettle();
        expect(find.text('لا حركات بالدولار في هذه الفترة'), findsOneWidget);
        expect(find.text('يوم هادئ بلا حركات'), findsNothing);
        final showOther = find.text('عرض حركات الليرة السورية');
        await tester.ensureVisible(showOther);
        await tester.pumpAndSettle();
        await tester.tap(showOther);
        await tester.pumpAndSettle();
        expect(find.text('تفاصيل الليرة السورية'), findsOneWidget);
        expect(find.text('لا حركات بالدولار في هذه الفترة'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('empty ledger shows a friendly empty state', (tester) async {
      await _pump(tester, _model());
      expect(find.text('التقارير المالية'), findsOneWidget);
      expect(find.text('لا حركات في هذا الشهر'), findsOneWidget);
      expect(find.text('لا مقارنة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('transfers are excluded and categories are ranked', (
      tester,
    ) async {
      final model = _model(
        categories: const {
          'food': Category(
            id: 'food',
            name: 'طعام وغذاء',
            iconKey: 'restaurant',
            colorToken: 'amber',
            kind: CategoryKind.expense,
          ),
          'salary': Category(
            id: 'salary',
            name: 'راتب شهري',
            iconKey: 'payments',
            colorToken: 'emerald',
            kind: CategoryKind.income,
          ),
        },
        transactions: {
          'e': _tx('e', _now, 20000, categoryId: 'food'),
          'i': _tx(
            'i',
            _now,
            300000,
            type: TransactionType.income,
            categoryId: 'salary',
            accountId: 'bank',
          ),
          't': _tx(
            't',
            _now,
            50000,
            type: TransactionType.transfer,
            accountId: 'bank',
            toAccountId: 'cash',
          ),
        },
      );
      await _pump(tester, model);

      await tester.scrollUntilVisible(find.text('طعام وغذاء'), 200);
      expect(find.text('طعام وغذاء'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('+ 1 تحويل'), findsOneWidget);

      await tester.tap(find.text('يومي'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('تحويل داخلي'), 200);
      expect(find.text('تحويل داخلي'), findsOneWidget);
      expect(find.text('من حساب بنكي إلى نقدي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('period navigation moves back and never into the future', (
      tester,
    ) async {
      await _pump(tester, _model());
      final next = find.widgetWithIcon(IconButton, Icons.chevron_right_rounded);
      expect(tester.widget<IconButton>(next).onPressed, isNull);

      await tester.tap(
        find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
      );
      await tester.pumpAndSettle();
      expect(find.text('تشرين الأول 2026'), findsOneWidget);
      expect(find.text('الشهر الماضي'), findsOneWidget);
      expect(tester.widget<IconButton>(next).onPressed, isNotNull);

      await tester.tap(find.text('العودة للفترة الحالية'));
      await tester.pumpAndSettle();
      expect(find.text('تشرين الثاني 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a heat-map day with transactions opens day details', (
      tester,
    ) async {
      final model = _model(
        transactions: {'a': _tx('a', DateTime(2026, 11, 16, 9), 20000)},
      );
      await _pump(tester, model);

      // يوم بلا حركات لا يفتح شيئاً.
      await tester.ensureVisible(find.text('10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();
      expect(find.byType(DayDetailsScreen), findsNothing);

      await tester.ensureVisible(find.text('16'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('16'));
      await tester.pumpAndSettle();
      expect(find.byType(DayDetailsScreen), findsOneWidget);
      expect(find.text('الاثنين 16 تشرين الثاني'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('masking hides every amount', (tester) async {
      final model = _model(transactions: {'a': _tx('a', _now, 123400)});
      await _pump(
        tester,
        model,
        settings: () => _MockSettingsNotifier(masked: true),
      );
      expect(find.text(_fmt(123400)), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('old era with 1.5x text on a small phone has no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360 * 2.0, 640 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      final model = _model(
        categories: const {
          'cat_1': Category(
            id: 'cat_1',
            name: 'اسم تصنيف طويل جداً لفحص التجاوزات والتخطيط',
            iconKey: 'shopping_bag',
            colorToken: 'blue',
            kind: CategoryKind.expense,
          ),
        },
        transactions: {
          'tx_1': _tx('tx_1', _now, 85000000, categoryId: 'cat_1'),
          'tx_2': _tx(
            'tx_2',
            DateTime(2026, 11, 3, 9),
            1200000,
            type: TransactionType.income,
            categoryId: 'cat_1',
          ),
        },
      );
      await _pump(
        tester,
        model,
        settings: () => _MockSettingsNotifier(era: CurrencyEra.oldEra),
      );
      expect(tester.takeException(), isNull);

      for (final period in ReportPeriod.values) {
        await tester.tap(find.text(period.label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text(_fmt(85000000, era: CurrencyEra.oldEra)), findsWidgets);
    });
  });
}
