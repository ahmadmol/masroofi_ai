import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/notifications/local_notification_service.dart';
import 'package:masroofi_ai/core/notifications/notification_item.dart';
import 'package:masroofi_ai/core/notifications/push_notification_adapter.dart';
import 'package:masroofi_ai/features/budgets/domain/category_budget.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/debts/domain/financial_debt.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

void main() {
  group('LocalNotificationService & Smart Alerts Tests', () {
    late LocalNotificationService service;
    final testDate = DateTime.utc(2026, 11, 17, 21, 30); // 9:30 PM UTC

    setUp(() {
      service = LocalNotificationService(
        pushAdapter: const NoopPushNotificationAdapter(),
      );
    });

    test('Budget threshold alerts: triggers 80% near-limit and 100% exceeded alerts', () {
      final now = testDate;
      const budgetCategoryNear = 'cat-food';
      const budgetCategoryOver = 'cat-transport';

      final budgetNear = CategoryBudget(
        id: 'b-1',
        categoryId: budgetCategoryNear,
        month: now.month,
        year: now.year,
        amountNewSypQirsh: 100000, // سقف 1000 ليرة جديدة
        createdAtUtc: now,
      );

      final budgetOver = CategoryBudget(
        id: 'b-2',
        categoryId: budgetCategoryOver,
        month: now.month,
        year: now.year,
        amountNewSypQirsh: 50000, // سقف 500 ليرة جديدة
        createdAtUtc: now,
      );

      final txNear = FinancialTransaction(
        id: 'tx-1',
        revision: 1,
        type: TransactionType.expense,
        amountNewSypQirsh: 85000, // 85%
        accountId: 'acc-1',
        categoryId: budgetCategoryNear,
        occurredAtUtc: now,
        createdAtUtc: now,
      );

      final txOver = FinancialTransaction(
        id: 'tx-2',
        revision: 1,
        type: TransactionType.expense,
        amountNewSypQirsh: 60000, // 120%
        accountId: 'acc-1',
        categoryId: budgetCategoryOver,
        occurredAtUtc: now,
        createdAtUtc: now,
      );

      final ledger = LedgerReadModel(
        accounts: {},
        transactions: {'tx-1': txNear, 'tx-2': txOver},
        categories: {
          'cat-food': const Category(
            id: 'cat-food',
            name: 'طعام ومشروبات',
            iconKey: 'fastfood',
            colorToken: 'red',
            kind: CategoryKind.expense,
          ),
          'cat-transport': const Category(
            id: 'cat-transport',
            name: 'مواصلات',
            iconKey: 'directions_bus',
            colorToken: 'green',
            kind: CategoryKind.expense,
          ),
        },
        templates: {},
        primaryAccountId: 'acc-1',
        budgets: {'b-1': budgetNear, 'b-2': budgetOver},
      );

      const settings = AppSettings(
        notificationsEnabled: true,
        budgetAlertsEnabled: true,
        hideSensitiveAmountsInNotifications: true,
      );

      final alerts = service.checkBudgetAlerts(
        ledger: ledger,
        settings: settings,
        referenceDateUtc: now,
      );

      expect(alerts.length, equals(2));
      final nearAlert = alerts.firstWhere((a) => a.id.contains('budget_near'));
      final overAlert = alerts.firstWhere((a) => a.id.contains('budget_exceeded'));

      expect(nearAlert.title, contains('اقتراب من سقف ميزانية'));
      expect(overAlert.title, contains('تجاوز ميزانية'));
      // الحماية: إخفاء المبالغ
      expect(nearAlert.body, isNot(contains('85000')));
    });

    test('Debt due alerts: triggers overdue and upcoming alerts, skips fully settled', () {
      final now = testDate;

      final overdueDebt = FinancialDebt(
        id: 'debt-overdue',
        type: DebtType.borrow,
        contactName: 'أحمد النجار',
        amountNewSypQirsh: 200000,
        settledAmountNewSypQirsh: 50000,
        createdAtUtc: now.subtract(const Duration(days: 30)),
        occurredAtUtc: now.subtract(const Duration(days: 30)),
        dueDateUtc: now.subtract(const Duration(days: 2)), // متأخر بيومين
      );

      final upcomingDebt = FinancialDebt(
        id: 'debt-upcoming',
        type: DebtType.lend,
        contactName: 'سامر سليم',
        amountNewSypQirsh: 150000,
        createdAtUtc: now.subtract(const Duration(days: 10)),
        occurredAtUtc: now.subtract(const Duration(days: 10)),
        dueDateUtc: now.add(const Duration(days: 2)), // يستحق خلال يومين
      );

      final settledDebt = FinancialDebt(
        id: 'debt-settled',
        type: DebtType.lend,
        contactName: 'خالد مارديني',
        amountNewSypQirsh: 100000,
        settledAmountNewSypQirsh: 100000, // مسدد بالكامل
        createdAtUtc: now.subtract(const Duration(days: 15)),
        occurredAtUtc: now.subtract(const Duration(days: 15)),
        dueDateUtc: now.subtract(const Duration(days: 5)),
      );

      final ledger = LedgerReadModel(
        accounts: {},
        transactions: {},
        categories: {},
        templates: {},
        primaryAccountId: null,
        debts: {
          'debt-overdue': overdueDebt,
          'debt-upcoming': upcomingDebt,
          'debt-settled': settledDebt,
        },
      );

      const settings = AppSettings(
        notificationsEnabled: true,
        debtAlertsEnabled: true,
        hideSensitiveAmountsInNotifications: true,
      );

      final alerts = service.checkDebtDueAlerts(
        ledger: ledger,
        settings: settings,
        referenceDateUtc: now,
      );

      expect(alerts.length, equals(2));
      expect(alerts.any((a) => a.id == 'debt_overdue_debt-overdue'), isTrue);
      expect(alerts.any((a) => a.id == 'debt_due_soon_debt-upcoming'), isTrue);
      expect(alerts.any((a) => a.id.contains('debt-settled')), isFalse);
    });

    test('Daily reminder: triggers if no expenses recorded today after reminder time', () {
      final now = DateTime(2026, 11, 17, 21, 30);

      final ledgerEmpty = const LedgerReadModel(
        accounts: {},
        transactions: {},
        categories: {},
        templates: {},
        primaryAccountId: null,
      );

      const settings = AppSettings(
        notificationsEnabled: true,
        dailyReminderEnabled: true,
        dailyReminderHour: 20, // 8:00 PM
        dailyReminderMinute: 0,
      );

      final reminder = service.getDailyReminder(
        ledger: ledgerEmpty,
        settings: settings,
        referenceDateUtc: now,
      );

      expect(reminder, isNotNull);
      expect(reminder!.type, equals(NotificationType.dailyReminder));
      expect(reminder.title, contains('تذكير مسائي'));
    });

    test('Budget alerts exclude income and transfers with same category from budget consumption', () {
      final now = testDate;
      const budgetCategory = 'cat-food';

      final budget = CategoryBudget(
        id: 'b-1',
        categoryId: budgetCategory,
        month: now.month,
        year: now.year,
        amountNewSypQirsh: 100000, // سقف 1000 ليرة
        createdAtUtc: now,
      );

      // حركة دخل بنفس التصنيف لا يجب أن تُحسب كمصروف
      final txIncome = FinancialTransaction(
        id: 'tx-inc',
        revision: 1,
        type: TransactionType.income,
        amountNewSypQirsh: 95000,
        accountId: 'acc-1',
        categoryId: budgetCategory,
        occurredAtUtc: now,
        createdAtUtc: now,
      );

      // مصروف بسيط (10% فقط)
      final txExpense = FinancialTransaction(
        id: 'tx-exp',
        revision: 1,
        type: TransactionType.expense,
        amountNewSypQirsh: 10000,
        accountId: 'acc-1',
        categoryId: budgetCategory,
        occurredAtUtc: now,
        createdAtUtc: now,
      );

      final ledger = LedgerReadModel(
        accounts: {},
        transactions: {'tx-inc': txIncome, 'tx-exp': txExpense},
        categories: {
          'cat-food': const Category(
            id: 'cat-food',
            name: 'طعام ومشروبات',
            iconKey: 'fastfood',
            colorToken: 'red',
            kind: CategoryKind.expense,
          ),
        },
        templates: {},
        primaryAccountId: 'acc-1',
        budgets: {'b-1': budget},
      );

      const settings = AppSettings(
        notificationsEnabled: true,
        budgetAlertsEnabled: true,
      );

      final alerts = service.checkBudgetAlerts(
        ledger: ledger,
        settings: settings,
        referenceDateUtc: now,
      );

      // لا يوجد تنبيه لأن المصروف الفعلي 10% فقط، والدخل لا يُحسب
      expect(alerts, isEmpty);
    });

    test('Push Notification Adapters behave safely and offline-first', () async {
      const noop = NoopPushNotificationAdapter();
      await noop.initialize();
      expect(await noop.getToken(), isNull);
      expect(noop.isAvailable, isFalse);

      final firebaseAdapter = FirebasePushNotificationAdapter(isConfigured: false);
      await firebaseAdapter.initialize();
      expect(await firebaseAdapter.getToken(), isNull);
      expect(firebaseAdapter.isAvailable, isFalse);
      firebaseAdapter.dispose();
    });
  });
}
