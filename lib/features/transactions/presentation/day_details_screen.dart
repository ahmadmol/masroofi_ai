import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../reports/domain/report_aggregator.dart';
import '../../reports/presentation/widgets/report_common.dart';
import '../../settings/presentation/settings_controller.dart';
import 'transaction_details_screen.dart';
import 'transaction_editor_screen.dart';

/// شاشة تفاصيل يوم محدد (Day Details)
class DayDetailsScreen extends ConsumerWidget {
  const DayDetailsScreen({super.key, required this.date, this.currencyCode});

  final DateTime date;
  final String? currencyCode;

  /// تُفتح فوق الغلاف (بدون شريط التنقل العائم) لتبقى أزرارها ظاهرة.
  static void show(
    BuildContext context,
    DateTime date, {
    String? currencyCode,
  }) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (ctx) =>
            DayDetailsScreen(date: date, currencyCode: currencyCode),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    final settings = ref.watch(settingsControllerProvider).asData?.value;
    ReportDisplay display(String currency) => ReportDisplay(
      era: currency == 'USD'
          ? CurrencyEra.usd
          : settings?.preferredCurrencyEra == CurrencyEra.oldEra
          ? CurrencyEra.oldEra
          : CurrencyEra.newEra,
      masked: settings?.maskAmountsOnDashboard ?? true,
    );
    final now = DateTime.now();
    final day = ReportAggregator.dateOnly(date);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ArabicDates.fullDay(day, now: now),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'تفاصيل اليوم',
              style: theme.textTheme.labelSmall?.copyWith(color: f.textMuted),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => TransactionEditorScreen.show(
          context,
          initialDate: date,
          initialCurrencyEra: CurrencyEra.forCurrency(currencyCode ?? 'SYP'),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة حركة لهذا اليوم'),
      ),
      body: ledgerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) {
          PeriodReport dayReport(String currency) => ReportAggregator.aggregate(
            currencyCode: currency,
            transactions: model.transactions.values,
            period: ReportPeriod.day,
            anchor: day,
            now: now,
          );
          final mainCurrency = currencyCode ?? 'SYP';
          final report = dayReport(mainCurrency);
          final dollars = currencyCode == null ? dayReport('USD') : null;
          final txs = [...report.transactions, ...?dollars?.transactions]
            ..sort((a, b) => b.occurredAtUtc.compareTo(a.occurredAtUtc));

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s8,
              AppSpacing.s16,
              128,
            ),
            children: [
              FadeSlideIn(
                child: _DaySummaryCard(
                  report: report,
                  display: display(mainCurrency),
                ),
              ),
              if (dollars != null && !dollars.isEmpty) ...[
                const SizedBox(height: AppSpacing.s12),
                _DaySummaryCard(report: dollars, display: display('USD')),
              ],
              const SizedBox(height: AppSpacing.s20),
              AppSectionHeader(
                title: 'حركات اليوم',
                subtitle: txs.isEmpty
                    ? null
                    : txs.length == 1
                    ? 'حركة واحدة'
                    : '${txs.length} حركات',
                icon: Icons.receipt_long_rounded,
              ),
              if (txs.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.s24),
                  child: AppEmptyState(
                    iconData: Icons.wb_sunny_outlined,
                    title: 'لا توجد حركات في هذا اليوم',
                    description:
                        'يمكنك إضافة مصروف أو دخل أو تحويل لهذا التاريخ من زر الإضافة أدناه.',
                  ),
                )
              else
                for (var i = 0; i < txs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: FadeSlideIn(
                      index: i + 1,
                      child: ReportTransactionTile(
                        transaction: txs[i],
                        model: model,
                        display: display(txs[i].currencyCode),
                        onTap: () =>
                            TransactionDetailsScreen.show(context, txs[i].id),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _DaySummaryCard extends StatelessWidget {
  const _DaySummaryCard({required this.report, required this.display});

  final PeriodReport report;
  final ReportDisplay display;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final net = report.netQirsh;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  label: 'المصروف',
                  icon: Icons.north_east_rounded,
                  color: f.expense,
                  child: ReportAmount(
                    qirsh: report.expenseQirsh,
                    display: display,
                    color: f.expense,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 48,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
                color: theme.colorScheme.outlineVariant,
              ),
              Expanded(
                child: _SummaryStat(
                  label: 'الدخل',
                  icon: Icons.south_west_rounded,
                  color: f.income,
                  child: ReportAmount(
                    qirsh: report.incomeQirsh,
                    display: display,
                    color: f.income,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: [
              Text(
                'صافي اليوم',
                style: theme.textTheme.bodySmall?.copyWith(color: f.textMuted),
              ),
              const SizedBox(width: AppSpacing.s8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ReportAmount(
                    qirsh: net,
                    display: display,
                    showSign: true,
                    color: net >= 0 ? f.income : f.expense,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
              const Spacer(),
              if (report.transferCount > 0)
                AppStatusBadge(
                  label: '${report.transferCount} تحويل',
                  tone: BadgeTone.transfer,
                  icon: Icons.swap_horiz_rounded,
                  dense: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.icon,
    required this.color,
    required this.child,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIconTile(icon: icon, color: color, size: 28, iconSize: 16),
            const SizedBox(width: AppSpacing.s8),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.finance.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: child,
        ),
      ],
    );
  }
}
