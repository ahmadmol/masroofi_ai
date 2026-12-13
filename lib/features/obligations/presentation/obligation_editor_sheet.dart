import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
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
import '../../categories/domain/category.dart';
import '../data/obligations_repository.dart';
import '../domain/recurring_obligation.dart';

/// نافذة إنشاء أو تعديل التزام مالي متكرر
class ObligationEditorSheet extends ConsumerStatefulWidget {
  const ObligationEditorSheet({super.key, this.initialObligation});

  final RecurringObligation? initialObligation;

  static Future<void> show(
    BuildContext context, {
    RecurringObligation? obligation,
  }) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ObligationEditorSheet(initialObligation: obligation),
    );
  }

  @override
  ConsumerState<ObligationEditorSheet> createState() =>
      _ObligationEditorSheetState();
}

class _ObligationEditorSheetState extends ConsumerState<ObligationEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  final _dueDayController = TextEditingController(text: '1');
  final _sessionId = const Uuid().v4();

  String? _selectedCategoryId;
  ObligationFrequency _selectedFrequency = ObligationFrequency.monthly;
  DateTime? _anchorDateUtc;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final oblg = widget.initialObligation;
    if (oblg != null) {
      _titleController.text = oblg.title;
      _selectedCategoryId = oblg.categoryId;
      _selectedFrequency = oblg.frequency;
      _anchorDateUtc = oblg.anchorDateUtc;
      _dueDayController.text = oblg.dueDay.toString();
      _notesController.text = oblg.notes ?? '';

      _amountController.text = MoneyFormatter.format(
        amount: MoneyAmount.fromQirsh(oblg.amountNewSypQirsh),
        includeCurrency: false,
      ).replaceAll(',', '');
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    _dueDayController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final anchor = _selectedFrequency == ObligationFrequency.monthly
        ? null
        : _anchorDateUtc;
    if (_selectedFrequency != ObligationFrequency.monthly && anchor == null) {
      setState(() => _errorMessage = 'اختر موعد الاستحقاق لهذه الدورية.');
      return;
    }
    final parsedAmount = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    );
    final parsedQirsh = parsedAmount?.newSypQirsh;
    final previous = widget.initialObligation;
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

    final dueDay = anchor?.day ?? int.parse(_dueDayController.text.trim());

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(obligationsRepositoryProvider);

      if (widget.initialObligation != null) {
        await repo.updateObligation(
          obligationId: widget.initialObligation!.id,
          title: _titleController.text.trim(),
          amountNewSypQirsh: parsedQirsh,
          currencyEra: enteredEra,
          categoryId: _selectedCategoryId,
          frequency: _selectedFrequency,
          dueDay: dueDay,
          anchorDateUtc: anchor,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey:
              'form:oblg_upd:${widget.initialObligation!.id}:$_sessionId',
        );
      } else {
        await repo.createObligation(
          title: _titleController.text.trim(),
          amountNewSypQirsh: parsedQirsh,
          currencyEra: enteredEra,
          categoryId: _selectedCategoryId,
          frequency: _selectedFrequency,
          dueDay: dueDay,
          anchorDateUtc: anchor,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey: 'form:oblg_create:$_sessionId',
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الالتزام المالي بنجاح')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = FailureMessages.forUser(
            e,
            fallback: 'تعذّر حفظ الالتزام. راجع البيانات وحاول مجدداً.',
          );
        });
      }
    }
  }

  Future<void> _pickAnchorDate() async {
    final anchor = _anchorDateUtc;
    final suggested = anchor == null
        ? widget.initialObligation?.createdAtUtc.toLocal() ?? DateTime.now()
        : DateTime(anchor.year, anchor.month, anchor.day);
    final selected = await showDatePicker(
      context: context,
      initialDate: suggested,
      firstDate: DateTime(suggested.year - 8),
      lastDate: DateTime(suggested.year + 8, 12, 31),
      helpText: _selectedFrequency == ObligationFrequency.weekly
          ? 'اختر تاريخاً يوافق يوم الاستحقاق الأسبوعي'
          : 'اختر يوم وشهر الاستحقاق السنوي',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _anchorDateUtc = DateTime.utc(
        selected.year,
        selected.month,
        selected.day,
      );
      _errorMessage = null;
    });
  }

  Future<void> _archive() async {
    final obligation = widget.initialObligation!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('أرشفة الالتزام'),
        content: const Text(
          'سيختفي الالتزام من القائمة. تبقى حركات المصروف محفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد الأرشفة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(obligationsRepositoryProvider)
          .archiveObligation(obligation.id);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = FailureMessages.forUser(
          error,
          fallback: 'تعذّرت أرشفة الالتزام. حاول مجدداً.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final expenseCategories =
        ledgerModel?.getActiveCategories(CategoryKind.expense) ?? [];
    final monthly = _selectedFrequency == ObligationFrequency.monthly;
    final anchor = _anchorDateUtc;
    final scheduleLabel = anchor == null
        ? 'اختيار موعد الاستحقاق'
        : (_selectedFrequency == ObligationFrequency.weekly
                  ? DateFormat.EEEE('ar_SY')
                  : DateFormat.MMMMd('ar_SY'))
              .format(anchor);
    final selectedCategory = _selectedCategoryId;
    final hasSelectedCategory = expenseCategories.any(
      (category) => category.id == selectedCategory,
    );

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

              Text(
                widget.initialObligation != null
                    ? 'تعديل الالتزام المتكرر'
                    : 'تسجيل التزام مالي متكرر',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // العنوان
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText:
                      'عنوان الالتزام (مثال: إيجار البيت، إنترنت، مولدة)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.repeat_rounded),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'يرجى إدخال عنوان الالتزام';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // المبلغ مع الحقبة
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'المبلغ الدوري',
                  suffixText: 'ل.س',
                  hintText: '0.00',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'يرجى إدخال المبلغ';
                  }
                  final qirsh = MoneyParser.tryParseNewSyp(
                    val.trim(),
                  )?.newSypQirsh;
                  if (qirsh == null || qirsh <= 0) {
                    return 'مبلغ غير صالح';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // التكرار ويوم الاستحقاق
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<ObligationFrequency>(
                      initialValue: _selectedFrequency,
                      decoration: const InputDecoration(
                        labelText: 'الدورية',
                        border: OutlineInputBorder(),
                      ),
                      items: ObligationFrequency.values.map((f) {
                        return DropdownMenuItem(
                          value: f,
                          child: Text(f.displayName),
                        );
                      }).toList(),
                      onChanged: _isSaving
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedFrequency = val;
                                  _errorMessage = null;
                                });
                              }
                            },
                    ),
                  ),
                  if (monthly) const SizedBox(width: AppSpacing.s8),
                  if (monthly)
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _dueDayController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم الاستحقاق',
                          hintText: '1',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          final day = int.tryParse(val?.trim() ?? '');
                          if (day == null || day < 1 || day > 31) {
                            return 'يوم 1-31';
                          }
                          return null;
                        },
                      ),
                    ),
                ],
              ),
              if (!monthly)
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _pickAnchorDate,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(scheduleLabel),
                ),
              const SizedBox(height: AppSpacing.s16),

              // التصنيف
              DropdownButtonFormField<String?>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'التصنيف المالي (اختياري)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('بدون تصنيف محدد'),
                  ),
                  if (selectedCategory != null && !hasSelectedCategory)
                    DropdownMenuItem(
                      value: selectedCategory,
                      child: Text(
                        ledgerModel?.categories[selectedCategory]?.name ??
                            'التصنيف الحالي',
                      ),
                    ),
                  ...expenseCategories.map((c) {
                    return DropdownMenuItem(value: c.id, child: Text(c.name));
                  }),
                ],
                onChanged: (val) {
                  setState(() {
                    _selectedCategoryId = val;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // ملاحظات
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
              ],

              AppButton.filled(
                label: 'حفظ الالتزام',
                isLoading: _isSaving,
                onPressed: _submit,
              ),
              if (widget.initialObligation != null)
                TextButton(
                  onPressed: _isSaving ? null : _archive,
                  child: const Text('أرشفة الالتزام'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
