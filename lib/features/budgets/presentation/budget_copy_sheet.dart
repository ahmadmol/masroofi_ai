import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/idempotency_keys.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../data/budgets_repository.dart';
import '../domain/category_budget.dart';

class BudgetCopySheet extends ConsumerStatefulWidget {
  const BudgetCopySheet({
    super.key,
    required this.month,
    required this.source,
    required this.categoryNames,
  });

  final DateTime month;
  final List<CategoryBudget> source;
  final Map<String, String> categoryNames;

  @override
  ConsumerState<BudgetCopySheet> createState() => _BudgetCopySheetState();
}

class _BudgetCopySheetState extends ConsumerState<BudgetCopySheet> {
  final _formKey = GlobalKey<FormState>();
  final _amounts = <String, int>{};
  final _saved = <String>{};
  bool _saving = false;
  String? _error;

  Future<void> _copy() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = ref.read(budgetsRepositoryProvider);
    final month = widget.month;
    try {
      for (final entry in _amounts.entries) {
        if (_saved.contains(entry.key)) continue;
        await repository.setBudget(
          categoryId: entry.key,
          amountNewSypQirsh: entry.value,
          year: month.year,
          month: month.month,
          idempotencyKey: IdempotencyKeys.budgetCopy(
            year: month.year,
            month: month.month,
            categoryId: entry.key,
          ),
        );
        _saved.add(entry.key);
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        final message = error is DuplicateMonthlyBudgetException
            ? 'أُضيفت ميزانية لأحد التصنيفات أثناء المراجعة. راجع ميزانيات الشهر.'
            : FailureMessages.forUser(
                error,
                fallback: 'تعذّر إكمال النسخ. حاول مجدداً.',
              );
        _error = 'تم حفظ ${_saved.length} من ${widget.source.length}. $message';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.s20,
            AppSpacing.s20,
            AppSpacing.s20,
            MediaQuery.viewInsetsOf(context).bottom + AppSpacing.s20,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'نسخ الميزانيات إلى ${DateFormat.yMMMM('ar_SY').format(widget.month)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final budget in widget.source)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.s12),
                    child: TextFormField(
                      key: ValueKey(budget.categoryId),
                      enabled: !_saving && !_saved.contains(budget.categoryId),
                      initialValue: MoneyFormatter.format(
                        amount: MoneyAmount.fromQirsh(budget.amountNewSypQirsh),
                        includeCurrency: false,
                      ).replaceAll(',', ''),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: widget.categoryNames[budget.categoryId],
                        suffixText: 'ل.س',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (text) {
                        final qirsh = MoneyParser.tryParseNewSyp(
                          text ?? '',
                        )?.newSypQirsh;
                        return qirsh == null || qirsh <= 0
                            ? 'أدخل مبلغاً موجباً صالحاً'
                            : null;
                      },
                      onSaved: (text) {
                        _amounts[budget.categoryId] =
                            MoneyParser.tryParseNewSyp(text!)!.newSypQirsh;
                      },
                    ),
                  ),
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.s12),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.s12),
                FilledButton(
                  onPressed: _saving ? null : _copy,
                  child: Text(_saving ? 'جارٍ النسخ…' : 'تأكيد النسخ'),
                ),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: Text(_saved.isEmpty ? 'إلغاء' : 'إغلاق'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
