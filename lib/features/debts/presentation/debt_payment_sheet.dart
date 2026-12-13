import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../accounts/presentation/money_hub_widgets.dart';
import '../data/debts_repository.dart';
import '../domain/financial_debt.dart';

/// نافذة سداد دفعة دين (جزئية أو كلية)
class DebtPaymentSheet extends ConsumerStatefulWidget {
  const DebtPaymentSheet({super.key, required this.debt});

  final FinancialDebt debt;

  static Future<void> show(BuildContext context, FinancialDebt debt) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtPaymentSheet(debt: debt),
    );
  }

  @override
  ConsumerState<DebtPaymentSheet> createState() => _DebtPaymentSheetState();
}

class _DebtPaymentSheetState extends ConsumerState<DebtPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _sessionId = const Uuid().v4();

  String? _selectedAccountId;
  DateTime _paidDate = DateTime.now();
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedAccountId = widget.debt.accountId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _fillFullRemaining() {
    final remainingQirsh = widget.debt.remainingAmountNewSypQirsh;
    _amountController.text = MoneyFormatter.format(
      amount: MoneyAmount.fromQirsh(remainingQirsh),
      includeCurrency: false,
    ).replaceAll(',', '');
    setState(() {
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final parsedAmount = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    );
    final parsedQirsh = parsedAmount?.newSypQirsh;

    if (parsedQirsh == null || parsedQirsh <= 0) {
      setState(() {
        _errorMessage = 'يرجى إدخال مبلغ سداد صالح أكبر من الصفر';
      });
      return;
    }

    // التحقق الصارم من عدم تجاوز المبلغ المتبقي
    if (parsedQirsh > widget.debt.remainingAmountNewSypQirsh) {
      setState(() {
        _errorMessage =
            'مبلغ السداد يتجاوز الرصيد المتبقي للدين (${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(widget.debt.remainingAmountNewSypQirsh))})';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(debtsRepositoryProvider);
      await repo.recordPayment(
        debtId: widget.debt.id,
        amountNewSypQirsh: parsedQirsh,
        paidAtUtc: _paidDate.toUtc(),
        accountId: _selectedAccountId,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        idempotencyKey: 'form:pay:${widget.debt.id}:$_sessionId',
      );

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تسجيل دفعة السداد بنجاح')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = FailureMessages.forUser(
            e,
            fallback: 'تعذّر حفظ الدفعة. راجع حالة الدين وحاول مجدداً.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    const preferredEra = CurrencyEra.newEra;
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final activeAccounts =
        ledgerModel?.activeAccounts
            .where((a) => a.currencyCode == 'SYP')
            .toList() ??
        [];

    final debt = widget.debt;
    final isLend = debt.type == DebtType.lend;
    final tone = isLend ? f.income : f.expense;

    return HubSheetFrame(
      title: isLend
          ? 'استلام دفعة من ${debt.contactName}'
          : 'سداد دفعة إلى ${debt.contactName}',
      subtitle: isLend
          ? 'رجّعلك جزء من المبلغ أو كله'
          : 'رجّعت جزء من الدين أو كله',
      icon: isLend ? Icons.south_west_rounded : Icons.north_east_rounded,
      iconColor: tone,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ملخص المتبقي والتقدم
            Container(
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: isLend ? f.incomeSoft : f.expenseSoft,
                borderRadius: AppRadius.br16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'المتبقي',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: tone,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      AmountText(
                        amount: MoneyAmount.fromQirsh(
                          debt.remainingAmountNewSypQirsh,
                        ),
                        era: preferredEra,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: tone,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  AppProgressBar(
                    value: debt.settlementPercentage,
                    height: 6,
                    color: tone,
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: _fillFullRemaining,
                      style: TextButton.styleFrom(
                        foregroundColor: tone,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: const Text('سداد كامل'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'مبلغ الدفعة',
                suffixText: 'ل.س',
                hintText: '0.00',
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'يرجى إدخال المبلغ';
                }
                final qirsh = MoneyParser.tryParseNewSyp(value)?.newSypQirsh;
                if (qirsh == null || qirsh <= 0) {
                  return 'مبلغ غير صالح';
                }
                if (qirsh > debt.remainingAmountNewSypQirsh) {
                  return 'أكبر من المتبقي';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.s16),

            DropdownButtonFormField<String?>(
              initialValue: _selectedAccountId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: isLend
                    ? 'دخلت الدفعة على حساب (اختياري)'
                    : 'طلعت الدفعة من حساب (اختياري)',
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
                helperText: isLend
                    ? 'عند التحديد يزيد رصيد الحساب بمبلغ الدفعة'
                    : 'عند التحديد ينقص رصيد الحساب بمبلغ الدفعة',
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('بدون ربط بحساب نقدي'),
                ),
                ...activeAccounts.map((a) {
                  return DropdownMenuItem(
                    value: a.id,
                    child: Text('${a.name} (${a.type.displayName})'),
                  );
                }),
              ],
              onChanged: (val) => setState(() => _selectedAccountId = val),
            ),
            const SizedBox(height: AppSpacing.s16),

            InkWell(
              borderRadius: AppRadius.br12,
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _paidDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (picked != null) setState(() => _paidDate = picked);
              },
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'تاريخ الدفعة',
                  border: OutlineInputBorder(borderRadius: AppRadius.br12),
                  prefixIcon: const Icon(Icons.calendar_today_rounded),
                ),
                child: Text(
                  DateFormat('yyyy/MM/dd').format(_paidDate),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            TextFormField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'دفعة أولى، كاش، حوالة…',
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            if (_errorMessage != null) ...[
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(color: f.expense),
              ),
              const SizedBox(height: AppSpacing.s12),
            ],

            AppButton.filled(
              label: isLend ? 'تسجيل الاستلام' : 'تسجيل الدفعة',
              isLoading: _isSaving,
              isFullWidth: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
