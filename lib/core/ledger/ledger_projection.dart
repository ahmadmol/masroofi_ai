import 'dart:collection';
import 'dart:convert';

import '../../features/accounts/domain/financial_account.dart';
import '../../features/budgets/domain/category_budget.dart';
import '../../features/categories/domain/category.dart';
import '../../features/debts/domain/financial_debt.dart';
import '../../features/obligations/domain/recurring_obligation.dart';
import '../../features/quick_entry/domain/transaction_template.dart';
import '../../features/transactions/domain/financial_transaction.dart';
import '../money/currency_era.dart';
import '../money/money_amount.dart';
import '../storage/event_envelope.dart';
import 'ledger_event_types.dart';

/// حالة دفتر الحسابات المستخرجة من إعادة تشغيل الأحداث بالكامل (Projection)
class LedgerReadModel {
  const LedgerReadModel({
    required this.accounts,
    required this.transactions,
    required this.categories,
    required this.templates,
    required this.primaryAccountId,
    this.debts = const {},
    this.budgets = const {},
    this.recurringObligations = const {},
  });

  /// الحسابات النشطة وغير النشطة بالمعرف
  final Map<String, FinancialAccount> accounts;

  /// جميع المعاملات بالمعرف
  final Map<String, FinancialTransaction> transactions;

  /// التصنيفات بالمعرف
  final Map<String, Category> categories;

  /// القوالب بالمعرف
  final Map<String, TransactionTemplate> templates;

  /// معرف الحساب الافتراضي
  final String? primaryAccountId;

  /// سجل الديون والسلف بالمعرف (Script 04)
  final Map<String, FinancialDebt> debts;

  /// الميزانيات المحددة بالمعرف (Script 04)
  final Map<String, CategoryBudget> budgets;

  /// الالتزامات المتكررة بالمعرف (Script 04)
  final Map<String, RecurringObligation> recurringObligations;

  bool hasSameContent(LedgerReadModel other) =>
      jsonEncode(_content()) == jsonEncode(other._content());

  List<Object?> _content() => [
    primaryAccountId,
    accounts.map((id, account) => MapEntry(id, account.toJson())),
    transactions.map((id, transaction) => MapEntry(id, transaction.toJson())),
    categories.map((id, category) => MapEntry(id, category.toJson())),
    templates.map((id, template) => MapEntry(id, template.toJson())),
    debts.map((id, debt) => MapEntry(id, debt.toPayload())),
    budgets.map((id, budget) => MapEntry(id, budget.toPayload())),
    recurringObligations.map(
      (id, obligation) => MapEntry(id, obligation.toPayload()),
    ),
  ];

  /// الحسابات النشطة (غير المؤرشفة)
  List<FinancialAccount> get activeAccounts =>
      accounts.values.where((a) => !a.archived).toList()..sort((a, b) {
        if (a.isPrimary) return -1;
        if (b.isPrimary) return 1;
        return a.createdAtUtc.compareTo(b.createdAtUtc);
      });

  /// الحساب الأساسي الافتراضي
  FinancialAccount? get primaryAccount {
    if (primaryAccountId != null && accounts.containsKey(primaryAccountId)) {
      return accounts[primaryAccountId];
    }
    final primary = accounts.values.where((a) => a.isPrimary && !a.archived);
    if (primary.isNotEmpty) return primary.first;
    final active = activeAccounts;
    return active.isNotEmpty ? active.first : null;
  }

  /// المعاملات النشطة (غير المحذوفة) مرتبة تنازلياً حسب وقت الحدوث
  List<FinancialTransaction> get activeTransactions {
    final list = transactions.values.where((tx) => !tx.isDeleted).toList();
    list.sort((a, b) {
      final cmp = b.occurredAtUtc.compareTo(a.occurredAtUtc);
      if (cmp != 0) return cmp;
      final cmpCreated = b.createdAtUtc.compareTo(a.createdAtUtc);
      if (cmpCreated != 0) return cmpCreated;
      return b.id.compareTo(a.id);
    });
    return list;
  }

  /// إجمالي المصاريف المسجلة في كامل الدفتر (Script 05)
  int get totalExpensesQirsh => activeTransactions
      .where((tx) => tx.isExpense && tx.currencyCode == 'SYP')
      .fold(0, (sum, tx) => sum + tx.amountNewSypQirsh);

  /// إجمالي الدخل المسجل في كامل الدفتر (Script 05)
  int get totalIncomeQirsh => activeTransactions
      .where((tx) => tx.isIncome && tx.currencyCode == 'SYP')
      .fold(0, (sum, tx) => sum + tx.amountNewSypQirsh);

  /// التصنيفات النشطة لنوع محدد (مصروف أو دخل)
  List<Category> getActiveCategories(CategoryKind kind) {
    final list = categories.values
        .where((c) => c.kind == kind && !c.archived)
        .toList();
    list.sort((a, b) {
      final cmp = a.order.compareTo(b.order);
      if (cmp != 0) return cmp;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  /// القوالب النشطة
  List<TransactionTemplate> get activeTemplates =>
      templates.values.where((t) => !t.archived).toList();

  /// الديون النشطة غير المحذوفة مرتبة تنازلياً حسب تاريخ النشوء
  List<FinancialDebt> get activeDebts {
    final list = debts.values.where((d) => !d.isDeleted).toList();
    list.sort((a, b) => b.occurredAtUtc.compareTo(a.occurredAtUtc));
    return list;
  }

  /// الديون المستحقة لنا عند الآخرين (ذمم مدينة / Receivables)
  List<FinancialDebt> get activeReceivables =>
      activeDebts.where((d) => d.type == DebtType.lend).toList();

  /// الديون المستحقة علينا للآخرين (ذمم دائنة / Payables)
  List<FinancialDebt> get activePayables =>
      activeDebts.where((d) => d.type == DebtType.borrow).toList();

  /// إجمالي المبالغ المتبقية المستحقة لنا عند الآخرين بالقروش الجديدة
  int getTotalReceivablesRemainingQirsh() {
    var sum = 0;
    for (final d in activeReceivables) {
      sum += d.remainingAmountNewSypQirsh;
    }
    return sum;
  }

  /// إجمالي المبالغ المتبقية المستحقة علينا للآخرين بالقروش الجديدة
  int getTotalPayablesRemainingQirsh() {
    var sum = 0;
    for (final d in activePayables) {
      sum += d.remainingAmountNewSypQirsh;
    }
    return sum;
  }

  /// إجمالي صافي الثروة الدقيق (Net Wealth):
  ///
  /// ```text
  /// Net Wealth = Total Known Cash Balances
  ///            + Total Active Receivables (أموال لي عند الناس)
  ///            - Total Active Payables (ديون عليّ للناس)
  /// ```
  ///
  /// إذا كان رصيد أحد الحسابات النقدية مجهولاً، يُعاد `null` للشفافية المحاسبية التامة.
  int? getTotalNetWealthQirsh() {
    final knownCash = getTotalKnownBalanceQirsh();
    if (knownCash == null) return null;
    return knownCash +
        getTotalReceivablesRemainingQirsh() -
        getTotalPayablesRemainingQirsh();
  }

  /// حساب التقدم والإنفاق الفعلي للميزانية المحددة لتصنيف وشهر محددين بدقة
  /// (يُمنع منعاً باتاً استعارة أو عرض ميزانية شهر آخر لمجرد تطابق التصنيف)
  BudgetProgress? getBudgetProgress(String categoryId, int year, int month) {
    final match = budgets.values.cast<CategoryBudget?>().firstWhere(
      (b) =>
          b != null &&
          !b.archived &&
          b.categoryId == categoryId &&
          b.year == year &&
          b.month == month,
      orElse: () => null,
    );
    if (match == null) return null;

    final startOfMonthUtc = DateTime.utc(year, month, 1);
    final endOfMonthUtc = month == 12
        ? DateTime.utc(year + 1, 1, 1)
        : DateTime.utc(year, month + 1, 1);

    var spent = 0;
    for (final tx in activeTransactions) {
      if (tx.isExpense &&
          tx.currencyCode == 'SYP' &&
          tx.categoryId == categoryId) {
        if (!tx.occurredAtUtc.isBefore(startOfMonthUtc) &&
            tx.occurredAtUtc.isBefore(endOfMonthUtc)) {
          spent += tx.amountNewSypQirsh;
        }
      }
    }

    return BudgetProgress(budget: match, spentAmountNewSypQirsh: spent);
  }

  /// الالتزامات المتكررة النشطة غير المؤرشفة
  List<RecurringObligation> get activeObligations =>
      recurringObligations.values.where((o) => !o.archived).toList()
        ..sort((a, b) => a.dueDay.compareTo(b.dueDay));

  // -------------------------------------------------------------
  // الحسابات المالية الدقيقة وفق قواعد Domain
  // -------------------------------------------------------------

  /// حساب رصيد حساب محدد بالقروش الجديدة:
  ///
  /// ```text
  /// balance(A) = openingBalance(A)
  ///            + sum(income into A)
  ///            - sum(expense out of A)
  ///            - sum(transfers from A)
  ///            + sum(transfers into A)
  ///            - sum(lend cash from A)
  ///            + sum(borrow cash into A)
  ///            + sum(debt payments into A)
  ///            - sum(debt payments from A)
  /// ```
  ///
  /// إذا كان [openingBalanceQirsh == null]، يعيد `null` (الرصيد النهائي غير معلوم بدقة).
  int? getAccountBalanceQirsh(String accountId) {
    final account = accounts[accountId];
    if (account == null) return null;
    if (!account.hasKnownOpeningBalance) return null;

    var total = account.openingBalanceQirsh!;
    for (final tx in activeTransactions) {
      if (tx.type == TransactionType.income && tx.accountId == accountId) {
        total += tx.amountNewSypQirsh;
      } else if (tx.type == TransactionType.expense &&
          tx.accountId == accountId) {
        total -= tx.amountNewSypQirsh;
      } else if (tx.type == TransactionType.transfer) {
        if (tx.accountId == accountId) {
          total -= tx.amountNewSypQirsh;
        }
        if (tx.toAccountId == accountId) {
          total += tx.amountNewSypQirsh;
        }
      }
    }
    if (account.currencyCode != 'SYP') return total;
    // أثر حركات النقد المرتبطة بالديون والسلف
    for (final debt in activeDebts) {
      if (debt.accountId == accountId) {
        if (debt.type == DebtType.lend) {
          total -= debt.amountNewSypQirsh;
        } else if (debt.type == DebtType.borrow) {
          total += debt.amountNewSypQirsh;
        }
      }
      for (final payment in debt.payments) {
        if (payment.accountId == accountId) {
          if (debt.type == DebtType.lend) {
            total += payment.amountNewSypQirsh;
          } else if (debt.type == DebtType.borrow) {
            total -= payment.amountNewSypQirsh;
          }
        }
      }
    }
    return total;
  }

  /// صافي الحركات المسجلة للحساب منذ البداية
  int getAccountNetMovementQirsh(String accountId) {
    var net = 0;
    for (final tx in activeTransactions) {
      if (tx.type == TransactionType.income && tx.accountId == accountId) {
        net += tx.amountNewSypQirsh;
      } else if (tx.type == TransactionType.expense &&
          tx.accountId == accountId) {
        net -= tx.amountNewSypQirsh;
      } else if (tx.type == TransactionType.transfer) {
        if (tx.accountId == accountId) {
          net -= tx.amountNewSypQirsh;
        }
        if (tx.toAccountId == accountId) {
          net += tx.amountNewSypQirsh;
        }
      }
    }
    if (accounts[accountId]?.currencyCode == 'USD') return net;
    for (final debt in activeDebts) {
      if (debt.accountId == accountId) {
        if (debt.type == DebtType.lend) {
          net -= debt.amountNewSypQirsh;
        } else if (debt.type == DebtType.borrow) {
          net += debt.amountNewSypQirsh;
        }
      }
      for (final payment in debt.payments) {
        if (payment.accountId == accountId) {
          if (debt.type == DebtType.lend) {
            net += payment.amountNewSypQirsh;
          } else if (debt.type == DebtType.borrow) {
            net -= payment.amountNewSypQirsh;
          }
        }
      }
    }
    return net;
  }

  /// إجمالي أرصدة الحسابات النشطة:
  ///
  /// - إذا كانت جميع الحسابات النشطة ذات رصيد افتتاحي معروف، يعيد المجموع الكلي الدقيق.
  /// - إذا كان هناك حساب نشط واحد على الأقل بلا رصيد افتتاحي معروف، يعيد `null`
  ///   (حفاظاً على الشفافية المالية وعدم اختلاق إجمالي كاذب).
  int? getTotalKnownBalanceQirsh({String currencyCode = 'SYP'}) {
    final active = activeAccounts.where(
      (account) => account.currencyCode == currencyCode,
    );
    if (active.isEmpty) return 0;

    var sum = 0;
    for (final acc in active) {
      final bal = getAccountBalanceQirsh(acc.id);
      if (bal == null) {
        return null; // رصيد أحد الحسابات غير محدد
      }
      sum += bal;
    }
    return sum;
  }

  /// مجموع المصاريف النشطة في نافذة زمنية محددة [startUtc, endUtc)
  ///
  /// التحويلات لا تدخل هنا مطلقاً.
  int getExpensesInWindowQirsh(
    DateTime startUtc,
    DateTime endUtc, {
    String currencyCode = 'SYP',
  }) {
    var sum = 0;
    for (final tx in activeTransactions) {
      if (tx.isExpense && tx.currencyCode == currencyCode) {
        if (!tx.occurredAtUtc.isBefore(startUtc) &&
            tx.occurredAtUtc.isBefore(endUtc)) {
          sum += tx.amountNewSypQirsh;
        }
      }
    }
    return sum;
  }

  /// مجموع الدخل النشط في نافذة زمنية محددة [startUtc, endUtc)
  ///
  /// الرصيد الافتتاحي والتحويلات لا تدخل هنا مطلقاً.
  int getIncomeInWindowQirsh(
    DateTime startUtc,
    DateTime endUtc, {
    String currencyCode = 'SYP',
  }) {
    var sum = 0;
    for (final tx in activeTransactions) {
      if (tx.isIncome && tx.currencyCode == currencyCode) {
        if (!tx.occurredAtUtc.isBefore(startUtc) &&
            tx.occurredAtUtc.isBefore(endUtc)) {
          sum += tx.amountNewSypQirsh;
        }
      }
    }
    return sum;
  }

  /// صافي التدفق المالي في نافذة زمنية (الدخل - المصروف)
  int getNetMovementInWindowQirsh(DateTime startUtc, DateTime endUtc) {
    final income = getIncomeInWindowQirsh(startUtc, endUtc);
    final expense = getExpensesInWindowQirsh(startUtc, endUtc);
    return income - expense;
  }

  ({
    int incomeQirsh,
    int expenseQirsh,
    int movementCount,
    Map<String?, int> expensesByCategory,
  })
  summarizeCashFlow(
    DateTime startUtc,
    DateTime endUtc, {
    String currencyCode = 'SYP',
  }) {
    var income = 0;
    var expense = 0;
    var count = 0;
    final byCategory = <String?, int>{};
    for (final tx in transactions.values) {
      if (tx.isDeleted ||
          tx.currencyCode != currencyCode ||
          tx.isTransfer ||
          tx.occurredAtUtc.isBefore(startUtc) ||
          !tx.occurredAtUtc.isBefore(endUtc)) {
        continue;
      }
      count++;
      if (tx.isExpense) {
        expense += tx.amountNewSypQirsh;
        byCategory.update(
          tx.categoryId,
          (total) => total + tx.amountNewSypQirsh,
          ifAbsent: () => tx.amountNewSypQirsh,
        );
      } else {
        income += tx.amountNewSypQirsh;
      }
    }
    return (
      incomeQirsh: income,
      expenseQirsh: expense,
      movementCount: count,
      expensesByCategory: byCategory,
    );
  }

  /// حركات تاريخ محدد (بالتوقيت المحلي)
  List<FinancialTransaction> getTransactionsForLocalDate(DateTime localDate) {
    final startLocal = DateTime(localDate.year, localDate.month, localDate.day);
    final endLocal = startLocal.add(const Duration(days: 1));
    final startUtc = startLocal.toUtc();
    final endUtc = endLocal.toUtc();

    return activeTransactions.where((tx) {
      return !tx.occurredAtUtc.isBefore(startUtc) &&
          tx.occurredAtUtc.isBefore(endUtc);
    }).toList();
  }
}

/// بناء حالة الـ ReadModel عبر إعادة تشغيل الأحداث بالكامل (Event Sourcing Projection)
class LedgerProjection {
  const LedgerProjection();

  static LedgerReadModel project(List<EventEnvelope> events) {
    final builder = _LedgerProjectionBuilder();
    for (final envelope in events) {
      builder.apply(envelope);
    }
    return builder.build();
  }

  static LedgerReadModel apply(LedgerReadModel model, EventEnvelope event) {
    return (_LedgerProjectionBuilder(model)..apply(event)).build();
  }
}

class _LedgerProjectionBuilder {
  _LedgerProjectionBuilder([this._previous])
    : primaryAccountId = _previous?.primaryAccountId;

  static final _defaultCategories = Map<String, Category>.unmodifiable({
    for (final category in Category.defaultCategories) category.id: category,
  });

  final LedgerReadModel? _previous;
  String? primaryAccountId;
  Map<String, FinancialAccount>? _accounts;
  Map<String, FinancialTransaction>? _transactions;
  Map<String, Category>? _categories;
  Map<String, TransactionTemplate>? _templates;
  Map<String, FinancialDebt>? _debts;
  Map<String, CategoryBudget>? _budgets;
  Map<String, RecurringObligation>? _obligations;

  Map<String, FinancialAccount> get accounts =>
      _accounts ??= {...?_previous?.accounts};
  Map<String, FinancialTransaction> get transactions =>
      _transactions ??= {...?_previous?.transactions};
  Map<String, Category> get categories =>
      _categories ??= {...(_previous?.categories ?? _defaultCategories)};
  Map<String, TransactionTemplate> get templates =>
      _templates ??= {...?_previous?.templates};
  Map<String, FinancialDebt> get debts => _debts ??= {...?_previous?.debts};
  Map<String, CategoryBudget> get budgets =>
      _budgets ??= {...?_previous?.budgets};
  Map<String, RecurringObligation> get recurringObligations =>
      _obligations ??= {...?_previous?.recurringObligations};

  void apply(EventEnvelope envelope) {
    final payload = envelope.payload;
    final type = envelope.eventType;

    switch (type) {
      // --- الحسابات ---
      case LedgerEventTypes.accountCreated:
        final id = payload['accountId'] as String;
        final isPrimary = (payload['isPrimary'] as bool?) ?? false;
        final account = FinancialAccount(
          id: id,
          name: payload['name'] as String,
          type: AccountType.fromCode(payload['type'] as String?),
          currencyCode: (payload['currencyCode'] as String?) ?? 'SYP',
          openingBalanceQirsh: payload['openingBalanceQirsh'] as int?,
          createdAtUtc: envelope.occurredAtUtc,
          archived: false,
          isPrimary: isPrimary,
        );
        accounts[id] = account;
        if (isPrimary || primaryAccountId == null) {
          primaryAccountId = id;
        }
        break;

      case LedgerEventTypes.accountRenamed:
        final id = payload['accountId'] as String;
        if (accounts.containsKey(id)) {
          accounts[id] = accounts[id]!.copyWith(
            name: payload['newName'] as String,
          );
        }
        break;

      case LedgerEventTypes.accountOpeningBalanceSet:
        final id = payload['accountId'] as String;
        if (accounts.containsKey(id)) {
          final opening = payload['openingBalanceQirsh'] as int?;
          accounts[id] = accounts[id]!.copyWith(
            openingBalanceQirsh: opening,
            clearOpeningBalance: opening == null,
          );
        }
        break;

      case LedgerEventTypes.accountArchived:
        final id = payload['accountId'] as String;
        if (accounts.containsKey(id)) {
          accounts[id] = accounts[id]!.copyWith(archived: true);
          if (primaryAccountId == id) {
            primaryAccountId = null;
          }
        }
        break;

      case LedgerEventTypes.accountRestored:
        final id = payload['accountId'] as String;
        if (accounts.containsKey(id)) {
          accounts[id] = accounts[id]!.copyWith(archived: false);
        }
        break;

      case LedgerEventTypes.defaultAccountChanged:
        final newPrimaryId = payload['accountId'] as String;
        if (accounts.containsKey(newPrimaryId)) {
          primaryAccountId = newPrimaryId;
          // تحديث الحسابات ليكون حساب واحد فقط primary
          for (final entry in accounts.entries) {
            accounts[entry.key] = entry.value.copyWith(
              isPrimary: entry.key == newPrimaryId,
            );
          }
        }
        break;

      // --- المعاملات ---
      case LedgerEventTypes.transactionRecorded:
        final txId = payload['transactionId'] as String;
        final tx = FinancialTransaction(
          id: txId,
          revision: (payload['revision'] as int?) ?? 1,
          type: TransactionType.fromCode(payload['type'] as String?),
          amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
          accountId: payload['accountId'] as String,
          toAccountId: payload['toAccountId'] as String?,
          categoryId: payload['categoryId'] as String?,
          note: payload['note'] as String?,
          occurredAtUtc: DateTime.parse(
            payload['occurredAtUtc'] as String,
          ).toUtc(),
          createdAtUtc: envelope.occurredAtUtc,
          source: TransactionSource.fromCode(payload['source'] as String?),
          spokenOrEnteredAmount: payload['spokenOrEnteredAmount'] as String?,
          enteredCurrencyEra: CurrencyEra.fromCode(
            payload['enteredCurrencyEra'] as String?,
          ),
          conversionRuleVersion:
              (payload['conversionRuleVersion'] as String?) ??
              MoneyAmount.defaultConversionRuleVersion,
          isDeleted: false,
        );
        transactions[txId] = tx;
        break;

      case LedgerEventTypes.transactionAmended:
        final txId = payload['transactionId'] as String;
        final prev = transactions[txId];
        final newRev =
            (payload['revision'] as int?) ?? ((prev?.revision ?? 0) + 1);
        final updatedTx = FinancialTransaction(
          id: txId,
          revision: newRev,
          type: TransactionType.fromCode(payload['type'] as String?),
          amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
          accountId: payload['accountId'] as String,
          toAccountId: payload['toAccountId'] as String?,
          categoryId: payload['categoryId'] as String?,
          note: payload['note'] as String?,
          occurredAtUtc: DateTime.parse(
            payload['occurredAtUtc'] as String,
          ).toUtc(),
          createdAtUtc: prev?.createdAtUtc ?? envelope.occurredAtUtc,
          updatedAtUtc: envelope.occurredAtUtc,
          source: prev?.source ?? TransactionSource.manual,
          spokenOrEnteredAmount: payload['spokenOrEnteredAmount'] as String?,
          enteredCurrencyEra: CurrencyEra.fromCode(
            payload['enteredCurrencyEra'] as String?,
          ),
          conversionRuleVersion:
              (payload['conversionRuleVersion'] as String?) ??
              MoneyAmount.defaultConversionRuleVersion,
          isDeleted: false,
        );
        transactions[txId] = updatedTx;
        break;

      case LedgerEventTypes.transactionVoided:
        final txId = payload['transactionId'] as String;
        if (transactions.containsKey(txId)) {
          transactions[txId] = transactions[txId]!.copyWith(
            isDeleted: true,
            updatedAtUtc: envelope.occurredAtUtc,
          );
        }
        break;

      case LedgerEventTypes.transactionRestored:
        final txId = payload['transactionId'] as String;
        if (transactions.containsKey(txId)) {
          transactions[txId] = transactions[txId]!.copyWith(
            isDeleted: false,
            updatedAtUtc: envelope.occurredAtUtc,
          );
        }
        break;

      // --- التصنيفات ---
      case LedgerEventTypes.categoryCreated:
        final catId = payload['categoryId'] as String;
        categories[catId] = Category(
          id: catId,
          name: payload['name'] as String,
          kind: CategoryKind.fromCode(payload['kind'] as String?),
          iconKey: payload['iconKey'] as String,
          colorToken: payload['colorToken'] as String,
          parentId: payload['parentId'] as String?,
          order: (payload['order'] as int?) ?? 0,
          isBuiltIn: false,
        );
        break;

      case LedgerEventTypes.categoryUpdated:
        final catId = payload['categoryId'] as String;
        if (categories.containsKey(catId)) {
          categories[catId] = categories[catId]!.copyWith(
            name: payload['name'] as String?,
            iconKey: payload['iconKey'] as String?,
            colorToken: payload['colorToken'] as String?,
            order: payload['order'] as int?,
          );
        }
        break;

      case LedgerEventTypes.categoryArchived:
        final catId = payload['categoryId'] as String;
        if (categories.containsKey(catId)) {
          categories[catId] = categories[catId]!.copyWith(archived: true);
        }
        break;

      // --- القوالب ---
      case LedgerEventTypes.templateCreated:
        final tplId = payload['templateId'] as String;
        templates[tplId] = TransactionTemplate(
          id: tplId,
          title: payload['title'] as String,
          type: TransactionType.fromCode(payload['type'] as String?),
          accountId: payload['accountId'] as String,
          toAccountId: payload['toAccountId'] as String?,
          categoryId: payload['categoryId'] as String?,
          amountNewSypQirsh: payload['amountNewSypQirsh'] as int?,
          defaultNote: payload['defaultNote'] as String?,
        );
        break;

      case LedgerEventTypes.templateUpdated:
        final tplId = payload['templateId'] as String;
        if (templates.containsKey(tplId)) {
          templates[tplId] = templates[tplId]!.copyWith(
            title: payload['title'] as String?,
            type: payload['type'] != null
                ? TransactionType.fromCode(payload['type'] as String?)
                : null,
            accountId: payload['accountId'] as String?,
            toAccountId: payload['toAccountId'] as String?,
            categoryId: payload['categoryId'] as String?,
            amountNewSypQirsh: payload['amountNewSypQirsh'] as int?,
            defaultNote: payload['defaultNote'] as String?,
          );
        }
        break;

      case LedgerEventTypes.templateArchived:
        final tplId = payload['templateId'] as String;
        if (templates.containsKey(tplId)) {
          templates[tplId] = templates[tplId]!.copyWith(archived: true);
        }
        break;

      // --- الديون والسلف (Script 04) ---
      case LedgerEventTypes.debtCreated:
        final debtId = payload['debtId'] as String;
        debts[debtId] = FinancialDebt.fromPayload(payload);
        break;

      case LedgerEventTypes.debtPaymentRecorded:
        final debtId = payload['debtId'] as String;
        final existing = debts[debtId];
        if (existing != null) {
          final payment = DebtPayment.fromPayload(payload);
          final updatedPayments = [...existing.payments, payment];
          final newSettled =
              existing.settledAmountNewSypQirsh + payment.amountNewSypQirsh;
          final newStatus = newSettled >= existing.amountNewSypQirsh
              ? DebtStatus.fullySettled
              : DebtStatus.partiallySettled;
          debts[debtId] = existing.copyWith(
            settledAmountNewSypQirsh: newSettled,
            status: newStatus,
            payments: updatedPayments,
          );
        }
        break;

      case LedgerEventTypes.debtAmended:
        final debtId = payload['debtId'] as String;
        final existing = debts[debtId];
        if (existing != null) {
          final newAmount =
              (payload['amountNewSypQirsh'] as int?) ??
              existing.amountNewSypQirsh;
          final newSettled = existing.settledAmountNewSypQirsh;
          final newStatus = newSettled >= newAmount
              ? DebtStatus.fullySettled
              : (newSettled > 0
                    ? DebtStatus.partiallySettled
                    : DebtStatus.open);
          debts[debtId] = existing.copyWith(
            revision: (payload['revision'] as int?) ?? (existing.revision + 1),
            contactName:
                (payload['contactName'] as String?) ?? existing.contactName,
            amountNewSypQirsh: newAmount,
            currencyEra: payload['currencyEra'] != null
                ? CurrencyEra.fromCode(payload['currencyEra'] as String?)
                : existing.currencyEra,
            accountId: payload.containsKey('accountId')
                ? payload['accountId'] as String?
                : existing.accountId,
            clearAccountId:
                payload.containsKey('accountId') &&
                payload['accountId'] == null,
            dueDateUtc: payload.containsKey('dueDateUtc')
                ? (payload['dueDateUtc'] != null
                      ? DateTime.parse(payload['dueDateUtc'] as String).toUtc()
                      : null)
                : existing.dueDateUtc,
            clearDueDate:
                payload.containsKey('dueDateUtc') &&
                payload['dueDateUtc'] == null,
            note: payload.containsKey('note')
                ? payload['note'] as String?
                : existing.note,
            status: newStatus,
          );
        }
        break;

      case LedgerEventTypes.debtVoided:
        final debtId = payload['debtId'] as String;
        final existing = debts[debtId];
        if (existing != null) {
          debts[debtId] = existing.copyWith(isDeleted: true);
        }
        break;

      // --- الميزانيات (Script 04) ---
      case LedgerEventTypes.budgetCreated:
      case LedgerEventTypes.budgetUpdated:
        final budgetId = payload['budgetId'] as String;
        budgets[budgetId] = CategoryBudget.fromPayload(payload);
        break;

      case LedgerEventTypes.budgetArchived:
        final budgetId = payload['budgetId'] as String;
        final existing = budgets[budgetId];
        if (existing != null) {
          budgets[budgetId] = existing.copyWith(archived: true);
        }
        break;

      // --- الالتزامات المتكررة (Script 04) ---
      case LedgerEventTypes.recurringObligationCreated:
      case LedgerEventTypes.recurringObligationUpdated:
        final obligationId = payload['obligationId'] as String;
        recurringObligations[obligationId] = RecurringObligation.fromPayload(
          payload,
        );
        break;

      case LedgerEventTypes.recurringObligationArchived:
        final obligationId = payload['obligationId'] as String;
        final existing = recurringObligations[obligationId];
        if (existing != null) {
          recurringObligations[obligationId] = existing.copyWith(
            archived: true,
          );
        }
        break;
    }
  }

  LedgerReadModel build() {
    return LedgerReadModel(
      accounts: _snapshot(_accounts, _previous?.accounts),
      transactions: _snapshot(_transactions, _previous?.transactions),
      categories: _snapshot(
        _categories,
        _previous?.categories ?? _defaultCategories,
      ),
      templates: _snapshot(_templates, _previous?.templates),
      primaryAccountId: primaryAccountId,
      debts: _snapshot(_debts, _previous?.debts),
      budgets: _snapshot(_budgets, _previous?.budgets),
      recurringObligations: _snapshot(
        _obligations,
        _previous?.recurringObligations,
      ),
    );
  }

  Map<String, T> _snapshot<T>(
    Map<String, T>? changed,
    Map<String, T>? previous,
  ) => changed == null
      ? previous ?? const <String, Never>{}
      : UnmodifiableMapView(changed);
}
