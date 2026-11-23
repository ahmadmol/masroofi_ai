import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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

/// ورقة إضافة أو تعديل دين أو سلفة (Script 04)
class DebtEditorSheet extends ConsumerStatefulWidget {
  final FinancialDebt? initialDebt;
  final DebtType defaultType;

  const DebtEditorSheet({
    super.key,
    this.initialDebt,
    this.defaultType = DebtType.lend,
  });

  static Future<void> show(
    BuildContext context, {
    FinancialDebt? initialDebt,
    DebtType defaultType = DebtType.lend,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          DebtEditorSheet(initialDebt: initialDebt, defaultType: defaultType),
    );
  }

  @override
  ConsumerState<DebtEditorSheet> createState() => _DebtEditorSheetState();
}

class _DebtEditorSheetState extends ConsumerState<DebtEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _contactController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late DebtType _selectedType;
  String? _selectedAccountId;
  late DateTime _occurredDate;
  DateTime? _dueDate;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final debt = widget.initialDebt;
    _selectedType = debt?.type ?? widget.defaultType;
    _contactController = TextEditingController(text: debt?.contactName ?? '');
    _noteController = TextEditingController(text: debt?.note ?? '');
    _occurredDate = debt?.occurredAtUtc ?? DateTime.now();
    _dueDate = debt?.dueDateUtc;
    _selectedAccountId = debt?.accountId;

    if (debt != null) {
      final amount = MoneyAmount.fromQirsh(debt.amountNewSypQirsh);
      _amountController = TextEditingController(
        text: MoneyFormatter.format(
          amount: amount,
          includeCurrency: false,
        ).replaceAll(',', ''),
      );
    } else {
      _amountController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _contactController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final parsedAmount = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    );
    final parsedQirsh = parsedAmount?.newSypQirsh;
    final previous = widget.initialDebt;
    final enteredEra =
        previous != null && previous.amountNewSypQirsh == parsedQirsh
        ? previous.currencyEra
        : CurrencyEra.newEra;

    if (parsedQirsh == null || parsedQirsh <= 0) {
      setState(() {
        _errorMessage = 'يرجى إدخال مبلغ صالح أكبر من الصفر';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(debtsRepositoryProvider);

      if (widget.initialDebt != null) {
        // تعديل دين قائم
        await repo.amendDebt(
          debtId: widget.initialDebt!.id,
          revision: widget.initialDebt!.revision,
          contactName: _contactController.text.trim(),
          amountNewSypQirsh: parsedQirsh,
          dueDateUtc: _dueDate?.toUtc(),
          currencyEra: enteredEra,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        );
      } else {
        // إنشاء دين جديد
        await repo.createDebt(
          contactName: _contactController.text.trim(),
          type: _selectedType,
          amountNewSypQirsh: parsedQirsh,
          occurredAtUtc: _occurredDate.toUtc(),
          dueDateUtc: _dueDate?.toUtc(),
          accountId: _selectedAccountId,
          currencyEra: enteredEra,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.initialDebt != null
                  ? 'تم تحديث بيانات الدين بنجاح'
                  : 'تم تسجيل الدين بنجاح',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = FailureMessages.forUser(
            e,
            fallback: 'تعذّر حفظ الدين. راجع البيانات وحاول مجدداً.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final isEditing = widget.initialDebt != null;

    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final activeAccounts = ledgerModel?.activeAccounts ?? [];

    final liveAmount = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    );
    final liveQirsh = liveAmount?.newSypQirsh;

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
              // مقبض السحب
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
                isEditing
                    ? 'تعديل تفاصيل الدين'
                    : (_selectedType == DebtType.lend
                          ? 'تسجيل دين لي (سلفة للغير)'
                          : 'تسجيل دين عليّ (اقتراض من الغير)'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s16),

              // اختيار نوع الدين (في حال الإنشاء الجديد فقط)
              if (!isEditing) ...[
                SegmentedButton<DebtType>(
                  segments: const [
                    ButtonSegment(
                      value: DebtType.lend,
                      label: Text('أموال لي عند الناس'),
                      icon: Icon(Icons.arrow_upward_rounded),
                    ),
                    ButtonSegment(
                      value: DebtType.borrow,
                      label: Text('ديون عليّ للناس'),
                      icon: Icon(Icons.arrow_downward_rounded),
                    ),
                  ],
                  selected: {_selectedType},
                  onSelectionChanged: (set) {
                    setState(() {
                      _selectedType = set.first;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.s16),
              ],

              // اسم الشخص أو الجهة
              TextFormField(
                controller: _contactController,
                decoration: InputDecoration(
                  labelText: _selectedType == DebtType.lend
                      ? 'اسم المدين (المدين لك)'
                      : 'اسم الدائن (صاحب الدين)',
                  hintText: 'مثلاً: أحمد، أبو خالد، شركة التقسيط...',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  border: const OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'يرجى إدخال اسم الشخص أو الجهة';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // المبلغ والحقبة
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'المبلغ الإجمالي',
                  suffixText: 'ل.س',
                  hintText: '0.00',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  setState(() {});
                },
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'يرجى إدخال المبلغ';
                  }
                  final qirsh = MoneyParser.tryParseNewSyp(
                    value.trim(),
                  )?.newSypQirsh;
                  if (qirsh == null || qirsh <= 0) {
                    return 'مبلغ غير صالح';
                  }
                  if (isEditing &&
                      qirsh < widget.initialDebt!.settledAmountNewSypQirsh) {
                    return 'أقل من المسدد (${widget.initialDebt!.settledAmountNewSypQirsh} قرش)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 6),

              // معاينة التحويل الرياضي 100:1 الحي
              if (liveQirsh != null && liveQirsh > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                  child: Text(
                    'يعادل بالليرة القديمة: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(liveQirsh), era: CurrencyEra.oldEra)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),

              // الحساب المالي المرتبط (اختياري)
              if (!isEditing) ...[
                DropdownButtonFormField<String?>(
                  initialValue: _selectedAccountId,
                  decoration: InputDecoration(
                    labelText: _selectedType == DebtType.lend
                        ? 'خصم من حساب نقدي (اختياري)'
                        : 'إيداع في حساب نقدي (اختياري)',
                    border: const OutlineInputBorder(),
                    helperText: _selectedType == DebtType.lend
                        ? 'إذا دفعت المبلغ كاش من محفظتك، حدد الحساب'
                        : 'إذا استلمت القرض كاش في محفظتك، حدد الحساب',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('بدون حركة نقدية فورية (دين ذمة فقط)'),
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
              ],

              // تاريخ النشوء والاستحقاق
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _occurredDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setState(() {
                            _occurredDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'تاريخ النشوء',
                          border: OutlineInputBorder(),
                        ),
                        child: Text(
                          DateFormat('yyyy/MM/dd').format(_occurredDate),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              _dueDate ??
                              DateTime.now().add(const Duration(days: 30)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setState(() {
                            _dueDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'تاريخ الاستحقاق',
                          border: const OutlineInputBorder(),
                          suffixIcon: _dueDate != null
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    setState(() {
                                      _dueDate = null;
                                    });
                                  },
                                )
                              : null,
                        ),
                        child: Text(
                          _dueDate != null
                              ? DateFormat('yyyy/MM/dd').format(_dueDate!)
                              : 'غير محدد',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),

              // ملاحظات
              TextFormField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات وتفاصيل (اختياري)',
                  hintText: 'سلفة لشراء أغراض، قرض بدون فوائد...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // رسالة الخطأ إن وجدت
              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
              ],

              // زر الحفظ
              AppButton.filled(
                label: isEditing ? 'حفظ التعديلات' : 'تسجيل الدين',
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
