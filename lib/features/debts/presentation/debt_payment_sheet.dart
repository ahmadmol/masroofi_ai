import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../data/debts_repository.dart';
import '../domain/financial_debt.dart';

/// نافذة سداد دفعة دين (جزئية أو كلية)
class DebtPaymentSheet extends ConsumerStatefulWidget {
  const DebtPaymentSheet({super.key, required this.debt});

  final FinancialDebt debt;

  static Future<void> show(BuildContext context, FinancialDebt debt) {
    return showModalBottomSheet(
      context: context,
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
    final media = MediaQuery.of(context);
    const preferredEra = CurrencyEra.newEra;
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final activeAccounts = ledgerModel?.activeAccounts ?? [];

    final isLend = widget.debt.type == DebtType.lend;

    return Container(
      padding: EdgeInsets.only(
        top: AppSpacing.s20,
        left: AppSpacing.s20,
        right: AppSpacing.s20,
        bottom: media.viewInsets.bottom + AppSpacing.s20,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.r28),
        ),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // مقبض السحب العلوي
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.dividerColor,
                    borderRadius: AppRadius.br8,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // العنوان
              Text(
                isLend
                    ? 'استلام سداد من ${widget.debt.contactName}'
                    : 'سداد دين إلى ${widget.debt.contactName}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),

              // شريط الرصيد المتبقي
              Container(
                padding: const EdgeInsets.all(AppSpacing.s12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: AppRadius.br12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'المتبقي من الدين:',
                      style: theme.textTheme.bodyMedium,
                    ),
                    Row(
                      children: [
                        Text(
                          MoneyFormatter.format(
                            amount: MoneyAmount.fromQirsh(
                              widget.debt.remainingAmountNewSypQirsh,
                            ),
                            era: preferredEra,
                            showSign: false,
                          ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s8),
                        TextButton(
                          onPressed: _fillFullRemaining,
                          child: const Text('سداد كامل'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // حقل المبلغ مع اختيار الحقبة
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'مبلغ الدفعة',
                  suffixText: 'ل.س',
                  hintText: '0.00',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'يرجى إدخال المبلغ';
                  }
                  final qirsh = MoneyParser.tryParseNewSyp(value)?.newSypQirsh;
                  if (qirsh == null || qirsh <= 0) {
                    return 'مبلغ غير صالح';
                  }
                  if (qirsh > widget.debt.remainingAmountNewSypQirsh) {
                    return 'أكبر من المتبقي';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // اختيار الحساب النقدي المرتبط بالدفعة
              DropdownButtonFormField<String?>(
                initialValue: _selectedAccountId,
                decoration: InputDecoration(
                  labelText: isLend
                      ? 'إيداع في حساب (اختياري)'
                      : 'خصم من حساب (اختياري)',
                  border: const OutlineInputBorder(),
                  helperText: isLend
                      ? 'عند التحديد، ستزيد نقدية الحساب المختار بمبلغ السداد'
                      : 'عند التحديد، ستنقص نقدية الحساب المختار بمبلغ السداد',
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
                onChanged: (val) {
                  setState(() {
                    _selectedAccountId = val;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // تاريخ السداد
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _paidDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2030),
                  );
                  if (picked != null) {
                    setState(() {
                      _paidDate = picked;
                    });
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'تاريخ السداد',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.calendar_today_rounded),
                  ),
                  child: Text(
                    DateFormat('yyyy/MM/dd').format(_paidDate),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // الملاحظة
              TextFormField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                  hintText: 'دفعة أولى، كاش، حوالة...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // رسالة الخطأ
              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
              ],

              // أزرار الحفظ والإلغاء
              AppButton.filled(
                label: 'تسجيل دفعة السداد',
                isLoading: _isSaving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
