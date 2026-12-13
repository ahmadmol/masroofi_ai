import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/app_typography.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../accounts/domain/financial_account.dart';
import '../../accounts/presentation/account_editor_sheet.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_icons.dart';
import '../../obligations/data/obligation_payments.dart';
import '../../obligations/domain/obligation_schedule.dart';
import '../../obligations/domain/recurring_obligation.dart';
import '../data/event_sourced_transactions_repository.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_rules.dart';
import 'widgets/history_dates.dart';

/// شاشة إضافة حركة مالية يدوية (مصروف | دخل | تحويل)
class TransactionEditorScreen extends ConsumerStatefulWidget {
  const TransactionEditorScreen({
    super.key,
    this.initialTransaction,
    this.initialType = TransactionType.expense,
    this.initialAccountId,
    this.initialCategoryId,
    this.initialDate,
    this.initialAmount,
    this.initialCurrencyEra = CurrencyEra.newEra,
    this.paymentObligation,
  });

  final FinancialTransaction? initialTransaction;
  final TransactionType initialType;
  final String? initialAccountId;
  final String? initialCategoryId;
  final DateTime? initialDate;
  final MoneyAmount? initialAmount;
  final CurrencyEra initialCurrencyEra;
  final RecurringObligation? paymentObligation;

  static Future<void> show(
    BuildContext context, {
    FinancialTransaction? initialTransaction,
    TransactionType initialType = TransactionType.expense,
    String? initialAccountId,
    String? initialCategoryId,
    DateTime? initialDate,
    MoneyAmount? initialAmount,
    CurrencyEra initialCurrencyEra = CurrencyEra.newEra,
    RecurringObligation? paymentObligation,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      backgroundColor: Colors.transparent,
      enableDrag: paymentObligation == null,
      isDismissible: paymentObligation == null,
      builder: (ctx) => TransactionEditorScreen(
        initialTransaction: initialTransaction,
        initialType: initialType,
        initialAccountId: initialAccountId,
        initialCategoryId: initialCategoryId,
        initialDate: initialDate,
        initialAmount: initialAmount,
        initialCurrencyEra: initialCurrencyEra,
        paymentObligation: paymentObligation,
      ),
    );
  }

  @override
  ConsumerState<TransactionEditorScreen> createState() =>
      _TransactionEditorScreenState();
}

class _TransactionEditorScreenState
    extends ConsumerState<TransactionEditorScreen> {
  late TransactionType _selectedType;
  late CurrencyEra _currency;
  late DateTime _selectedDate;
  late final DateTime _paymentOpenedAt;
  late final String _editorSessionId = const Uuid().v4();

  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  String? _selectedAccountId;
  String? _selectedToAccountId;
  String? _selectedCategoryId;

  String? _amountError;
  bool _isSaving = false;
  bool _paymentIncomplete = false;

  bool get _isEditing => widget.initialTransaction != null;
  bool get _isObligationPayment => widget.paymentObligation != null;

  @override
  void initState() {
    super.initState();
    final tx = widget.initialTransaction;
    _currency =
        tx?.displayCurrency ??
        CurrencyEra.forCurrency(widget.initialCurrencyEra.currencyCode);
    _selectedType = _isObligationPayment
        ? TransactionType.expense
        : tx?.type ?? widget.initialType;
    _paymentOpenedAt = DateTime.now();
    _selectedDate =
        tx?.occurredAtUtc.toLocal() ?? widget.initialDate ?? _paymentOpenedAt;

    final initialAmount = tx?.amount ?? widget.initialAmount;
    if (initialAmount != null) {
      _amountController.text = MoneyFormatter.format(
        amount: initialAmount,
        includeCurrency: false,
      ).replaceAll(',', '');
    }
    if (tx != null) {
      _noteController.text = tx.note ?? '';
      _selectedAccountId = tx.accountId;
      _selectedToAccountId = tx.toAccountId;
      _selectedCategoryId = tx.categoryId;
    } else {
      _noteController.text = widget.paymentObligation?.title ?? '';
      _selectedAccountId = widget.initialAccountId;
      _selectedCategoryId = widget.initialCategoryId;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (mounted && picked != null) {
      final time = TimeOfDay.fromDateTime(_selectedDate);
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          time.hour,
          time.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final obligation = widget.paymentObligation;
    if (obligation != null && _paymentIncomplete) {
      setState(() => _isSaving = true);
      try {
        final payments = ref.read(obligationPaymentsProvider);
        await payments.resume(
          obligation.id,
          ObligationSchedule(obligation).periodKey(_paymentOpenedAt),
        );
        _showSaved();
      } catch (_) {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تعذّر إكمال تعليم الدفع. راجع سجل الحركات.'),
            ),
          );
        }
      }
      return;
    }

    final amountText = _amountController.text.trim();
    if (amountText.isEmpty) {
      setState(() => _amountError = 'يرجى إدخال المبلغ');
      return;
    }

    final parsedMoney = MoneyParser.tryParseForCurrency(amountText, _currency);
    if (parsedMoney == null || parsedMoney.isZero || parsedMoney.isNegative) {
      setState(() => _amountError = 'يرجى إدخال مبلغ موجب صالح');
      return;
    }

    final ledger = ref.read(ledgerReadModelProvider).asData?.value;
    if (ledger == null) return;
    final transfer = _selectedType == TransactionType.transfer;
    try {
      TransactionRules.validate(
        ledger: ledger,
        type: _selectedType,
        amount: parsedMoney.newSypQirsh,
        enteredCurrencyEra: _currency,
        accountId: _selectedAccountId,
        destinationId: transfer ? _selectedToAccountId : null,
        categoryId: transfer ? null : _selectedCategoryId,
        original: widget.initialTransaction,
      );
      setState(() => _isSaving = true);
      final repo = ref.read(transactionsRepositoryProvider);

      if (obligation != null) {
        final note = _noteController.text.trim();
        await ref
            .read(obligationPaymentsProvider)
            .record(
              obligation: obligation,
              openedAt: _paymentOpenedAt,
              occurredAt: _selectedDate,
              accountId: _selectedAccountId!,
              categoryId: _selectedCategoryId,
              amountQirsh: parsedMoney.newSypQirsh,
              note: note.isEmpty ? null : note,
              amountText: amountText,
              enteredEra: CurrencyEra.newEra,
            );
      } else if (_isEditing) {
        final tx = widget.initialTransaction!;
        final amountUnchanged =
            tx.amountNewSypQirsh == parsedMoney.newSypQirsh &&
            tx.currencyCode == _currency.currencyCode;
        await repo.amendTransaction(
          transactionId: tx.id,
          revision: tx.revision,
          type: _selectedType,
          amountNewSypQirsh: parsedMoney.newSypQirsh,
          accountId: _selectedAccountId!,
          toAccountId: _selectedType == TransactionType.transfer
              ? _selectedToAccountId
              : null,
          categoryId: _selectedType != TransactionType.transfer
              ? _selectedCategoryId
              : null,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          occurredAtUtc: _selectedDate.toUtc(),
          spokenOrEnteredAmount: amountUnchanged
              ? tx.spokenOrEnteredAmount
              : amountText,
          enteredCurrencyEra: amountUnchanged
              ? tx.enteredCurrencyEra
              : _currency,
          idempotencyKey:
              'form:amend:${tx.id}:rev:${tx.revision + 1}:$_editorSessionId',
        );
      } else {
        await repo.recordTransaction(
          type: _selectedType,
          amountNewSypQirsh: parsedMoney.newSypQirsh,
          accountId: _selectedAccountId!,
          toAccountId: _selectedType == TransactionType.transfer
              ? _selectedToAccountId
              : null,
          categoryId: _selectedType != TransactionType.transfer
              ? _selectedCategoryId
              : null,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
          occurredAtUtc: _selectedDate.toUtc(),
          spokenOrEnteredAmount: amountText,
          enteredCurrencyEra: _currency,
          idempotencyKey: 'form:record:$_editorSessionId',
        );
      }

      _showSaved();
    } on ObligationPaymentIncomplete {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _paymentIncomplete = true;
      });
    } on ObligationPaymentPeriodException {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اختر تاريخ دفع في دورة الالتزام الحالية.'),
        ),
      );
    } on TransactionValidationFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        if (failure.field == TransactionField.amount) {
          _amountError = failure.userMessage;
        }
      });
      if (failure.field != TransactionField.amount) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ الحركة. حاول مرة أخرى.')),
        );
      }
    }
  }

  void _showSaved() {
    if (!mounted) return;
    Navigator.of(context).pop();
    final message = _isObligationPayment
        ? 'تم حفظ المصروف وتعليم الالتزام كمدفوع'
        : (_isEditing ? 'تم تعديل الحركة بنجاح' : 'تم حفظ الحركة بنجاح');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDate),
    );
    if (mounted && picked != null) {
      setState(() {
        _selectedDate = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    if (_paymentIncomplete) {
      return PopScope(
        canPop: !_isSaving,
        child: Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.r28),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppIconTile(
                    icon: Icons.warning_amber_rounded,
                    color: f.warning,
                    size: 52,
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  const Text(
                    'حُفظ المصروف وتعذّر تعليم الالتزام كمدفوع. يمكنك إكمال التعليم من هنا أو من بطاقة الالتزام.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppButton.filled(
                    label: 'أكمل تعليم الدفع',
                    isLoading: _isSaving,
                    onPressed: _save,
                  ),
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final typeColor = switch (_selectedType) {
      TransactionType.expense => f.expense,
      TransactionType.income => f.income,
      TransactionType.transfer => f.transfer,
    };

    final editor = Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.r28),
        ),
      ),
      child: SafeArea(
        top: false,
        child: ledgerAsync.when(
          loading: () => const SizedBox(
            height: 250,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(ledgerReadModelProvider),
          ),
          data: (model) {
            final activeAccounts = model.activeAccounts
                .where((a) => a.currencyCode == _currency.currencyCode)
                .toList();
            final primaryAcc = model.primaryAccount;
            if (model.accounts[_selectedAccountId]?.currencyCode !=
                _currency.currencyCode) {
              _selectedAccountId = null;
            }
            final previousSource =
                model.accounts[widget.initialTransaction?.accountId];
            final previousDestination =
                model.accounts[widget.initialTransaction?.toAccountId];
            final sources = [
              ...activeAccounts,
              if (previousSource?.archived == true &&
                  previousSource?.currencyCode == _currency.currencyCode)
                previousSource!,
            ];

            _selectedAccountId ??=
                (primaryAcc?.archived == false &&
                        primaryAcc?.currencyCode == _currency.currencyCode
                    ? primaryAcc?.id
                    : null) ??
                (activeAccounts.isNotEmpty ? activeAccounts.first.id : null);
            final destinations = [
              ...activeAccounts,
              if (previousDestination?.archived == true &&
                  previousDestination?.currencyCode == _currency.currencyCode)
                previousDestination!,
            ].where((account) => account.id != _selectedAccountId).toList();
            final retainsArchivedAccount =
                model.accounts[_selectedAccountId]?.archived == true ||
                (_selectedType == TransactionType.transfer &&
                    model.accounts[_selectedToAccountId]?.archived == true);

            final targetKind = _selectedType == TransactionType.income
                ? CategoryKind.income
                : CategoryKind.expense;
            final availableCategories = model.getActiveCategories(targetKind);
            final originalCategory =
                model.categories[widget.initialTransaction?.categoryId];
            if (originalCategory?.archived == true &&
                originalCategory?.kind == targetKind &&
                originalCategory?.id == _selectedCategoryId) {
              availableCategories.add(originalCategory!);
            }

            if (_selectedType != TransactionType.transfer &&
                _selectedCategoryId == null &&
                availableCategories.isNotEmpty) {
              _selectedCategoryId = availableCategories.first.id;
            }

            final txt = _amountController.text.trim();
            final previewAmount = MoneyParser.tryParseForCurrency(
              txt,
              _currency,
            );
            final isTransfer = _selectedType == TransactionType.transfer;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16,
                AppSpacing.s12,
                AppSpacing.s16,
                AppSpacing.s20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outlineVariant,
                        borderRadius: AppRadius.brPill,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _isObligationPayment
                              ? 'تسجيل دفع الالتزام'
                              : (_isEditing
                                    ? 'تعديل الحركة المالية'
                                    : 'إضافة حركة مالية'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s8),

                  if (!_isObligationPayment) ...[
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: AppRadius.br16,
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          _buildTypeSegment(
                            title: 'مصروف',
                            icon: Icons.north_east_rounded,
                            type: TransactionType.expense,
                            theme: theme,
                          ),
                          _buildTypeSegment(
                            title: 'دخل',
                            icon: Icons.south_west_rounded,
                            type: TransactionType.income,
                            theme: theme,
                          ),
                          _buildTypeSegment(
                            title: 'تحويل',
                            icon: Icons.swap_horiz_rounded,
                            type: TransactionType.transfer,
                            theme: theme,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                  ],

                  if (!_isObligationPayment) ...[
                    SegmentedButton<CurrencyEra>(
                      segments: const [
                        ButtonSegment(
                          value: CurrencyEra.newEra,
                          label: Text('ليرة سورية جديدة'),
                        ),
                        ButtonSegment(
                          value: CurrencyEra.usd,
                          label: Text('دولار'),
                        ),
                      ],
                      selected: {_currency},
                      onSelectionChanged: _isSaving
                          ? null
                          : (values) => setState(() {
                              if (_currency == values.single) return;
                              _currency = values.single;
                              _selectedAccountId = null;
                              _selectedToAccountId = null;
                            }),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                  ],

                  // المبلغ الكبير بلون نوع الحركة.
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.s16,
                      AppSpacing.s12,
                      AppSpacing.s16,
                      AppSpacing.s12,
                    ),
                    borderColor: typeColor.withValues(alpha: 0.3),
                    child: Column(
                      children: [
                        TextField(
                          controller: _amountController,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: AppTypography.moneyHero.copyWith(
                            color: typeColor,
                          ),
                          decoration: InputDecoration(
                            labelText: _currency == CurrencyEra.usd
                                ? 'المبلغ بالدولار الأمريكي'
                                : 'المبلغ بالليرة الجديدة',
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            floatingLabelAlignment:
                                FloatingLabelAlignment.center,
                            labelStyle: theme.textTheme.labelMedium?.copyWith(
                              color: f.textMuted,
                            ),
                            hintText: '0',
                            hintStyle: AppTypography.moneyHero.copyWith(
                              color: f.textFaint,
                            ),
                            suffixText: _currency.abbreviation,
                            suffixStyle: theme.textTheme.titleMedium?.copyWith(
                              color: typeColor,
                            ),
                            errorText:
                                _amountError ??
                                (txt.isNotEmpty &&
                                        previewAmount?.isPositive != true
                                    ? 'أدخل مبلغاً موجباً صالحاً'
                                    : null),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            filled: false,
                          ),
                          onChanged: (_) {
                            setState(() => _amountError = null);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s16),

                  _sectionLabel(
                    theme,
                    isTransfer ? 'من حساب (المصدر)' : 'الحساب',
                  ),
                  if (sources.isEmpty)
                    OutlinedButton.icon(
                      onPressed: () => AccountEditorSheet.show(
                        context,
                        presetCurrency: _currency,
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('أضف حساباً بهذه العملة'),
                    ),
                  _accountChips(
                    accounts: sources,
                    selectedId: _selectedAccountId,
                    onSelected: (val) => setState(() {
                      _selectedAccountId = val;
                      if (val == _selectedToAccountId) {
                        _selectedToAccountId = null;
                      }
                    }),
                  ),
                  if (isTransfer) ...[
                    const SizedBox(height: AppSpacing.s12),
                    _sectionLabel(theme, 'إلى حساب (الوجهة)'),
                    if (destinations.isEmpty)
                      Text(
                        'أضف حساباً آخر لتتمكن من التحويل.',
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      _accountChips(
                        accounts: destinations,
                        selectedId: _selectedToAccountId,
                        onSelected: (val) =>
                            setState(() => _selectedToAccountId = val),
                      ),
                  ],
                  if (retainsArchivedAccount) ...[
                    const SizedBox(height: AppSpacing.s8),
                    const AppStatusBadge(
                      label: 'تحتفظ هذه الحركة بحساب مؤرشف من التسجيل الأصلي.',
                      tone: BadgeTone.warning,
                      icon: Icons.archive_outlined,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s16),

                  if (!isTransfer) ...[
                    _sectionLabel(theme, 'التصنيف'),
                    _categoryGrid(theme, availableCategories),
                    const SizedBox(height: AppSpacing.s16),
                  ],

                  _sectionLabel(theme, 'التاريخ والوقت'),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _pillButton(
                          theme: theme,
                          icon: Icons.calendar_today_rounded,
                          label: HistoryDates.dayLabel(_selectedDate),
                          onTap: _pickDate,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        flex: 2,
                        child: _pillButton(
                          theme: theme,
                          icon: Icons.schedule_rounded,
                          label: HistoryDates.time(_selectedDate),
                          onTap: _pickTime,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  TextField(
                    controller: _noteController,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'ملاحظة (اختياري)',
                      hintText: 'مثلاً: غداء مع الشباب',
                      prefixIcon: const Icon(Icons.notes_rounded),
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      border: const OutlineInputBorder(
                        borderRadius: AppRadius.br12,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: AppRadius.br12,
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s20),

                  AppButton.filled(
                    isFullWidth: true,
                    label: _isSaving
                        ? 'جارٍ الحفظ...'
                        : (_isObligationPayment
                              ? 'تأكيد تسجيل الدفع'
                              : (_isEditing
                                    ? 'حفظ التعديلات'
                                    : 'تأكيد وحفظ الحركة')),
                    onPressed: _isSaving || previewAmount?.isPositive != true
                        ? null
                        : _save,
                  ),
                  const SizedBox(height: AppSpacing.s8),
                ],
              ),
            );
          },
        ),
      ),
    );
    return _isObligationPayment
        ? PopScope(canPop: !_isSaving, child: editor)
        : editor;
  }

  Widget _sectionLabel(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
    child: Text(
      text,
      style: theme.textTheme.labelMedium?.copyWith(
        color: context.finance.textMuted,
      ),
    ),
  );

  Widget _pillButton({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.br12,
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.br12,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s12,
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountChips({
    required List<FinancialAccount> accounts,
    required String? selectedId,
    required ValueChanged<String> onSelected,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      spacing: AppSpacing.s8,
      runSpacing: AppSpacing.s8,
      children: [
        for (final acc in accounts)
          Builder(
            builder: (context) {
              final selected = acc.id == selectedId;
              return Material(
                color: selected ? context.finance.surfaceMint : scheme.surface,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 1.4 : 1,
                  ),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelected(acc.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s12,
                      vertical: AppSpacing.s8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.account_balance_wallet_outlined,
                          size: 16,
                          color: selected
                              ? scheme.primary
                              : context.finance.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Flexible(
                          child: Text(
                            acc.archived ? '${acc.name} (مؤرشف)' : acc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: selected ? scheme.primary : null,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _categoryGrid(ThemeData theme, List<Category> categories) {
    if (categories.isEmpty) {
      return Text(
        'لا توجد تصنيفات متاحة لهذا النوع.',
        style: theme.textTheme.bodySmall,
      );
    }
    // ارتفاع ثابت يتسع لسطرين من الاسم مع تكبير الخط.
    final tileHeight =
        64 + MediaQuery.textScalerOf(context).scale(2 * 16).toDouble();
    return GridView(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: AppSpacing.s8,
        crossAxisSpacing: AppSpacing.s8,
        mainAxisExtent: tileHeight,
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        for (final cat in categories)
          Builder(
            builder: (context) {
              final isSelected = cat.id == _selectedCategoryId;
              final color = CategoryIcons.getColor(cat.colorToken, theme);
              return Material(
                color: isSelected
                    ? color.withValues(alpha: 0.12)
                    : theme.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.br16,
                  side: BorderSide(
                    color: isSelected
                        ? color
                        : theme.colorScheme.outlineVariant,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: InkWell(
                  borderRadius: AppRadius.br16,
                  onTap: () => setState(() => _selectedCategoryId = cat.id),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.s6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIconTile(
                          icon: CategoryIcons.getIcon(cat.iconKey),
                          color: color,
                          size: 38,
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Text(
                          cat.archived ? '${cat.name} (مؤرشف)' : cat.name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isSelected
                                ? color
                                : theme.colorScheme.onSurface,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildTypeSegment({
    required String title,
    required IconData icon,
    required TransactionType type,
    required ThemeData theme,
  }) {
    final isSelected = _selectedType == type;
    final f = context.finance;
    final (Color fg, Color bg) = switch (type) {
      TransactionType.expense => (f.expense, f.expenseSoft),
      TransactionType.income => (f.income, f.incomeSoft),
      TransactionType.transfer => (f.transfer, f.transferSoft),
    };

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _selectedType = type;
              _selectedCategoryId = null;
            });
          },
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            curve: AppMotion.curveDefault,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? bg : theme.colorScheme.surface,
              borderRadius: AppRadius.br12,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: isSelected ? fg : f.textMuted),
                  const SizedBox(width: AppSpacing.s4),
                  Text(
                    title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: isSelected ? fg : f.textMuted,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
