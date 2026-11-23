import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_icons.dart';
import '../../obligations/data/obligation_payments.dart';
import '../../obligations/domain/obligation_schedule.dart';
import '../../obligations/domain/recurring_obligation.dart';
import '../data/event_sourced_transactions_repository.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_rules.dart';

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
      isScrollControlled: true,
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

    final parsedMoney = MoneyParser.tryParseNewSyp(amountText);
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
        final amountUnchanged = tx.amountNewSypQirsh == parsedMoney.newSypQirsh;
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
              : CurrencyEra.newEra,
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
          enteredCurrencyEra: CurrencyEra.newEra,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    if (_paymentIncomplete) {
      return PopScope(
        canPop: !_isSaving,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'حُفظ المصروف وتعذّر تعليم الالتزام كمدفوع. يمكنك إكمال التعليم من هنا أو من بطاقة الالتزام.',
                ),
                const SizedBox(height: AppSpacing.s12),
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
      );
    }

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
            final activeAccounts = model.activeAccounts;
            final primaryAcc = model.primaryAccount;
            final previousSource =
                model.accounts[widget.initialTransaction?.accountId];
            final previousDestination =
                model.accounts[widget.initialTransaction?.toAccountId];
            final sources = [
              ...activeAccounts,
              if (previousSource?.archived == true) previousSource!,
            ];

            _selectedAccountId ??=
                (primaryAcc?.archived == false ? primaryAcc?.id : null) ??
                (activeAccounts.isNotEmpty ? activeAccounts.first.id : null);
            final destinations = [
              ...activeAccounts,
              if (previousDestination?.archived == true) previousDestination!,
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
            final previewAmount = MoneyParser.tryParseNewSyp(txt);

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.s20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isObligationPayment
                              ? 'تسجيل دفع الالتزام'
                              : (_isEditing
                                    ? 'تعديل الحركة المالية'
                                    : 'إضافة حركة مالية'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  if (!_isObligationPayment)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: AppRadius.br16,
                      ),
                      child: Row(
                        children: [
                          _buildTypeSegment(
                            title: 'مصروف',
                            type: TransactionType.expense,
                            theme: theme,
                          ),
                          _buildTypeSegment(
                            title: 'دخل',
                            type: TransactionType.income,
                            theme: theme,
                          ),
                          _buildTypeSegment(
                            title: 'تحويل',
                            type: TransactionType.transfer,
                            theme: theme,
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.s16),

                  TextField(
                    controller: _amountController,
                    autofocus: !_isEditing,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      labelText: 'المبلغ بالليرة الجديدة',
                      hintText: '0',
                      suffixText: 'ل.س',
                      errorText:
                          _amountError ??
                          (txt.isNotEmpty && previewAmount?.isPositive != true
                              ? 'أدخل مبلغاً موجباً صالحاً'
                              : null),
                      border: OutlineInputBorder(borderRadius: AppRadius.br16),
                    ),
                    onChanged: (_) {
                      setState(() => _amountError = null);
                    },
                  ),

                  if (previewAmount != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'يعادل ${MoneyFormatter.format(amount: previewAmount, era: CurrencyEra.oldEra, spellOutCurrency: true)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s16),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedType == TransactionType.transfer
                                  ? 'من حساب (المصدر)'
                                  : 'الحساب',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: AppRadius.br16,
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  value:
                                      sources.any(
                                        (acc) => acc.id == _selectedAccountId,
                                      )
                                      ? _selectedAccountId
                                      : null,
                                  items: sources.map((acc) {
                                    return DropdownMenuItem(
                                      value: acc.id,
                                      child: Text(
                                        acc.archived
                                            ? '${acc.name} (مؤرشف)'
                                            : acc.name,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) => setState(() {
                                    _selectedAccountId = val;
                                    if (val == _selectedToAccountId) {
                                      _selectedToAccountId = null;
                                    }
                                  }),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_selectedType == TransactionType.transfer) ...[
                        const SizedBox(width: AppSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'إلى حساب (الوجهة)',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                  borderRadius: AppRadius.br16,
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value:
                                        destinations.any(
                                          (acc) =>
                                              acc.id == _selectedToAccountId,
                                        )
                                        ? _selectedToAccountId
                                        : null,
                                    hint: const Text('اختر حساباً'),
                                    items: destinations.map((acc) {
                                      return DropdownMenuItem(
                                        value: acc.id,
                                        child: Text(
                                          acc.archived
                                              ? '${acc.name} (مؤرشف)'
                                              : acc.name,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) => setState(
                                      () => _selectedToAccountId = val,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (retainsArchivedAccount) ...[
                    const SizedBox(height: AppSpacing.s8),
                    const Text(
                      'تحتفظ هذه الحركة بحساب مؤرشف من التسجيل الأصلي.',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s16),

                  if (_selectedType != TransactionType.transfer) ...[
                    Text(
                      'التصنيف',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 48,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: availableCategories.length,
                        separatorBuilder: (ctx, i) => const SizedBox(width: 8),
                        itemBuilder: (ctx, i) {
                          final cat = availableCategories[i];
                          final isSelected = cat.id == _selectedCategoryId;
                          final color = CategoryIcons.getColor(
                            cat.colorToken,
                            theme,
                          );

                          return InkWell(
                            onTap: () =>
                                setState(() => _selectedCategoryId = cat.id),
                            borderRadius: AppRadius.br12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? color.withValues(alpha: 0.18)
                                    : theme.colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.3),
                                border: Border.all(
                                  color: isSelected
                                      ? color
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                                borderRadius: AppRadius.br12,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CategoryIcons.getIcon(cat.iconKey),
                                    size: 18,
                                    color: color,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    cat.archived
                                        ? '${cat.name} (مؤرشف)'
                                        : cat.name,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: isSelected ? color : null,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s16),
                  ],

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                          ),
                          label: Text(
                            '${_selectedDate.year}/${_selectedDate.month}/${_selectedDate.day}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const RoundedRectangleBorder(
                              borderRadius: AppRadius.br16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  TextField(
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة (اختياري)',
                      hintText: 'تفاصيل إضافية...',
                      border: OutlineInputBorder(borderRadius: AppRadius.br16),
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
                  const SizedBox(height: AppSpacing.s12),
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

  Widget _buildTypeSegment({
    required String title,
    required TransactionType type,
    required ThemeData theme,
  }) {
    final isSelected = _selectedType == type;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedType = type;
            _selectedCategoryId = null;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
            borderRadius: AppRadius.br12,
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: isSelected ? theme.colorScheme.onPrimary : null,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
