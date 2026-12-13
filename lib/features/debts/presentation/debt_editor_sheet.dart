import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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
import 'debt_tags.dart';

/// نوع الإدخال كما يراه المستخدم (سلفة العمل = دين عليّ موسوم).
enum _DebtKind { lend, borrow, workAdvance }

/// ورقة إضافة أو تعديل دين أو سلفة (Script 04)
class DebtEditorSheet extends ConsumerStatefulWidget {
  final FinancialDebt? initialDebt;
  final DebtType defaultType;

  /// فتح الورقة على «سلفة من العمل» مباشرة.
  final bool presetWorkAdvance;

  const DebtEditorSheet({
    super.key,
    this.initialDebt,
    this.defaultType = DebtType.lend,
    this.presetWorkAdvance = false,
  });

  static Future<void> show(
    BuildContext context, {
    FinancialDebt? initialDebt,
    DebtType defaultType = DebtType.lend,
    bool presetWorkAdvance = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtEditorSheet(
        initialDebt: initialDebt,
        defaultType: defaultType,
        presetWorkAdvance: presetWorkAdvance,
      ),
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

  late _DebtKind _kind;
  String? _selectedAccountId;
  late DateTime _occurredDate;
  DateTime? _dueDate;

  bool _isSaving = false;
  String? _errorMessage;

  DebtType get _selectedType =>
      _kind == _DebtKind.lend ? DebtType.lend : DebtType.borrow;

  @override
  void initState() {
    super.initState();
    final debt = widget.initialDebt;
    if (debt != null) {
      _kind = DebtTags.isWorkAdvance(debt)
          ? _DebtKind.workAdvance
          : debt.type == DebtType.lend
          ? _DebtKind.lend
          : _DebtKind.borrow;
    } else if (widget.presetWorkAdvance) {
      _kind = _DebtKind.workAdvance;
    } else {
      _kind = widget.defaultType == DebtType.lend
          ? _DebtKind.lend
          : _DebtKind.borrow;
    }
    _contactController = TextEditingController(
      text:
          debt?.contactName ?? (_kind == _DebtKind.workAdvance ? 'الشغل' : ''),
    );
    _noteController = TextEditingController(
      text: DebtTags.userNote(debt?.note) ?? '',
    );
    _occurredDate = debt?.occurredAtUtc.toLocal() ?? DateTime.now();
    _dueDate = debt?.dueDateUtc?.toLocal();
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

  String? get _composedNote => DebtTags.compose(
    workAdvance: _kind == _DebtKind.workAdvance,
    userNote: _noteController.text,
  );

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
          clearDueDate:
              _dueDate == null && widget.initialDebt!.dueDateUtc != null,
          currencyEra: enteredEra,
          note: _composedNote,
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
          note: _composedNote,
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

  Future<void> _pickDate({required bool due}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: due
          ? (_dueDate ?? DateTime.now().add(const Duration(days: 30)))
          : _occurredDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (due) {
        _dueDate = picked;
      } else {
        _occurredDate = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final isEditing = widget.initialDebt != null;

    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final activeAccounts =
        ledgerModel?.activeAccounts
            .where((a) => a.currencyCode == 'SYP')
            .toList() ??
        [];

    final liveQirsh = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    )?.newSypQirsh;

    final (title, icon, tint) = switch (_kind) {
      _DebtKind.lend => (
        isEditing ? 'تعديل الدين' : 'سلّفت حدا',
        Icons.south_west_rounded,
        f.income,
      ),
      _DebtKind.borrow => (
        isEditing ? 'تعديل الدين' : 'استلفت من حدا',
        Icons.north_east_rounded,
        f.expense,
      ),
      _DebtKind.workAdvance => (
        isEditing ? 'تعديل سلفة الشغل' : 'سلفة من الشغل',
        Icons.work_history_rounded,
        f.warning,
      ),
    };
    final dateFormat = DateFormat('yyyy/MM/dd');

    return HubSheetFrame(
      title: title,
      subtitle: switch (_kind) {
        _DebtKind.lend => 'مصاري إلك عند غيرك، بترجعلك',
        _DebtKind.borrow => 'مصاري عليك لغيرك، لازم ترجعها',
        _DebtKind.workAdvance => 'سلفة على الراتب تنخصم من معاشك لاحقاً',
      },
      icon: icon,
      iconColor: tint,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // اختيار نوع الدين (في حال الإنشاء الجديد فقط)
            if (!isEditing) ...[
              HubSegmentedControl<_DebtKind>(
                segments: const [
                  HubSegment(
                    _DebtKind.lend,
                    'إلي عند حدا',
                    icon: Icons.south_west_rounded,
                  ),
                  HubSegment(
                    _DebtKind.borrow,
                    'علي لحدا',
                    icon: Icons.north_east_rounded,
                  ),
                  HubSegment(
                    _DebtKind.workAdvance,
                    'سلفة شغل',
                    icon: Icons.work_outline_rounded,
                  ),
                ],
                selected: _kind,
                onChanged: (kind) => setState(() {
                  if (kind == _DebtKind.workAdvance &&
                      _contactController.text.trim().isEmpty) {
                    _contactController.text = 'الشغل';
                  } else if (kind != _DebtKind.workAdvance &&
                      _contactController.text.trim() == 'الشغل') {
                    _contactController.clear();
                  }
                  _kind = kind;
                }),
              ),
              const SizedBox(height: AppSpacing.s16),
            ] else if (_kind != _DebtKind.lend) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _kind == _DebtKind.workAdvance,
                title: const Text('سلفة من الشغل'),
                subtitle: const Text('تظهر ضمن «سلف العمل»'),
                onChanged: (v) => setState(
                  () => _kind = v ? _DebtKind.workAdvance : _DebtKind.borrow,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
            ],

            // اسم الشخص أو الجهة
            TextFormField(
              controller: _contactController,
              decoration: InputDecoration(
                labelText: switch (_kind) {
                  _DebtKind.lend => 'مين المدين؟',
                  _DebtKind.borrow => 'لمين الدين؟',
                  _DebtKind.workAdvance => 'جهة العمل',
                },
                hintText: _kind == _DebtKind.workAdvance
                    ? 'الشركة، المحل، صاحب الشغل…'
                    : 'مثلاً: أحمد، أبو خالد، محل التقسيط…',
                prefixIcon: Icon(
                  _kind == _DebtKind.workAdvance
                      ? Icons.business_rounded
                      : Icons.person_outline_rounded,
                ),
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'يرجى إدخال اسم الشخص أو الجهة';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.s16),

            // المبلغ
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'المبلغ الإجمالي',
                suffixText: 'ل.س',
                hintText: '0.00',
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
              ),
              onChanged: (_) => setState(() {}),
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
                  return 'أقل من المسدد (${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(widget.initialDebt!.settledAmountNewSypQirsh))})';
                }
                return null;
              },
            ),
            if (liveQirsh != null && liveQirsh > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s6),
                child: Text(
                  'يعادل بالليرة القديمة: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(liveQirsh), era: CurrencyEra.oldEra)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.s16),

            // الحساب المالي المرتبط (اختياري)
            if (!isEditing) ...[
              DropdownButtonFormField<String?>(
                initialValue: _selectedAccountId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _selectedType == DebtType.lend
                      ? 'طلعت المصاري من حساب (اختياري)'
                      : 'دخلت المصاري على حساب (اختياري)',
                  border: OutlineInputBorder(borderRadius: AppRadius.br12),
                  helperText: _selectedType == DebtType.lend
                      ? 'إذا دفعت كاش من محفظتك، حدد الحساب'
                      : 'إذا استلمت المبلغ كاش، حدد الحساب',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('بدون حركة نقدية (دين ذمة فقط)'),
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
            ],

            // تاريخ النشوء والاستحقاق
            Row(
              children: [
                Expanded(
                  child: _DateField(
                    label: 'تاريخ الدين',
                    value: dateFormat.format(_occurredDate),
                    icon: Icons.event_note_rounded,
                    onTap: isEditing ? null : () => _pickDate(due: false),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: _DateField(
                    label: 'موعد السداد',
                    value: _dueDate != null
                        ? dateFormat.format(_dueDate!)
                        : 'غير محدد',
                    icon: Icons.event_available_rounded,
                    onTap: () => _pickDate(due: true),
                    onClear: _dueDate == null
                        ? null
                        : () => setState(() => _dueDate = null),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),

            // ملاحظات
            TextFormField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: 'ملاحظات (اختياري)',
                hintText: _kind == _DebtKind.workAdvance
                    ? 'تنخصم على 3 أشهر، من راتب آذار…'
                    : 'سلفة لشراء أغراض، قرض بدون فوائد…',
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
              label: isEditing ? 'حفظ التعديلات' : 'تسجيل الدين',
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

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.br12,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 18),
          border: OutlineInputBorder(borderRadius: AppRadius.br12),
          enabled: onTap != null,
          suffixIcon: onClear == null
              ? null
              : IconButton(
                  tooltip: 'إزالة الموعد',
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: onClear,
                ),
        ),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}

/// أيقونة نوع الدين في الورقة (تُستخدم أيضاً في التفاصيل).
Widget debtKindIcon(
  BuildContext context,
  FinancialDebt debt, {
  double size = 44,
}) {
  final f = context.finance;
  final isWork = DebtTags.isWorkAdvance(debt);
  final isLend = debt.type == DebtType.lend;
  return AppIconTile(
    icon: isWork
        ? Icons.work_history_rounded
        : isLend
        ? Icons.south_west_rounded
        : Icons.north_east_rounded,
    color: isWork ? f.warning : (isLend ? f.income : f.expense),
    size: size,
    circle: true,
  );
}
