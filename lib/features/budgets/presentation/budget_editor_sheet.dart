import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../accounts/presentation/money_hub_widgets.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_icons.dart';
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
      useRootNavigator: true,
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
    final f = context.finance;

    final ledgerModel = ref.watch(ledgerReadModelProvider).asData?.value;
    final expenseCategories =
        ledgerModel?.getActiveCategories(CategoryKind.expense) ?? <Category>[];
    final selectedCategory = _selectedCategoryId;
    final hasSelectedCategory = expenseCategories.any(
      (category) => category.id == selectedCategory,
    );

    if (_selectedCategoryId == null && expenseCategories.isNotEmpty) {
      _selectedCategoryId = expenseCategories.first.id;
    }

    final pickable = [
      if (selectedCategory != null &&
          !hasSelectedCategory &&
          ledgerModel?.categories[selectedCategory] != null)
        ledgerModel!.categories[selectedCategory]!,
      ...expenseCategories,
    ];

    // ما صُرف فعلاً هذا الشهر على التصنيف المختار (للمساعدة في تحديد سقف واقعي).
    int? spentThisMonth;
    if (ledgerModel != null && _selectedCategoryId != null) {
      final flow = ledgerModel.summarizeCashFlow(
        DateTime.utc(_month.year, _month.month),
        DateTime.utc(_month.year, _month.month + 1),
      );
      spentThisMonth = flow.expensesByCategory[_selectedCategoryId] ?? 0;
    }

    return HubSheetFrame(
      title: widget.initialBudget != null
          ? 'تعديل سقف الميزانية'
          : 'تحديد ميزانية شهرية لتصنيف',
      subtitle: DateFormat.yMMMM('ar_SY').format(_month),
      icon: Icons.donut_large_rounded,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubFieldLabel('التصنيف'),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                for (final category in pickable)
                  ChoiceChip(
                    avatar: Icon(
                      CategoryIcons.getIcon(category.iconKey),
                      size: 18,
                      color: CategoryIcons.getColor(category.colorToken, theme),
                    ),
                    label: Text(category.name),
                    selected: _selectedCategoryId == category.id,
                    showCheckmark: false,
                    shape: const StadiumBorder(),
                    onSelected: (_) =>
                        setState(() => _selectedCategoryId = category.id),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'سقف الميزانية الشهري',
                suffixText: 'ل.س',
                hintText: '0.00',
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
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
            if (spentThisMonth != null && spentThisMonth > 0) ...[
              const SizedBox(height: AppSpacing.s8),
              Row(
                children: [
                  Icon(Icons.insights_rounded, size: 16, color: f.textMuted),
                  const SizedBox(width: AppSpacing.s6),
                  Text(
                    'صرفت لهلأ بهالشهر: ',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: f.textMuted,
                    ),
                  ),
                  AmountText(
                    amount: MoneyAmount.fromQirsh(spentThisMonth),
                    abbreviateCurrency: true,
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            if (_errorMessage != null) ...[
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(color: f.expense),
              ),
              const SizedBox(height: AppSpacing.s12),
            ],
            AppButton.filled(
              label: 'حفظ الميزانية',
              isLoading: _isSaving,
              isFullWidth: true,
              onPressed: _submit,
            ),
            if (widget.initialBudget != null) ...[
              const SizedBox(height: AppSpacing.s8),
              AppButton.text(
                isFullWidth: true,
                foregroundColor: f.expense,
                icon: Icon(Icons.archive_outlined, size: 18, color: f.expense),
                label: 'أرشفة الميزانية',
                onPressed: _isSaving ? null : _archive,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
