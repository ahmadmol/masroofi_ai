import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../accounts/presentation/money_hub_widgets.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_icons.dart';
import '../../obligations/data/obligation_payments.dart';
import '../../obligations/data/obligations_repository.dart';
import '../../obligations/domain/obligation_schedule.dart';
import '../../obligations/domain/recurring_obligation.dart';
import '../../obligations/presentation/obligation_editor_sheet.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';
import '../domain/category_budget.dart';
import 'budget_copy_sheet.dart';
import 'budget_editor_sheet.dart';

/// نسبة التحذير من الاقتراب من سقف الميزانية.
const double kBudgetWarningRatio = 0.85;

/// عرض تبويب الميزانيات والالتزامات المتكررة
class BudgetsAndObligationsTabView extends ConsumerStatefulWidget {
  const BudgetsAndObligationsTabView({
    super.key,
    this.initialBudgetMonth,
    this.inNestedScroll = false,
    this.masked = false,
    this.era = CurrencyEra.newEra,
  });

  final DateTime? initialBudgetMonth;

  /// داخل [NestedScrollView] شاشة أموالي.
  final bool inNestedScroll;
  final bool masked;
  final CurrencyEra era;

  @override
  ConsumerState<BudgetsAndObligationsTabView> createState() =>
      _BudgetsAndObligationsTabViewState();
}

/// ملخص ميزانية شهر كامل.
class _MonthBudgetSummary {
  _MonthBudgetSummary({
    required this.limitQirsh,
    required this.spentQirsh,
    required this.unbudgetedSpentQirsh,
    required this.daysLeft,
    required this.isPast,
  });

  final int limitQirsh;
  final int spentQirsh;
  final int unbudgetedSpentQirsh;

  /// الأيام المتبقية بما فيها اليوم (0 لشهر منتهٍ).
  final int daysLeft;
  final bool isPast;

  int get remainingQirsh => limitQirsh - spentQirsh;
  double get ratio => limitQirsh <= 0 ? 0 : spentQirsh / limitQirsh;
  int? get perDayQirsh =>
      daysLeft > 0 && remainingQirsh > 0 ? remainingQirsh ~/ daysLeft : null;
}

int _daysLeftIn(DateTime month, DateTime now) {
  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final monthIndex = month.year * 12 + month.month;
  final nowIndex = now.year * 12 + now.month;
  if (monthIndex < nowIndex) return 0;
  if (monthIndex > nowIndex) return daysInMonth;
  return daysInMonth - now.day + 1;
}

class _BudgetsAndObligationsTabViewState
    extends ConsumerState<BudgetsAndObligationsTabView> {
  late DateTime _budgetMonth = widget.initialBudgetMonth ?? DateTime.now();
  bool _openingPayment = false;

  void _changeMonth(int offset) {
    setState(() {
      _budgetMonth = DateTime(_budgetMonth.year, _budgetMonth.month + offset);
    });
  }

  String _fmt(int qirsh) => widget.masked
      ? '••••'
      : MoneyFormatter.format(
          amount: MoneyAmount.fromQirsh(qirsh),
          era: widget.era,
          abbreviateCurrency: true,
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final ledger = ref.watch(ledgerReadModelProvider);
    final ledgerModel = ledger.asData?.value;

    final now = DateTime.now();
    final previousMonth = DateTime(_budgetMonth.year, _budgetMonth.month - 1);
    final previousBudgets = <String, CategoryBudget>{};
    final categoryNames = <String, String>{};
    final activeBudgets = <CategoryBudget>[];
    final archivedTargetCategories = <String>{};

    if (ledgerModel != null) {
      for (final budget in ledgerModel.budgets.values) {
        if (budget.year == _budgetMonth.year &&
            budget.month == _budgetMonth.month) {
          if (budget.archived) {
            archivedTargetCategories.add(budget.categoryId);
          } else {
            activeBudgets.add(budget);
          }
        }
        if (!budget.archived &&
            budget.year == previousMonth.year &&
            budget.month == previousMonth.month) {
          final category = ledgerModel.categories[budget.categoryId];
          if (category != null &&
              category.kind == CategoryKind.expense &&
              !category.archived) {
            previousBudgets.putIfAbsent(category.id, () => budget);
            categoryNames[category.id] = category.name;
          }
        }
      }
      // A copied budget keeps its original idempotency key after archival.
      previousBudgets.removeWhere(
        (categoryId, _) => archivedTargetCategories.contains(categoryId),
      );
    }
    final activeObligations = ledgerModel?.activeObligations ?? [];
    void addBudget() => BudgetEditorSheet.show(context, month: _budgetMonth);

    // تقدّم كل ميزانية + ملخص الشهر.
    final progress = <String, BudgetProgress?>{};
    _MonthBudgetSummary? summary;
    if (ledgerModel != null && activeBudgets.isNotEmpty) {
      var limit = 0;
      var spent = 0;
      for (final b in activeBudgets) {
        final p = ledgerModel.getBudgetProgress(
          b.categoryId,
          _budgetMonth.year,
          _budgetMonth.month,
        );
        progress[b.id] = p;
        limit += b.amountNewSypQirsh;
        spent += p?.spentAmountNewSypQirsh ?? 0;
      }
      final start = DateTime.utc(_budgetMonth.year, _budgetMonth.month);
      final end = DateTime.utc(_budgetMonth.year, _budgetMonth.month + 1);
      final budgeted = activeBudgets.map((b) => b.categoryId).toSet();
      final byCategory = ledgerModel.summarizeCashFlow(start, end);
      final unbudgeted = byCategory.expensesByCategory.entries
          .where((e) => !budgeted.contains(e.key))
          .fold<int>(0, (s, e) => s + e.value);
      final daysLeft = _daysLeftIn(_budgetMonth, now);
      summary = _MonthBudgetSummary(
        limitQirsh: limit,
        spentQirsh: spent,
        unbudgetedSpentQirsh: unbudgeted,
        daysLeft: daysLeft,
        isPast: daysLeft == 0,
      );
      activeBudgets.sort(
        (a, b) => (progress[b.id]?.progressRatio ?? 0).compareTo(
          progress[a.id]?.progressRatio ?? 0,
        ),
      );
    }

    final isCurrentMonth =
        _budgetMonth.year == now.year && _budgetMonth.month == now.month;

    final children = <Widget>[
      // ---------------------------------------------------------------
      // محدد الشهر
      // ---------------------------------------------------------------
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: AppRadius.brPill,
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => _changeMonth(-1),
              tooltip: 'الشهر السابق',
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                DateFormat.yMMMM('ar_SY').format(_budgetMonth),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (!isCurrentMonth)
              TextButton(
                onPressed: () => setState(() => _budgetMonth = now),
                child: const Text('الحالي'),
              ),
            IconButton(
              onPressed: () => _changeMonth(1),
              tooltip: 'الشهر التالي',
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.s12),

      if (summary != null) ...[
        FadeSlideIn(child: _buildOverallCard(context, summary)),
        const SizedBox(height: AppSpacing.s16),
      ],

      // ---------------------------------------------------------------
      // ميزانيات التصنيفات
      // ---------------------------------------------------------------
      AppSectionHeader(
        title: 'ميزانيات التصنيفات',
        subtitle: activeBudgets.isEmpty
            ? 'حط سقف لكل نوع مصروف'
            : 'الأقرب للحد أولاً',
        actionLabel: 'تحديد ميزانية',
        onAction: ledgerModel == null ? null : addBudget,
      ),

      if (ledger.hasError)
        Text(
          FailureMessages.forUser(
            ledger.error!,
            fallback: 'تعذّر قراءة الميزانيات والالتزامات.',
          ),
        )
      else if (ledgerModel == null)
        const Center(child: CircularProgressIndicator())
      else if (activeBudgets.isEmpty && previousBudgets.isNotEmpty)
        AppCard(
          backgroundColor: f.surfaceMint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIconTile(
                    icon: Icons.content_copy_rounded,
                    color: theme.colorScheme.primary,
                    size: 40,
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Text(
                      'هالشهر بلا ميزانيات. بدك تكمّل على نفس سقوف الشهر الماضي؟ فيك تعدّل المبالغ قبل الحفظ.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.br16),
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.copy_all_rounded, size: 18),
                onPressed: () {
                  final month = _budgetMonth;
                  showModalBottomSheet<void>(
                    context: context,
                    useRootNavigator: true,
                    isScrollControlled: true,
                    isDismissible: false,
                    enableDrag: false,
                    backgroundColor: Colors.transparent,
                    builder: (_) => BudgetCopySheet(
                      month: month,
                      source: previousBudgets.values.toList(),
                      categoryNames: categoryNames,
                    ),
                  );
                },
                label: Text(
                  'انسخ ميزانيات الشهر الماضي (${previousBudgets.length} تصنيف)',
                ),
              ),
            ],
          ),
        )
      else if (activeBudgets.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: Icons.donut_large_rounded,
            title: 'لسا ما حددت ميزانية',
            description:
                'حط سقف شهري لكل تصنيف (أكل، مواصلات، فواتير…) ونحنا منبّهك لما تقرب منه',
            actionLabel: 'تحديد ميزانية الآن',
            onActionPressed: addBudget,
          ),
        )
      else
        for (var i = 0; i < activeBudgets.length; i++)
          FadeSlideIn(
            index: i,
            child: _buildBudgetCard(
              context,
              activeBudgets[i],
              progress[activeBudgets[i].id],
              ledgerModel.categories[activeBudgets[i].categoryId],
              summary?.daysLeft ?? 0,
              () => BudgetEditorSheet.show(
                context,
                initialBudget: activeBudgets[i],
              ),
            ),
          ),

      const SizedBox(height: AppSpacing.s20),

      // ---------------------------------------------------------------
      // الالتزامات المتكررة
      // ---------------------------------------------------------------
      AppSectionHeader(
        title: 'الالتزامات المتكررة',
        subtitle: 'إيجار، فواتير، اشتراكات… ما بتنخصم لحالها',
        actionLabel: 'إضافة التزام',
        onAction: ledgerModel == null
            ? null
            : () => ObligationEditorSheet.show(context),
      ),
      if (ledgerModel != null && activeObligations.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: Icons.event_repeat_rounded,
            title: 'ما في التزامات متكررة',
            description:
                'أضف إيجار البيت، فاتورة الكهربا أو النت لتتذكر مواعيدها',
            actionLabel: 'إضافة التزام الآن',
            onActionPressed: () => ObligationEditorSheet.show(context),
          ),
        )
      else
        for (var i = 0; i < activeObligations.length; i++)
          FadeSlideIn(
            index: i,
            child: _buildObligationCard(
              context,
              activeObligations[i],
              activeObligations[i].categoryId != null
                  ? ledgerModel?.categories[activeObligations[i].categoryId!]
                  : null,
              now,
            ),
          ),
    ];

    return MoneyHubTabScroll(
      inNestedScroll: widget.inNestedScroll,
      storageKey: 'hub-budgets',
      children: children,
    );
  }

  Widget _buildOverallCard(BuildContext context, _MonthBudgetSummary s) {
    final theme = Theme.of(context);
    final f = context.finance;
    final over = s.spentQirsh > s.limitQirsh;
    final tone = s.ratio >= 1
        ? f.expense
        : s.ratio >= kBudgetWarningRatio
        ? f.warning
        : theme.colorScheme.primary;
    final perDay = s.perDayQirsh;

    final String advice;
    final IconData adviceIcon;
    Color adviceColor = theme.colorScheme.primary;
    if (over) {
      advice = 'تجاوزت ميزانية الشهر بـ ${_fmt(-s.remainingQirsh)}';
      adviceIcon = Icons.warning_amber_rounded;
      adviceColor = f.expense;
    } else if (s.isPast) {
      advice = 'خلص الشهر ووفّرت ${_fmt(s.remainingQirsh)} من ميزانيتك';
      adviceIcon = Icons.savings_rounded;
      adviceColor = f.income;
    } else if (perDay != null) {
      advice =
          'يمكنك صرف ${_fmt(perDay)} يومياً حتى نهاية الشهر (${s.daysLeft} يوم)';
      adviceIcon = Icons.tips_and_updates_rounded;
      if (s.ratio >= kBudgetWarningRatio) adviceColor = f.warning;
    } else {
      advice = 'وصلت لسقف ميزانية الشهر، خفّف المصاريف';
      adviceIcon = Icons.do_not_disturb_on_rounded;
      adviceColor = f.warning;
    }

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _BudgetRing(ratio: s.ratio, color: tone),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ميزانية الشهر',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: MaskableAmount(
                        qirsh: s.spentQirsh,
                        masked: widget.masked,
                        era: widget.era,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: over ? f.expense : null,
                        ),
                      ),
                    ),
                    Text(
                      'من أصل ${_fmt(s.limitQirsh)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s6),
                    AppStatusBadge(
                      label: over
                          ? 'تجاوز ${_fmt(-s.remainingQirsh)}'
                          : 'باقي ${_fmt(s.remainingQirsh)}',
                      tone: over
                          ? BadgeTone.expense
                          : s.ratio >= kBudgetWarningRatio
                          ? BadgeTone.warning
                          : BadgeTone.income,
                      dense: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s12,
              vertical: AppSpacing.s10,
            ),
            decoration: BoxDecoration(
              color: adviceColor.withValues(alpha: 0.08),
              borderRadius: AppRadius.br12,
            ),
            child: Row(
              children: [
                Icon(adviceIcon, size: 18, color: adviceColor),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    advice,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: adviceColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (s.unbudgetedSpentQirsh > 0) ...[
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: f.textMuted),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: Text(
                    'صرفت ${_fmt(s.unbudgetedSpentQirsh)} بتصنيفات ما إلها ميزانية',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: f.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBudgetCard(
    BuildContext context,
    CategoryBudget budget,
    BudgetProgress? progress,
    Category? category,
    int daysLeft,
    VoidCallback onEdit,
  ) {
    final theme = Theme.of(context);
    final f = context.finance;
    final limitQirsh = budget.amountNewSypQirsh;
    final spentQirsh = progress?.spentAmountNewSypQirsh ?? 0;
    final remainingQirsh = limitQirsh - spentQirsh;
    final ratio = progress?.progressRatio ?? 0.0;
    final isExceeded = spentQirsh > limitQirsh;
    final isFull = !isExceeded && ratio >= 1;
    final isNear = !isExceeded && !isFull && ratio >= kBudgetWarningRatio;
    final color = category == null
        ? theme.colorScheme.primary
        : CategoryIcons.getColor(category.colorToken, theme);
    final perDay = daysLeft > 0 && remainingQirsh > 0
        ? remainingQirsh ~/ daysLeft
        : null;

    return AppCard(
      onTap: onEdit,
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(
                icon: CategoryIcons.getIcon(category?.iconKey ?? 'category'),
                color: color,
                size: 42,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category?.name ?? 'تصنيف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'مستخدم ${(ratio * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isExceeded)
                AppStatusBadge(
                  label: 'تجاوزت بـ ${_fmt(-remainingQirsh)}',
                  tone: BadgeTone.expense,
                  icon: Icons.trending_up_rounded,
                  dense: true,
                )
              else if (isFull)
                const AppStatusBadge(
                  label: 'وصلت للحد',
                  tone: BadgeTone.expense,
                  dense: true,
                )
              else if (isNear)
                const AppStatusBadge(
                  label: 'قربت عالحد',
                  tone: BadgeTone.warning,
                  icon: Icons.warning_amber_rounded,
                  dense: true,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Semantics(
            label: 'نسبة استخدام الميزانية',
            value: '${(ratio * 100).toStringAsFixed(0)}%',
            child: AppProgressBar(value: ratio),
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'صرفت ',
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: MaskableAmount(
                          qirsh: spentQirsh,
                          masked: widget.masked,
                          era: widget.era,
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      TextSpan(text: ' من ${_fmt(limitQirsh)}'),
                    ],
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ),
              Text(
                isExceeded ? 'فوق الحد' : 'باقي ${_fmt(remainingQirsh)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isExceeded
                      ? f.expense
                      : isNear || isFull
                      ? f.warning
                      : f.income,
                ),
              ),
            ],
          ),
          if (perDay != null) ...[
            const SizedBox(height: 4),
            Text(
              'بتقدر تصرف ${_fmt(perDay)} يومياً على هالتصنيف',
              style: theme.textTheme.labelSmall?.copyWith(color: f.textFaint),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildObligationCard(
    BuildContext context,
    RecurringObligation oblg,
    Category? category,
    DateTime now,
  ) {
    final theme = Theme.of(context);
    final f = context.finance;
    final schedule = ObligationSchedule(oblg);
    final period = schedule.currentPeriod(now);
    final dueDate = schedule.dueDateFor(period);
    final status = schedule.status(now, oblg.lastPaidDateUtc);
    final paid = !schedule.needsReview && status == ObligationStatus.paid;
    final dateFormat = DateFormat.yMMMd('ar_SY');
    final dateLabel = schedule.needsReview ? 'موعد تقديري' : 'الاستحقاق';
    final dueLabel =
        '${oblg.frequency.displayName} · $dateLabel ${dateFormat.format(dueDate)}';

    final (
      BadgeTone tone,
      String statusLabel,
      IconData statusIcon,
    ) = schedule.needsReview
        ? (BadgeTone.warning, 'يحتاج مراجعة', Icons.edit_calendar_rounded)
        : switch (status) {
            ObligationStatus.paid => (
              BadgeTone.income,
              'مدفوع لهالدورة',
              Icons.check_circle_rounded,
            ),
            ObligationStatus.overdue => (
              BadgeTone.expense,
              'متأخر',
              Icons.error_outline_rounded,
            ),
            ObligationStatus.due => (
              BadgeTone.warning,
              'يستحق اليوم',
              Icons.today_rounded,
            ),
            ObligationStatus.dueSoon => (
              BadgeTone.warning,
              'قرب موعده',
              Icons.schedule_rounded,
            ),
            ObligationStatus.upcoming => (
              BadgeTone.neutral,
              'بانتظار الدفع',
              Icons.hourglass_empty_rounded,
            ),
          };
    final tint = switch (tone) {
      BadgeTone.income => f.income,
      BadgeTone.expense => f.expense,
      BadgeTone.warning => f.warning,
      _ => theme.colorScheme.primary,
    };

    return AppCard(
      onTap: () => ObligationEditorSheet.show(context, obligation: oblg),
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(
                icon: paid
                    ? Icons.check_circle_outline_rounded
                    : category != null
                    ? CategoryIcons.getIcon(category.iconKey)
                    : Icons.event_repeat_rounded,
                color: paid ? f.income : tint,
                size: 42,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      oblg.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$dueLabel${category != null ? ' · ${category.name}' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MaskableAmount(
                    qirsh: oblg.amountNewSypQirsh,
                    masked: widget.masked,
                    era: widget.era,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: [
              AppStatusBadge(
                label: statusLabel,
                tone: tone,
                icon: statusIcon,
                dense: true,
              ),
              const Spacer(),
              if (schedule.needsReview)
                TextButton(
                  onPressed: () =>
                      ObligationEditorSheet.show(context, obligation: oblg),
                  child: const Text('راجع موعد هذا الالتزام'),
                )
              else if (!paid) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => _payObligation(oblg),
                  icon: const Icon(Icons.payment_rounded, size: 16),
                  label: const Text('سجّل الدفع'),
                ),
                PopupMenuButton<void>(
                  tooltip: 'خيارات الدفع',
                  icon: Icon(Icons.more_vert_rounded, color: f.textFaint),
                  itemBuilder: (_) => [
                    PopupMenuItem<void>(
                      onTap: () => _markPaidOutside(oblg, schedule),
                      child: const Text('تعليم كمدفوع دون تسجيل مصروف'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _payObligation(RecurringObligation obligation) async {
    if (_openingPayment) return;
    _openingPayment = true;
    try {
      final payments = ref.read(obligationPaymentsProvider);
      final pending = await payments.findPending(obligation.id);
      if (!mounted) return;
      if (pending == null) {
        await TransactionEditorScreen.show(
          context,
          paymentObligation: obligation,
          initialCategoryId: obligation.categoryId,
          initialAmount: MoneyAmount.fromQirsh(obligation.amountNewSypQirsh),
        );
        return;
      }
      if (pending.expense.isDeleted ||
          pending.expense.type != TransactionType.expense) {
        _showPaymentMessage(
          'راجع الحركة المحفوظة في السجل لإكمال تعليم الدفع.',
        );
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('إكمال تعليم الدفع'),
          content: const Text(
            'حُفظ مصروف سابق لهذا الالتزام. هل تريد إكمال تعليم الدفع؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('إكمال'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await payments.finish(pending);
      _showPaymentMessage('تم إكمال تعليم الدفع.');
    } catch (error) {
      _showPaymentMessage(
        FailureMessages.forUser(
          error,
          fallback: 'تعذّر فتح الدفع أو إكماله. حاول مجدداً.',
        ),
      );
    } finally {
      _openingPayment = false;
    }
  }

  Future<void> _markPaidOutside(
    RecurringObligation obligation,
    ObligationSchedule schedule,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعليم كمدفوع'),
        content: const Text(
          'استخدم هذا الخيار إذا دُفع الالتزام من خارج حساباتك في مصروفي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final paidAt = DateTime.now();
    try {
      if (await ref
              .read(obligationPaymentsProvider)
              .findPending(obligation.id) !=
          null) {
        _showPaymentMessage('أكمل تعليم المصروف المحفوظ من «سجّل الدفع».');
        return;
      }
      if (!mounted) return;
      await ref
          .read(obligationsRepositoryProvider)
          .markObligationPaid(
            obligationId: obligation.id,
            paidDateUtc: paidAt.toUtc(),
            idempotencyKey:
                'req:oblg_paid:${obligation.id}:${schedule.periodKey(paidAt)}',
          );
      _showPaymentMessage('تم تعليم الالتزام كمدفوع.');
    } catch (error) {
      _showPaymentMessage(
        FailureMessages.forUser(
          error,
          fallback: 'تعذّر تعليم الالتزام كمدفوع.',
        ),
      );
    }
  }

  void _showPaymentMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// حلقة نسبة استهلاك ميزانية الشهر.
class _BudgetRing extends StatelessWidget {
  const _BudgetRing({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: 84,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
        duration: AppMotion.of(context, AppMotion.slow),
        curve: AppMotion.curveEnter,
        builder: (context, v, _) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.square(
              dimension: 84,
              child: CircularProgressIndicator(
                value: v,
                strokeWidth: 9,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: color.withValues(alpha: 0.14),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${(ratio * 100).round()}%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                Text(
                  'مصروف',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.finance.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
