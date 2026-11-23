import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../categories/domain/category.dart';
import '../data/budgets_repository.dart';
import '../domain/category_budget.dart';

/// ورقة تحديد أو تعديل سقف ميزانية شهرية لتصنيف معين
class BudgetEditorSheet extends ConsumerStatefulWidget {
  final CategoryBudget? initialBudget;
  final String? defaultCategoryId;
  final DateTime? month;

  const BudgetEditorSheet({
    super.key,
    this.initialBudget,
    this.defaultCategoryId,
    this.month,
  });

  static Future<void> show(
    BuildContext context, {
    CategoryBudget? initialBudget,
    String? defaultCategoryId,
    DateTime? month,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BudgetEditorSheet(
        initialBudget: initialBudget,
        defaultCategoryId: defaultCategoryId,
        month: month,
      ),
    );
  }

  @override
  ConsumerState<BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends ConsumerState<BudgetEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final String _sessionId = const Uuid().v4();

  String? _selectedCategoryId;
  late final DateTime _month;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final b = widget.initialBudget;
    _month = b == null
        ? widget.month ?? DateTime.now()
        : DateTime(b.year, b.month);
    _selectedCategoryId = b?.categoryId ?? widget.defaultCategoryId;
    if (b != null) {
      final amt = MoneyAmount.fromQirsh(b.amountNewSypQirsh);
      _amountController = TextEditingController(
        text: MoneyFormatter.format(
          amount: amt,
          includeCurrency: false,
        ).replaceAll(',', ''),
      );
    } else {
      _amountController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryId == null) {
      setState(() {
        _errorMessage = 'يرجى اختيار التصنيف المالي';
      });
      return;
    }

    final parsedAmount = MoneyParser.tryParseNewSyp(
      _amountController.text.trim(),
    );
    final parsedQirsh = parsedAmount?.newSypQirsh;

    if (parsedQirsh == null || parsedQirsh <= 0) {
      setState(() {
        _errorMessage = 'يرجى إدخال سقف ميزانية صالح أكبر من الصفر';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(budgetsRepositoryProvider);
      await repo.setBudget(
        categoryId: _selectedCategoryId!,
        amountNewSypQirsh: parsedQirsh,
        year: _month.year,
        month: _month.month,
        budgetId: widget.initialBudget?.id,
        idempotencyKey: 'form:budget:$_sessionId',
      );

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الميزانية الشهرية بنجاح')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e is DuplicateMonthlyBudgetException
              ? 'لهذا التصنيف ميزانية في الشهر المحدد.'
              : FailureMessages.forUser(
                  e,
                  fallback: 'تعذّر حفظ الميزانية. راجع البيانات وحاول مجدداً.',
                );
        });
      }
    }
  }

  Future<void> _archive() async {
    final budget = widget.initialBudget!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('أرشفة الميزانية'),
        content: const Text(
          'ستختفي الميزانية وتنبيهاتها. تبقى حركات الصرف محفوظة.',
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
      await ref.read(budgetsRepositoryProvider).archiveBudget(budget.id);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = FailureMessages.forUser(
          error,
          fallback: 'تعذّرت أرشفة الميزانية. حاول مجدداً.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);

    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final expenseCategories = (ledgerModel?.categories.values ?? [])
        .where((c) => c.kind == CategoryKind.expense && !c.archived)
        .toList();
    final selectedCategory = _selectedCategoryId;
    final hasSelectedCategory = expenseCategories.any(
      (category) => category.id == selectedCategory,
    );

    if (_selectedCategoryId == null && expenseCategories.isNotEmpty) {
      _selectedCategoryId = expenseCategories.first.id;
    }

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
              Text(DateFormat.yMMMM('ar_SY').format(_month)),
              const SizedBox(height: AppSpacing.s16),

              Text(
                widget.initialBudget != null
                    ? 'تعديل سقف الميزانية'
                    : 'تحديد ميزانية شهرية لتصنيف',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // اختيار التصنيف
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'التصنيف',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: [
                  if (selectedCategory != null && !hasSelectedCategory)
                    DropdownMenuItem(
                      value: selectedCategory,
                      child: Text(
                        ledgerModel?.categories[selectedCategory]?.name ??
                            'التصنيف الحالي',
                      ),
                    ),
                  for (final category in expenseCategories)
                    DropdownMenuItem(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (val) {
                  setState(() {
                    _selectedCategoryId = val;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // سقف الميزانية مع الحقبة
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'سقف الميزانية الشهري',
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
                label: 'حفظ الميزانية',
                isLoading: _isSaving,
                onPressed: _submit,
              ),
              if (widget.initialBudget != null)
                TextButton(
                  onPressed: _isSaving ? null : _archive,
                  child: const Text('أرشفة الميزانية'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
