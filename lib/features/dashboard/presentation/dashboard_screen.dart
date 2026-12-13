import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_names.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_balance_card.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_loading_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/components/masroofi_logo.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/security/dashboard_visibility.dart';
import '../../categories/presentation/category_icons.dart';
import '../../settings/presentation/notifications_sheet.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/day_details_screen.dart';
import '../../transactions/presentation/transaction_details_screen.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';
import '../../voice_capture/presentation/voice_capture_sheet.dart';

import 'spending_curve.dart';

const _arabicMonths = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];
const _arabicWeekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

/// مصروف اليوم وتدفقات الشهر، إجراءات سريعة، إنفاق الأسبوع وآخر الحركات.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: settingsAsync.when(
          loading: () => const AppLoadingState(),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(settingsControllerProvider),
          ),
          data: (settings) => ledgerAsync.when(
            loading: () => const AppLoadingState(),
            error: (err, _) => AppErrorState.readFailure(
              error: err,
              onRetry: () => ref.invalidate(ledgerReadModelProvider),
            ),
            data: (model) => _DashboardBody(
              model: model,
              isMasked: settings.maskAmountsOnDashboard,
              onToggleMask: () async {
                final reveal = settings.maskAmountsOnDashboard;
                if (reveal && !await verifyDashboardFingerprint(context)) {
                  return;
                }
                if (!context.mounted) return;
                await ref
                    .read(settingsControllerProvider.notifier)
                    .updateMaskAmountsOnDashboard(!reveal);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.model,
    required this.isMasked,
    required this.onToggleMask,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final VoidCallback onToggleMask;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    final endToday = DateTime(now.year, now.month, now.day + 1);
    final startMonth = DateTime(now.year, now.month);
    final endMonth = DateTime(now.year, now.month + 1);
    final todayExpense = model.getExpensesInWindowQirsh(
      startToday.toUtc(),
      endToday.toUtc(),
    );
    final month = model.summarizeCashFlow(startMonth.toUtc(), endMonth.toUtc());
    final recent = model.activeTransactions.take(6).toList();
    var i = 0;
    Widget item(Widget child) => FadeSlideIn(index: i++, child: child);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        item(_Header(now: now)),
        const SizedBox(height: AppSpacing.s12),
        item(
          AppBalanceCard(
            preferredCurrencyEra: CurrencyEra.newEra,
            isMasked: isMasked,
            onToggleMask: onToggleMask,
            todayExpenseQirsh: todayExpense,
            monthIncomeQirsh: month.incomeQirsh,
            monthExpenseQirsh: month.expenseQirsh,
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        item(const _QuickActions()),
        const SizedBox(height: AppSpacing.s16),
        item(_WeekSpendCard(model: model, isMasked: isMasked, now: now)),
        const SizedBox(height: AppSpacing.s16),
        item(
          AppSectionHeader(
            title: 'آخر الحركات',
            actionLabel: recent.isEmpty ? null : 'السجل الكامل',
            onAction: () => context.go(RouteNames.transactions),
          ),
        ),
        if (recent.isEmpty)
          item(const _EmptyRecent())
        else
          for (final tx in recent)
            item(
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                child: _TxTile(tx: tx, model: model, isMasked: isMasked),
              ),
            ),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final unread = ref.watch(unreadNotificationCountProvider);
    final hour = now.hour;
    final greeting = hour < 12
        ? 'صباح الخير'
        : hour < 18
        ? 'نهارك سعيد'
        : 'مساء الخير';
    final date =
        '${_arabicWeekdays[now.weekday - 1]}، ${now.day} ${_arabicMonths[now.month - 1]}';

    Widget action(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      int badge = 0,
    }) {
      return Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.br16,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadius.br16,
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 22),
                if (badge > 0)
                  PositionedDirectional(
                    top: 8,
                    end: 9,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: f.expense,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        const MasroofiLogo(size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: theme.textTheme.titleLarge),
              Text(date, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        action(
          Icons.notifications_none_rounded,
          'الإشعارات',
          () => NotificationsSheet.show(context),
          badge: unread,
        ),
        const SizedBox(width: 8),
        action(
          Icons.settings_outlined,
          'الإعدادات',
          () => context.push(RouteNames.settings),
        ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final theme = Theme.of(context);
    Widget tile(String label, IconData icon, Color color, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.br20,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                AppIconTile(icon: icon, color: color, size: 44, iconSize: 23),
                const SizedBox(height: 6),
                Text(label, maxLines: 1, style: theme.textTheme.labelMedium),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          'مصروف',
          Icons.north_east_rounded,
          f.expense,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.expense,
          ),
        ),
        tile(
          'دخل',
          Icons.south_west_rounded,
          f.income,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.income,
          ),
        ),
        tile(
          'تحويل',
          Icons.swap_horiz_rounded,
          f.transfer,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.transfer,
          ),
        ),
        tile(
          'بجملة',
          Icons.edit_note_rounded,
          f.gold,
          () => showVoiceCaptureSheet(context, startWithText: true),
        ),
      ],
    );
  }
}

class _WeekSpendCard extends StatelessWidget {
  const _WeekSpendCard({
    required this.model,
    required this.isMasked,
    required this.now,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = [
      for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
    ];
    final values = [
      for (final d in days)
        model.getExpensesInWindowQirsh(
          d.toUtc(),
          DateTime(d.year, d.month, d.day + 1).toUtc(),
        ),
    ];
    final total = values.fold<int>(0, (a, b) => a + b);

    return AppCard(
      onTap: () => context.go(RouteNames.reports),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إنفاق آخر 7 أيام', style: theme.textTheme.titleSmall),
                    Text(
                      'اضغط على يوم لعرض تفاصيله',
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              if (!isMasked)
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AmountText(
                        amount: MoneyAmount.fromQirsh(total),
                        abbreviateCurrency: true,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SpendingCurve(
            days: days,
            expenses: values,
            era: CurrencyEra.newEra,
            masked: isMasked,
            onDay: (day) => DayDetailsScreen.show(context, day),
          ),
        ],
      ),
    );
  }
}

class _TxTile extends StatelessWidget {
  const _TxTile({
    required this.tx,
    required this.model,
    required this.isMasked,
  });

  final FinancialTransaction tx;
  final LedgerReadModel model;
  final bool isMasked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final cat = tx.categoryId != null ? model.categories[tx.categoryId] : null;
    final acc = model.accounts[tx.accountId];
    final (Color color, IconData fallback) = switch (tx.type) {
      TransactionType.expense => (f.expense, Icons.north_east_rounded),
      TransactionType.income => (f.income, Icons.south_west_rounded),
      TransactionType.transfer => (f.transfer, Icons.swap_horiz_rounded),
    };
    final iconColor = cat == null
        ? color
        : CategoryIcons.getColor(cat.colorToken, theme);
    final title = (tx.note?.trim().isNotEmpty ?? false)
        ? tx.note!.trim()
        : cat?.name ??
              (tx.type == TransactionType.transfer
                  ? 'تحويل داخلي'
                  : 'حركة مالية');
    final at = tx.occurredAtUtc.toLocal();
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final today = DateTime.now();
    final isToday =
        at.year == today.year && at.month == today.month && at.day == today.day;
    final when = isToday ? time : '${at.day}/${at.month} · $time';

    return AppCard(
      onTap: () => TransactionDetailsScreen.show(context, tx.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          AppIconTile(
            icon: cat != null ? CategoryIcons.getIcon(cat.iconKey) : fallback,
            color: iconColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (tx.source == TransactionSource.voice) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.mic_rounded, size: 14, color: f.gold),
                    ],
                  ],
                ),
                Text(
                  [cat?.name, acc?.name, when]
                      .whereType<String>()
                      .where((s) => s.isNotEmpty && s != title)
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: isMasked
                  ? const Text('••••', semanticsLabel: 'المبلغ مخفي')
                  : AmountText(
                      amount: tx.type == TransactionType.expense
                          ? -tx.amount
                          : tx.amount,
                      era: tx.displayCurrency,
                      showSign: tx.type == TransactionType.income,
                      abbreviateCurrency: true,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRecent extends StatelessWidget {
  const _EmptyRecent();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const AppIconTile(icon: Icons.receipt_long_rounded, size: 56),
          const SizedBox(height: 10),
          Text('لا توجد حركات بعد', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'اضغط زر الميكروفون وقل مثلاً «اشتريت خبز بخمس تلاف»، أو أضف حركة يدوياً.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
