/// ثوابت أسماء الأحداث المالية والتشغيلية المعتمدة في LocalEventStore
class LedgerEventTypes {
  const LedgerEventTypes._();

  // الحسابات
  static const String accountCreated = 'AccountCreated';
  static const String accountRenamed = 'AccountRenamed';
  static const String accountOpeningBalanceSet = 'AccountOpeningBalanceSet';
  static const String accountArchived = 'AccountArchived';
  static const String accountRestored = 'AccountRestored';
  static const String defaultAccountChanged = 'DefaultAccountChanged';

  // المعاملات المالية
  static const String transactionRecorded = 'TransactionRecorded';
  static const String transactionAmended = 'TransactionAmended';
  static const String transactionVoided = 'TransactionVoided';
  static const String transactionRestored = 'TransactionRestored';

  // التصنيفات
  static const String categoryCreated = 'CategoryCreated';
  static const String categoryUpdated = 'CategoryUpdated';
  static const String categoryArchived = 'CategoryArchived';

  // القوالب
  static const String templateCreated = 'TemplateCreated';
  static const String templateUpdated = 'TemplateUpdated';
  static const String templateArchived = 'TemplateArchived';

  // الديون والسلف (Script 04)
  static const String debtCreated = 'DebtCreated';
  static const String debtPaymentRecorded = 'DebtPaymentRecorded';
  static const String debtAmended = 'DebtAmended';
  static const String debtVoided = 'DebtVoided';

  // الميزانيات (Script 04)
  static const String budgetCreated = 'BudgetCreated';
  static const String budgetUpdated = 'BudgetUpdated';
  static const String budgetArchived = 'BudgetArchived';

  // الالتزامات المتكررة (Script 04)
  static const String recurringObligationCreated = 'RecurringObligationCreated';
  static const String recurringObligationUpdated = 'RecurringObligationUpdated';
  static const String recurringObligationArchived =
      'RecurringObligationArchived';

  static const supportedV1 = {
    accountCreated,
    accountRenamed,
    accountOpeningBalanceSet,
    accountArchived,
    accountRestored,
    defaultAccountChanged,
    transactionRecorded,
    transactionAmended,
    transactionVoided,
    transactionRestored,
    categoryCreated,
    categoryUpdated,
    categoryArchived,
    templateCreated,
    templateUpdated,
    templateArchived,
    debtCreated,
    debtPaymentRecorded,
    debtAmended,
    debtVoided,
    budgetCreated,
    budgetUpdated,
    budgetArchived,
    recurringObligationCreated,
    recurringObligationUpdated,
    recurringObligationArchived,
  };
}
