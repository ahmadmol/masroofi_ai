import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/features/budgets/data/budgets_repository.dart';
import 'package:masroofi_ai/features/budgets/domain/category_budget.dart';
import 'package:masroofi_ai/features/budgets/presentation/budgets_and_obligations_tab_view.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/obligations/data/obligation_payments.dart';
import 'package:masroofi_ai/features/obligations/data/obligations_repository.dart';
import 'package:masroofi_ai/features/obligations/domain/recurring_obligation.dart';

class _TestLedger extends LedgerNotifier {
  _TestLedger(this.frequency);

  final ObligationFrequency frequency;
  bool budgetArchived = false;
  bool obligationArchived = false;

  LedgerReadModel _model() => LedgerReadModel(
    accounts: {},
    transactions: {},
    templates: {},
    primaryAccountId: null,
    categories: const {
      'cat_food': Category(
        id: 'cat_food',
        name: 'مصاريف الطعام',
        kind: CategoryKind.expense,
        iconKey: 'home',
        colorToken: 'teal',
      ),
    },
    budgets: {
      'december': CategoryBudget(
        id: 'december',
        categoryId: 'cat_food',
        amountNewSypQirsh: 12055,
        year: 2026,
        month: 12,
        createdAtUtc: DateTime.utc(2026, 12),
        archived: budgetArchived,
      ),
    },
    recurringObligations: {
      'rent': RecurringObligation(
        id: 'rent',
        title: 'الإيجار الشهري',
        amountNewSypQirsh: 77050,
        categoryId: 'old_category',
        frequency: frequency,
        createdAtUtc: DateTime.utc(2026, 11),
        archived: obligationArchived,
      ),
    },
  );

  @override
  Future<LedgerReadModel> build() async => _model();

  void publish() => state = AsyncData(_model());
}

class _TestPayments extends Fake implements ObligationPayments {
  @override
  Future<PendingObligationPayment?> findPending(
    String obligationId, {
    String? periodKey,
  }) async => null;
}

class _TestBudgets implements BudgetsRepository {
  _TestBudgets(this.ledger);

  final _TestLedger ledger;
  final copies = <(String, int, int, int, String?)>[];

  @override
  Future<void> archiveBudget(String budgetId, {String? idempotencyKey}) async {
    expect(budgetId, 'december');
    ledger.budgetArchived = true;
    ledger.publish();
  }

  @override
  Future<String> setBudget({
    required String categoryId,
    required int amountNewSypQirsh,
    required int year,
    required int month,
    String? budgetId,
    String? idempotencyKey,
  }) async {
    expect(budgetId, isNull);
    copies.add((categoryId, amountNewSypQirsh, year, month, idempotencyKey));
    return 'january';
  }
}

class _TestObligations implements ObligationsRepository {
  _TestObligations(this.ledger);

  final _TestLedger ledger;

  @override
  Future<void> archiveObligation(
    String obligationId, {
    String? idempotencyKey,
  }) async {
    expect(obligationId, 'rent');
    ledger.obligationArchived = true;
    ledger.publish();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() => initializeDateFormatting('ar_SY'));

  late _TestLedger ledger;
  late _TestBudgets budgets;

  Future<void> open(
    WidgetTester tester, {
    ObligationFrequency frequency = ObligationFrequency.monthly,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(720, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    ledger = _TestLedger(frequency);
    budgets = _TestBudgets(ledger);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerReadModelProvider.overrideWith(() => ledger),
          budgetsRepositoryProvider.overrideWithValue(budgets),
          obligationPaymentsProvider.overrideWithValue(_TestPayments()),
          obligationsRepositoryProvider.overrideWithValue(
            _TestObligations(ledger),
          ),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: BudgetsAndObligationsTabView(
                initialBudgetMonth: DateTime(2026, 12),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final frequency in [
    ObligationFrequency.weekly,
    ObligationFrequency.yearly,
  ]) {
    testWidgets(
      'legacy ${frequency.code} keeps its estimate until date review',
      (tester) async {
        await open(tester, frequency: frequency);
        expect(find.textContaining('موعد تقديري'), findsOneWidget);
        expect(find.text('سجّل الدفع'), findsNothing);
        expect(find.byTooltip('خيارات الدفع'), findsNothing);
        await tester.tap(find.text('راجع موعد هذا الالتزام'));
        await tester.pumpAndSettle();
        expect(find.text('اختيار موعد الاستحقاق'), findsOneWidget);
        await tester.tap(find.text('حفظ الالتزام'));
        await tester.pumpAndSettle();
        expect(find.text('اختر موعد الاستحقاق لهذه الدورية.'), findsOneWidget);
        expect(ledger.obligationArchived, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('new obligation payment opens a prefilled expense editor', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('سجّل الدفع'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل دفع الالتزام'), findsOneWidget);
    final inputs = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(inputs.map((field) => field.controller?.text), [
      '770.50',
      'الإيجار الشهري',
    ]);
    expect(find.text('تحويل'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'December to January waits for confirmation and saves edited qirsh',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('الشهر التالي'));
      await tester.pumpAndSettle();
      final january = DateFormat.yMMMM('ar_SY').format(DateTime(2027));
      expect(find.text(january), findsOneWidget);
      expect(budgets.copies, isEmpty);
      await tester.tap(find.textContaining('انسخ ميزانيات الشهر الماضي'));
      await tester.pumpAndSettle();
      expect(budgets.copies, isEmpty);
      final field = find.byType(TextFormField);
      expect(tester.widget<TextFormField>(field).initialValue, '120.55');
      await tester.enterText(field, '131.25');
      await tester.tap(find.text('تأكيد النسخ'));
      await tester.pumpAndSettle();
      expect(budgets.copies, [
        ('cat_food', 13125, 2027, 1, 'budget-copy:2027-01:cat_food'),
      ]);
      expect(find.text('تأكيد النسخ'), findsNothing);
      await tester.tap(find.text('تحديد ميزانية'));
      await tester.pumpAndSettle();
      expect(find.text(january), findsNWidgets(2));
    },
  );

  testWidgets('budget and obligation cards open editors and confirm archive', (
    tester,
  ) async {
    await open(tester);
    final budgetCard = find.text('مصاريف الطعام');
    final obligationCard = find.text('الإيجار الشهري');

    await tester.tap(budgetCard);
    await tester.pumpAndSettle();
    await tester.tap(find.text('أرشفة الميزانية'));
    await tester.pumpAndSettle();
    expect(ledger.budgetArchived, isFalse);
    await tester.tap(find.text('تأكيد الأرشفة'));
    await tester.pumpAndSettle();
    expect(ledger.budgetArchived, isTrue);
    expect(budgetCard, findsNothing);

    await tester.tap(obligationCard);
    await tester.pumpAndSettle();
    expect(find.text('حفظ الالتزام'), findsOneWidget);
    await tester.tap(find.text('أرشفة الالتزام'));
    await tester.pumpAndSettle();
    expect(ledger.obligationArchived, isFalse);
    await tester.tap(find.text('تأكيد الأرشفة'));
    await tester.pumpAndSettle();
    expect(ledger.obligationArchived, isTrue);
    expect(obligationCard, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
