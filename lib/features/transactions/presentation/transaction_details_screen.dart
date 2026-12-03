import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/app_typography.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_formatter.dart';
import '../../categories/presentation/category_icons.dart';
import '../data/event_sourced_transactions_repository.dart';
import '../domain/financial_transaction.dart';
import 'transaction_editor_screen.dart';
import 'widgets/history_dates.dart';
import 'widgets/history_widgets.dart';

/// شاشة تفاصيل الحركة المالية مع إمكانية التعديل والحذف المنطقي والتراجع
class TransactionDetailsScreen extends ConsumerWidget {
  const TransactionDetailsScreen({super.key, required this.transactionId});

  final String transactionId;

  static void show(BuildContext context, String transactionId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TransactionDetailsScreen(transactionId: transactionId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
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
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(ledgerReadModelProvider),
          ),
          data: (model) {
            final tx = model.transactions[transactionId];
            if (tx == null || tx.isDeleted) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s32),
                child: AppEmptyState(
                  iconData: Icons.info_outline_rounded,
                  title: 'هذه الحركة غير موجودة أو تم حذفها',
                  description: 'ربما حُذفت من شاشة أخرى.',
                  actionLabel: 'إغلاق',
                  onActionPressed: () => Navigator.of(context).pop(),
                ),
              );
            }

            final f = context.finance;
            final account = model.accounts[tx.accountId];
            final toAccount = tx.toAccountId != null
                ? model.accounts[tx.toAccountId]
                : null;
            final category = tx.categoryId != null
                ? model.categories[tx.categoryId]
                : null;

            final isExpense = tx.type == TransactionType.expense;
            final isIncome = tx.type == TransactionType.income;
            final isTransfer = tx.type == TransactionType.transfer;
            final isVoice = tx.source == TransactionSource.voice;

            final typeColor = transactionTypeColor(context, tx.type);
            final typeSoft = isExpense
                ? f.expenseSoft
                : (isIncome ? f.incomeSoft : f.transferSoft);
            final visual = transactionVisual(context, tx, model);
            final sign = isExpense ? '−' : (isIncome ? '+' : '⇄');
            final local = tx.occurredAtUtc.toLocal();
            final note = tx.note?.trim() ?? '';
            final heroTitle = note.isNotEmpty
                ? note
                : category?.name ??
                      (isTransfer ? 'تحويل بين حساباتي' : tx.type.displayName);

            final rows = <Widget>[
              _DetailRow(
                title: isTransfer ? 'من حساب' : 'الحساب',
                value: account?.name ?? 'حساب غير معروف',
                icon: Icons.account_balance_wallet_rounded,
              ),
              if (isTransfer)
                _DetailRow(
                  title: 'إلى حساب',
                  value: toAccount?.name ?? 'حساب غير معروف',
                  icon: Icons.south_west_rounded,
                  color: f.transfer,
                ),
              if (category != null)
                _DetailRow(
                  title: 'التصنيف',
                  value: category.name,
                  icon: CategoryIcons.getIcon(category.iconKey),
                  color: CategoryIcons.getColor(category.colorToken, theme),
                ),
              _DetailRow(
                title: 'تاريخ الحركة',
                value: HistoryDates.fullDate(local),
                icon: Icons.calendar_today_rounded,
              ),
              _DetailRow(
                title: 'الوقت',
                value: HistoryDates.time(local),
                icon: Icons.schedule_rounded,
              ),
              if (note.isNotEmpty)
                _DetailRow(
                  title: 'ملاحظة',
                  value: note,
                  icon: Icons.notes_rounded,
                  multiline: true,
                ),
              _DetailRow(
                title: 'المصدر والإصدار',
                value: '${tx.source.displayName} (إصدار ${tx.revision})',
                icon: isVoice ? Icons.mic_rounded : Icons.edit_note_rounded,
                color: isVoice ? f.gold : null,
              ),
              if (isVoice && (tx.spokenOrEnteredAmount ?? '').isNotEmpty)
                _DetailRow(
                  title: 'كما قلتها',
                  value: '«${tx.spokenOrEnteredAmount}»',
                  icon: Icons.record_voice_over_rounded,
                  color: f.gold,
                  multiline: true,
                ),
            ];

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16,
                AppSpacing.s12,
                AppSpacing.s16,
                AppSpacing.s16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outlineVariant,
                        borderRadius: AppRadius.brPill,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تفاصيل الحركة',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s8),

                  // البطاقة البطلة: الأيقونة والنوع والمبلغ الكبير.
                  FadeSlideIn(
                    child: AppCard(
                      backgroundColor: typeSoft,
                      borderColor: typeColor.withValues(alpha: 0.25),
                      borderRadius: AppRadius.br28,
                      elevated: false,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.s20,
                        AppSpacing.s24,
                        AppSpacing.s20,
                        AppSpacing.s20,
                      ),
                      child: Column(
                        children: [
                          AppIconTile(
                            icon: visual.icon,
                            color: visual.color,
                            background: theme.colorScheme.surface,
                            size: 60,
                          ),
                          const SizedBox(height: AppSpacing.s12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppStatusBadge(
                                label: tx.type.displayName,
                                tone: switch (tx.type) {
                                  TransactionType.expense => BadgeTone.expense,
                                  TransactionType.income => BadgeTone.income,
                                  TransactionType.transfer =>
                                    BadgeTone.transfer,
                                },
                              ),
                              if (isVoice) ...[
                                const SizedBox(width: AppSpacing.s6),
                                const AppStatusBadge(
                                  label: 'صوتي',
                                  tone: BadgeTone.gold,
                                  icon: Icons.mic_rounded,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: AppSpacing.s8),
                          Text(
                            heroTitle,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.s4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$sign ${MoneyFormatter.format(amount: tx.amount)}',
                              textDirection: TextDirection.rtl,
                              style: AppTypography.moneyHero.copyWith(
                                color: typeColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s4),
                          Text(
                            'المعادل: ${MoneyFormatter.format(amount: tx.amount, era: CurrencyEra.oldEra)}',
                            textDirection: TextDirection.rtl,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: f.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s16),

                  FadeSlideIn(
                    index: 1,
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s16,
                        vertical: AppSpacing.s4,
                      ),
                      child: Column(
                        children: [
                          for (final (i, row) in rows.indexed) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                indent: 48,
                                color: theme.colorScheme.outlineVariant,
                              ),
                            row,
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s20),

                  FadeSlideIn(
                    index: 2,
                    child: Row(
                      children: [
                        Expanded(
                          child: AppButton.tonal(
                            label: 'تعديل الحركة',
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            onPressed: () {
                              Navigator.of(context).pop();
                              TransactionEditorScreen.show(
                                context,
                                initialTransaction: tx,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        Expanded(
                          child: AppButton.outlined(
                            label: 'حذف الحركة',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: f.expense,
                            ),
                            backgroundColor: f.expense.withValues(alpha: 0.5),
                            foregroundColor: f.expense,
                            onPressed: () => _delete(context, ref, tx),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    FinancialTransaction tx,
  ) async {
    final f = context.finance;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: AppIconTile(
          icon: Icons.delete_outline_rounded,
          color: f.expense,
          size: 48,
        ),
        title: const Text('تأكيد الحذف'),
        content: const Text(
          'هل أنت متأكد من حذف هذه الحركة؟ سيتم تعديل الأرصدة تلقائياً ويمكنك التراجع فوراً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: f.expense),
            child: const Text('نعم، احذف'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    final repo = ref.read(transactionsRepositoryProvider);
    await repo.voidTransaction(tx.id);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('تم حذف الحركة'),
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () => repo.restoreTransaction(tx.id),
          ),
        ),
      );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.title,
    required this.value,
    required this.icon,
    this.color,
    this.multiline = false,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color? color;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final label = Text(
      title,
      style: theme.textTheme.bodySmall?.copyWith(
        color: context.finance.textMuted,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
      child: Row(
        crossAxisAlignment: multiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          AppIconTile(icon: icon, color: color, size: 36),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: multiline
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(height: 2),
                      Text(value, style: valueStyle),
                    ],
                  )
                : Row(
                    children: [
                      Flexible(child: label),
                      const SizedBox(width: AppSpacing.s12),
                      Expanded(
                        flex: 2,
                        child: Text(
                          value,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: valueStyle,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
