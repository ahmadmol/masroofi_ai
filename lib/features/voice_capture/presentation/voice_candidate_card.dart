import 'package:flutter/material.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/money/money_formatter.dart';
import '../../accounts/domain/financial_account.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/extraction_candidate.dart';

/// بطاقة مراجعة وتعديل الحركة المرشحة الواحدة
class VoiceCandidateCard extends StatelessWidget {
  const VoiceCandidateCard({
    super.key,
    required this.candidate,
    required this.index,
    required this.accounts,
    required this.categories,
    required this.onChanged,
    required this.onRemove,
  });

  final ExtractionCandidate candidate;
  final int index;
  final List<FinancialAccount> accounts;
  final List<Category> categories;
  final ValueChanged<ExtractionCandidate> onChanged;
  final VoidCallback onRemove;

  static const Color _debtWarningColor = Color(0xFFEAB308);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedType = candidate.transactionType;
    final canChangeType = !candidate.ambiguities.any(
      (reason) =>
          reason == AmbiguityReason.debtUnsupported ||
          reason == AmbiguityReason.futureObligation ||
          reason == AmbiguityReason.unsupportedCurrency ||
          reason == AmbiguityReason.negatedStatement,
    );
    final categoryKind = selectedType == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final choices = categories.where(
      (c) => !c.archived && c.kind == categoryKind,
    );

    final amountNeedsConfirmation = candidate.ambiguities.contains(
      AmbiguityReason.ambiguousEra,
    );
    final amountQirsh = candidate.amountNewSypQirsh;
    final showOldEquivalent =
        !amountNeedsConfirmation &&
        candidate.enteredCurrencyEra == CurrencyEra.oldEra &&
        amountQirsh != null &&
        amountQirsh > 0;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط العنوان: نوع الحركة + زر الحذف
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _buildIntentBadge(context, candidate.intent),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                tooltip: 'استبعاد هذه الحركة',
                color: theme.colorScheme.error,
                onPressed: onRemove,
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.s12),

          // النص الأصلي المستخرج
          Text(
            '«${candidate.rawFragment}»',
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
              color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
            ),
          ),

          const SizedBox(height: AppSpacing.s16),

          if (canChangeType) ...[
            DropdownButtonFormField<TransactionType>(
              isExpanded: true,
              initialValue: selectedType,
              decoration: const InputDecoration(labelText: 'نوع الحركة'),
              items: [
                for (final type in TransactionType.values)
                  DropdownMenuItem(value: type, child: Text(type.displayName)),
              ],
              onChanged: (type) {
                if (type == null || type == selectedType) return;
                final isTransfer = type == TransactionType.transfer;
                onChanged(
                  candidate.copyWith(
                    transactionType: type,
                    intent: switch (type) {
                      TransactionType.expense => TransactionIntent.expense,
                      TransactionType.income => TransactionIntent.income,
                      TransactionType.transfer => TransactionIntent.transfer,
                    },
                    clearCategory: true,
                    clearDestination: !isTransfer,
                    ambiguities: [
                      ...candidate.ambiguities.where(
                        (a) =>
                            a != AmbiguityReason.missingCategory &&
                            a != AmbiguityReason.transferNeedsDifferentAccounts,
                      ),
                      if (isTransfer &&
                          (candidate.toAccountId == null ||
                              candidate.toAccountId == candidate.accountId))
                        AmbiguityReason.transferNeedsDifferentAccounts,
                      if (!isTransfer) AmbiguityReason.missingCategory,
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.s16),
          ] else if (candidate.intent == TransactionIntent.debtUnsupported) ...[
            if (candidate.contactName case final name?) Text(name),
            const Text('راجع هذا البند في أموالي ← الديون والسلف.'),
            const SizedBox(height: AppSpacing.s16),
          ],

          TextFormField(
            initialValue:
                amountNeedsConfirmation ||
                    amountQirsh == null ||
                    amountQirsh <= 0
                ? ''
                : MoneyFormatter.format(
                    amount: MoneyAmount.fromQirsh(amountQirsh),
                    includeCurrency: false,
                  ).replaceAll(',', ''),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'المبلغ بالليرة الجديدة',
              suffixText: 'ل.س',
              helperText: amountNeedsConfirmation
                  ? 'أدخل المبلغ النهائي بالليرة الجديدة.'
                  : null,
              helperMaxLines: 3,
              border: OutlineInputBorder(borderRadius: AppRadius.br8),
            ),
            onChanged: (value) {
              final amount = MoneyParser.tryParseNewSyp(value);
              final valid = amount != null && amount.isPositive;
              onChanged(
                candidate.copyWith(
                  amountNewSypQirsh: valid ? amount.newSypQirsh : 0,
                  enteredCurrencyEra: valid ? CurrencyEra.newEra : null,
                  rawAmountText: valid ? value.trim() : null,
                  ambiguities: {
                    for (final reason in candidate.ambiguities)
                      if (reason != AmbiguityReason.missingAmount &&
                          (!valid || reason != AmbiguityReason.ambiguousEra))
                        reason,
                    if (!valid) AmbiguityReason.missingAmount,
                  }.toList(),
                ),
              );
            },
          ),
          if (showOldEquivalent) ...[
            const SizedBox(height: AppSpacing.s6),
            Text(
              'يعادل ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(amountQirsh), era: CurrencyEra.oldEra, spellOutCurrency: true)}',
              style: theme.textTheme.bodySmall,
            ),
          ],

          const SizedBox(height: AppSpacing.s16),

          // اختيار الحساب
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: accounts.any((a) => a.id == candidate.accountId)
                ? candidate.accountId
                : null,
            decoration: InputDecoration(
              labelText: candidate.intent == TransactionIntent.transfer
                  ? 'من الحساب'
                  : 'الحساب المالي',
              prefixIcon: const Icon(
                Icons.account_balance_wallet_outlined,
                size: 20,
              ),
              border: OutlineInputBorder(borderRadius: AppRadius.br8),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s12,
                vertical: AppSpacing.s8,
              ),
            ),
            items: accounts.map((acc) {
              return DropdownMenuItem(
                value: acc.id,
                child: Text(acc.name, overflow: TextOverflow.ellipsis),
              );
            }).toList(),
            onChanged: (newAccId) {
              if (newAccId != null) {
                onChanged(
                  candidate.copyWith(
                    accountId: newAccId,
                    ambiguities: _accountAmbiguities(
                      newAccId,
                      candidate.toAccountId,
                    ),
                  ),
                );
              }
            },
          ),

          // إذا كانت العملية تحويلاً، نعرض اختيار الحساب الوجهة
          if (candidate.intent == TransactionIntent.transfer) ...[
            const SizedBox(height: AppSpacing.s12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: accounts.any((a) => a.id == candidate.toAccountId)
                  ? candidate.toAccountId
                  : null,
              decoration: InputDecoration(
                labelText: 'إلى الحساب',
                prefixIcon: const Icon(Icons.arrow_forward_rounded, size: 20),
                border: OutlineInputBorder(borderRadius: AppRadius.br8),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s12,
                  vertical: AppSpacing.s8,
                ),
              ),
              items: accounts.map((acc) {
                return DropdownMenuItem(
                  value: acc.id,
                  child: Text(acc.name, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (toId) {
                if (toId != null) {
                  onChanged(
                    candidate.copyWith(
                      toAccountId: toId,
                      ambiguities: _accountAmbiguities(
                        candidate.accountId,
                        toId,
                      ),
                    ),
                  );
                }
              },
            ),
          ],

          // اختيار التصنيف (للمصروف والدخل)
          if (candidate.intent == TransactionIntent.expense ||
              candidate.intent == TransactionIntent.income) ...[
            const SizedBox(height: AppSpacing.s12),
            DropdownButtonFormField<String>(
              key: ValueKey(selectedType),
              isExpanded: true,
              initialValue: choices.any((c) => c.id == candidate.categoryId)
                  ? candidate.categoryId
                  : null,
              decoration: InputDecoration(
                labelText: 'التصنيف',
                prefixIcon: const Icon(Icons.category_outlined, size: 20),
                border: OutlineInputBorder(borderRadius: AppRadius.br8),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s12,
                  vertical: AppSpacing.s8,
                ),
              ),
              items: choices.map((cat) {
                return DropdownMenuItem(
                  value: cat.id,
                  child: Text(cat.name, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (newCatId) {
                if (newCatId != null) {
                  onChanged(
                    candidate.copyWith(
                      categoryId: newCatId,
                      ambiguities: candidate.ambiguities
                          .where((a) => a != AmbiguityReason.missingCategory)
                          .toList(),
                    ),
                  );
                }
              },
            ),
          ],

          // أسباب الالتباس والتحذيرات إن وجدت
          if (candidate.ambiguities.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s12),
            Wrap(
              spacing: AppSpacing.s6,
              runSpacing: AppSpacing.s6,
              children: candidate.ambiguities.map((reason) {
                return _buildAmbiguityChip(context, reason);
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  List<AmbiguityReason> _accountAmbiguities(String? from, String? to) => [
    ...candidate.ambiguities.where(
      (reason) =>
          reason != AmbiguityReason.missingAccount &&
          reason != AmbiguityReason.transferNeedsDifferentAccounts,
    ),
    if (candidate.transactionType == TransactionType.transfer) ...[
      if (from == null || to == null || from == to)
        AmbiguityReason.transferNeedsDifferentAccounts,
    ] else if (from == null)
      AmbiguityReason.missingAccount,
  ];

  Widget _buildIntentBadge(BuildContext context, TransactionIntent intent) {
    Color color;
    String label;
    IconData icon;

    switch (intent) {
      case TransactionIntent.expense:
        color = AppColors.lightExpense;
        label = 'مصروف';
        icon = Icons.arrow_upward_rounded;
        break;
      case TransactionIntent.income:
        color = AppColors.lightIncome;
        label = 'دخل';
        icon = Icons.arrow_downward_rounded;
        break;
      case TransactionIntent.transfer:
        color = Colors.blueAccent;
        label = 'تحويل داخلي';
        icon = Icons.swap_horiz_rounded;
        break;
      case TransactionIntent.debtUnsupported:
        color = _debtWarningColor;
        label = 'دين أو سلفة';
        icon = Icons.handshake_outlined;
        break;
      case TransactionIntent.futureObligation:
        color = _debtWarningColor;
        label = 'التزام مستقبلي';
        icon = Icons.event_note_rounded;
        break;
      default:
        color = Colors.grey;
        label = 'غير محدد';
        icon = Icons.help_outline_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.br8,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: AppSpacing.s4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmbiguityChip(BuildContext context, AmbiguityReason reason) {
    String text;
    switch (reason) {
      case AmbiguityReason.missingAmount:
        text = 'يرجى تحديد المبلغ';
        break;
      case AmbiguityReason.ambiguousEra:
        text = 'المبلغ بالليرة الجديدة يحتاج إلى تأكيد';
        break;
      case AmbiguityReason.missingAccount:
        text = 'يرجى اختيار حساب صالح';
        break;
      case AmbiguityReason.missingCategory:
        text = 'يرجى اختيار تصنيف صالح';
        break;
      case AmbiguityReason.transferNeedsDifferentAccounts:
        text = 'التحويل يتطلب حسابين مختلفين';
        break;
      case AmbiguityReason.debtUnsupported:
        text = 'راجع الديون والسلف في أموالي';
        break;
      case AmbiguityReason.futureObligation:
        text = 'التزام مستقبلي وليس حركة مسددة';
        break;
      case AmbiguityReason.unsupportedCurrency:
        text = 'عملة أجنبية غير مدعومة';
        break;
      default:
        text = 'يحتاج مراجعة وتأكيد';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _debtWarningColor.withValues(alpha: 0.15),
        borderRadius: AppRadius.br8,
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          color: _debtWarningColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
