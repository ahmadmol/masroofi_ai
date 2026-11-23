import '../../../core/design_system/components/amount_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';

/// الفترات الزمنية للتقارير المالية
enum ReportPeriod {
  today('اليوم'),
  week('هذا الأسبوع'),
  month('هذا الشهر'),
  year('هذا العام');

  const ReportPeriod(this.label);
  final String label;
}

/// شاشة التقارير المالية والتحليلات المحاسبية الشاملة
///
/// تعرض مؤشرات اليوم، الأسبوع، الشهر، والعام المشتقة بدقة من دفتر الحسابات،
/// مع عزل تام للديون والسلف عن حركات الدخل والمصروف العادية،
/// وعرض صافي الثروة والمؤشرات البيانية لتوزيع المصاريف.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _selectedPeriod = ReportPeriod.month;

  (DateTime startUtc, DateTime endUtc) _getPeriodBounds(
    ReportPeriod period,
    DateTime now,
    WeekStartDay weekStartsOn,
  ) {
    switch (period) {
      case ReportPeriod.today:
        final startToday = DateTime(now.year, now.month, now.day).toUtc();
        final endToday = DateTime(now.year, now.month, now.day + 1).toUtc();
        return (startToday, endToday);
      case ReportPeriod.week:
        final daysSinceStart = (now.weekday - weekStartsOn.weekdayNumber) % 7;
        final startWeekLocal = DateTime(
          now.year,
          now.month,
          now.day - daysSinceStart,
        );
        final endWeekLocal = DateTime(
          now.year,
          now.month,
          now.day - daysSinceStart + 7,
        );
        return (startWeekLocal.toUtc(), endWeekLocal.toUtc());
      case ReportPeriod.month:
        final startMonth = DateTime(now.year, now.month, 1).toUtc();
        final endMonth = DateTime(now.year, now.month + 1, 1).toUtc();
        return (startMonth, endMonth);
      case ReportPeriod.year:
        final startYear = DateTime(now.year, 1, 1).toUtc();
        final endYear = DateTime(now.year + 1, 1, 1).toUtc();
        return (startYear, endYear);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider).asData?.value;
    const era = CurrencyEra.newEra;
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('التقارير المالية')),
      body: ledgerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) {
          final now = widget.now();
          final (startSelected, endSelected) = _getPeriodBounds(
            _selectedPeriod,
            now,
            settings?.weekStartsOn ?? WeekStartDay.saturday,
          );

          final cashFlow = model.summarizeCashFlow(startSelected, endSelected);
          final periodExpense = cashFlow.expenseQirsh;
          final periodIncome = cashFlow.incomeQirsh;
          final periodNet = periodIncome - periodExpense;

          final netWealth = model.getTotalNetWealthQirsh();
          final receivables = model.getTotalReceivablesRemainingQirsh();
          final payables = model.getTotalPayablesRemainingQirsh();

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            children: [
              // محدد الفترة الزمنية
              Container(
                padding: const EdgeInsets.all(AppSpacing.s4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: AppRadius.br16,
                ),
                child: Row(
                  children: ReportPeriod.values.map((p) {
                    final isSelected = p == _selectedPeriod;
                    return Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() => _selectedPeriod = p);
                        },
                        borderRadius: AppRadius.br12,
                        child: Semantics(
                          selected: isSelected,
                          child: AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.s8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : Colors.transparent,
                              borderRadius: AppRadius.br12,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              p.label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: isSelected
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // بطاقة ملخص الفترة المختارة
              Text(
                'ملخص ${_selectedPeriod.label}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Column(
                  children: [
                    _buildReportMetricRow(
                      label: 'المصاريف الفعلية',
                      qirsh: periodExpense,
                      color: const Color(0xFFEF4444),
                      era: era,
                      theme: theme,
                    ),
                    const Divider(height: AppSpacing.s20),
                    _buildReportMetricRow(
                      label: 'الدخل المحصل',
                      qirsh: periodIncome,
                      color: const Color(0xFF10B981),
                      era: era,
                      theme: theme,
                    ),
                    const Divider(height: AppSpacing.s20),
                    _buildReportMetricRow(
                      label: 'صافي الحركة المالية',
                      qirsh: periodNet,
                      color: periodNet >= 0
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                      era: era,
                      theme: theme,
                      showSign: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s24),

              // توزيع أعلى التصنيفات صرفاً في الفترة المختارة
              Text(
                'توزيع المصاريف (${_selectedPeriod.label})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              _buildTopCategoriesCard(
                model: model,
                catExpenses: cashFlow.expensesByCategory,
                totalExpenseQirsh: periodExpense,
                era: era,
                theme: theme,
              ),
              const SizedBox(height: AppSpacing.s24),

              // بطاقة الموقف المالي الشامل (صافي الثروة والديون المعزولة)
              Text(
                'الموقف المالي وصافي الثروة',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            'صافي الثروة المحسوب',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s8),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                netWealth != null
                                    ? MoneyFormatter.format(
                                        amount: MoneyAmount.fromQirsh(
                                          netWealth,
                                        ),
                                        era: era,
                                      )
                                    : 'غير محدد بدقة',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: AppSpacing.s20),
                    _buildReportMetricRow(
                      label: 'أموال لنا عند الآخرين (ذمم مدينة)',
                      qirsh: receivables,
                      color: const Color(0xFF10B981),
                      era: era,
                      theme: theme,
                    ),
                    const Divider(height: AppSpacing.s20),
                    _buildReportMetricRow(
                      label: 'ديون علينا للآخرين (ذمم دائنة)',
                      qirsh: payables,
                      color: const Color(0xFFF59E0B),
                      era: era,
                      theme: theme,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s24),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTopCategoriesCard({
    required LedgerReadModel model,
    required Map<String?, int> catExpenses,
    required int totalExpenseQirsh,
    required CurrencyEra era,
    required ThemeData theme,
  }) {
    if (totalExpenseQirsh <= 0) {
      return AppCard(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Center(
          child: Text(
            'لا توجد مصاريف مسجلة لهذه الفترة حتى الآن.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodySmall?.color,
            ),
          ),
        ),
      );
    }

    final sortedEntries = catExpenses.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        children: sortedEntries.map((entry) {
          final cat = model.categories[entry.key];
          final catName = cat?.name ?? 'أخرى';
          final fraction = entry.value / totalExpenseQirsh;
          final percent = (fraction * 100).toStringAsFixed(1);

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        catName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(
                      '$percent%',
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s4),
                AmountText(
                  amount: MoneyAmount.fromQirsh(entry.value),
                  era: era,
                  abbreviateCurrency: true,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.s6),
                // شريط بياني بصري لنسبة الصرف
                ClipRRect(
                  borderRadius: AppRadius.br8,
                  child: LinearProgressIndicator(
                    semanticsLabel: catName,
                    semanticsValue: '$percent%',
                    value: fraction.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildReportMetricRow({
    required String label,
    required int qirsh,
    required Color color,
    required CurrencyEra era,
    required ThemeData theme,
    bool showSign = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          flex: 3,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          flex: 2,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AmountText(
              amount: MoneyAmount.fromQirsh(qirsh),
              era: era,
              showSign: showSign,
              abbreviateCurrency: true,
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
        ),
      ],
    );
  }
}
