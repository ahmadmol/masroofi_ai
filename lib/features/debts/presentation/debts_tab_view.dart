import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../accounts/presentation/money_hub_widgets.dart';
import '../domain/financial_debt.dart';
import 'debt_editor_sheet.dart';
import 'debt_payment_sheet.dart';
import 'debt_tags.dart';

/// فلاتر قائمة الديون.
enum DebtFilter {
  all('الكل'),
  receivables('لي'),
  payables('عليّ'),
  workAdvances('سلف العمل');

  const DebtFilter(this.label);
  final String label;
}

/// عرض تبويب الديون والسلف
class DebtsTabView extends ConsumerStatefulWidget {
  const DebtsTabView({
    super.key,
    this.inNestedScroll = false,
    this.masked = false,
    this.era = CurrencyEra.newEra,
  });

  /// داخل [NestedScrollView] شاشة أموالي.
  final bool inNestedScroll;

  /// إخفاء المبالغ.
  final bool masked;
  final CurrencyEra era;

  @override
  ConsumerState<DebtsTabView> createState() => _DebtsTabViewState();
}

class _DebtsTabViewState extends ConsumerState<DebtsTabView> {
  DebtFilter _filter = DebtFilter.all;

  bool _matches(FinancialDebt d) => switch (_filter) {
    DebtFilter.all => true,
    DebtFilter.receivables => d.type == DebtType.lend,
    DebtFilter.payables => d.type == DebtType.borrow,
    DebtFilter.workAdvances => DebtTags.isWorkAdvance(d),
  };

  void _add() {
    DebtEditorSheet.show(
      context,
      defaultType: _filter == DebtFilter.payables ||
              _filter == DebtFilter.workAdvances
          ? DebtType.borrow
          : DebtType.lend,
      presetWorkAdvance: _filter == DebtFilter.workAdvances,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final model = ref.watch(ledgerReadModelProvider).asData?.value;
    final debts = model?.activeDebts ?? const <FinancialDebt>[];
    final receivables = model?.getTotalReceivablesRemainingQirsh() ?? 0;
    final payables = model?.getTotalPayablesRemainingQirsh() ?? 0;
    final net = receivables - payables;

    final openReceivables = debts
        .where((d) => d.type == DebtType.lend && !d.isFullySettled)
        .length;
    final openPayables = debts
        .where((d) => d.type == DebtType.borrow && !d.isFullySettled)
        .length;
    final workAdvanceRemaining = debts
        .where(DebtTags.isWorkAdvance)
        .fold<int>(0, (s, d) => s + d.remainingAmountNewSypQirsh);

    final open =
        debts.where((d) => !d.isFullySettled && _matches(d)).toList()
          ..sort(_byUrgency);
    final settled = debts
        .where((d) => d.isFullySettled && _matches(d))
        .toList();

    String people(int n) => n == 0
        ? 'ولا حدا'
        : arabicCount(
            n,
            one: 'شخص واحد',
            two: 'شخصان',
            few: 'أشخاص',
            many: 'شخصاً',
          );

    final children = <Widget>[
      FadeSlideIn(
        child: Row(
          children: [
            Expanded(
              child: HubStatTile(
                label: 'لي عند الناس',
                qirsh: receivables,
                color: f.income,
                softColor: f.incomeSoft,
                icon: Icons.south_west_rounded,
                masked: widget.masked,
                era: widget.era,
                caption: people(openReceivables),
                onTap: () => setState(() => _filter = DebtFilter.receivables),
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: HubStatTile(
                label: 'عليّ للناس',
                qirsh: payables,
                color: f.expense,
                softColor: f.expenseSoft,
                icon: Icons.north_east_rounded,
                masked: widget.masked,
                era: widget.era,
                caption: people(openPayables),
                onTap: () => setState(() => _filter = DebtFilter.payables),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.s10),
      FadeSlideIn(
        index: 1,
        child: AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s12,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    Icons.balance_rounded,
                    size: 18,
                    color: net >= 0 ? f.income : f.expense,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      net == 0
                          ? 'الذمم متعادلة'
                          : net > 0
                          ? 'الصافي لصالحك'
                          : 'الصافي عليك',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  MaskableAmount(
                    qirsh: net.abs(),
                    masked: widget.masked,
                    era: widget.era,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: net >= 0 ? f.income : f.expense,
                    ),
                  ),
                ],
              ),
              if (workAdvanceRemaining > 0) ...[
                const Divider(height: AppSpacing.s20),
                Row(
                  children: [
                    Icon(Icons.work_history_rounded, size: 18, color: f.warning),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: Text(
                        'متبقي من سلف الشغل',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    MaskableAmount(
                      qirsh: workAdvanceRemaining,
                      masked: widget.masked,
                      era: widget.era,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: f.warning,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.s16),
      HubSegmentedControl<DebtFilter>(
        segments: const [
          HubSegment(DebtFilter.all, 'الكل'),
          HubSegment(DebtFilter.receivables, 'لي', icon: Icons.south_west_rounded),
          HubSegment(DebtFilter.payables, 'عليّ', icon: Icons.north_east_rounded),
          HubSegment(
            DebtFilter.workAdvances,
            'سلف العمل',
            icon: Icons.work_outline_rounded,
          ),
        ],
        selected: _filter,
        onChanged: (v) => setState(() => _filter = v),
      ),
      const SizedBox(height: AppSpacing.s12),
      AppSectionHeader(
        title: _filter == DebtFilter.workAdvances
            ? 'سلف على الراتب'
            : 'الديون المفتوحة',
        subtitle: open.isEmpty ? null : 'الأقرب استحقاقاً أولاً',
        actionLabel: 'تسجيل جديد',
        onAction: model == null ? null : _add,
      ),
      if (open.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: _filter == DebtFilter.workAdvances
                ? Icons.work_outline_rounded
                : Icons.handshake_outlined,
            title: _filter == DebtFilter.workAdvances
                ? 'ما في سلف من الشغل'
                : 'ما في ديون مفتوحة',
            description: _filter == DebtFilter.workAdvances
                ? 'إذا أخدت سلفة على راتبك سجّلها هون لتعرف كم بقي عليك'
                : 'سجّل المصاري اللي سلّفتها لغيرك أو اللي استلفتها، وتابع السداد خطوة بخطوة',
            actionLabel: 'تسجيل دين أو سلفة',
            onActionPressed: model == null ? null : _add,
          ),
        )
      else
        for (var i = 0; i < open.length; i++)
          FadeSlideIn(
            index: i,
            child: _DebtCard(
              debt: open[i],
              masked: widget.masked,
              era: widget.era,
            ),
          ),
      if (settled.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.s8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: AppIconTile(
                icon: Icons.task_alt_rounded,
                color: f.income,
                size: 36,
              ),
              title: const Text('المسددة'),
              subtitle: Text('${settled.length} مسكّرة بالكامل'),
              childrenPadding: const EdgeInsets.fromLTRB(
                AppSpacing.s12,
                0,
                AppSpacing.s12,
                AppSpacing.s12,
              ),
              children: [
                for (final d in settled)
                  _DebtCard(debt: d, masked: widget.masked, era: widget.era),
              ],
            ),
          ),
        ),
      ],
    ];

    return MoneyHubTabScroll(
      inNestedScroll: widget.inNestedScroll,
      storageKey: 'hub-debts',
      children: children,
    );
  }

  /// المتأخر أولاً، ثم الأقرب استحقاقاً، ثم الأحدث.
  static int _byUrgency(FinancialDebt a, FinancialDebt b) {
    if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
    final ad = a.dueDateUtc;
    final bd = b.dueDateUtc;
    if (ad != null && bd != null) return ad.compareTo(bd);
    if (ad != null) return -1;
    if (bd != null) return 1;
    return b.occurredAtUtc.compareTo(a.occurredAtUtc);
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.debt,
    required this.masked,
    required this.era,
  });

  final FinancialDebt debt;
  final bool masked;
  final CurrencyEra era;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final isLend = debt.type == DebtType.lend;
    final isWork = DebtTags.isWorkAdvance(debt);
    final tone = isLend ? f.income : f.expense;
    final kindLabel = isWork
        ? 'سلفة من الشغل'
        : isLend
        ? 'إلك عنده'
        : 'إله عندك';
    final pct = (debt.settlementPercentage * 100).round();

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      onTap: () => context.push('/debts/${debt.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(
                icon: isWork
                    ? Icons.work_history_rounded
                    : isLend
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                color: isWork ? f.warning : tone,
                size: 44,
                circle: true,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.contactName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        AppStatusBadge(
                          label: kindLabel,
                          tone: isWork
                              ? BadgeTone.warning
                              : isLend
                              ? BadgeTone.income
                              : BadgeTone.expense,
                          dense: true,
                        ),
                        ?_dueBadge(),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: MaskableAmount(
                        qirsh: debt.remainingAmountNewSypQirsh,
                        masked: masked,
                        era: era,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: debt.isFullySettled ? f.textMuted : tone,
                        ),
                      ),
                    ),
                    Text(
                      debt.isFullySettled ? 'مسدد' : 'متبقي',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          AppProgressBar(
            value: debt.settlementPercentage,
            height: 6,
            color: debt.isFullySettled ? f.income : tone,
          ),
          const SizedBox(height: AppSpacing.s8),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'مسدد $pct% من ',
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: MaskableAmount(
                          qirsh: debt.amountNewSypQirsh,
                          masked: masked,
                          era: era,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: f.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ),
              if (!debt.isFullySettled)
                TextButton.icon(
                  onPressed: () => DebtPaymentSheet.show(context, debt),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.brPill,
                    ),
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: Text(isLend ? 'استلمت دفعة' : 'دفعت دفعة'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget? _dueBadge() {
    final due = debt.dueDateUtc?.toLocal();
    if (due == null || debt.isFullySettled) return null;
    final today = DateTime.now();
    final days = DateTime(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime(today.year, today.month, today.day)).inDays;
    if (debt.isOverdue && days < 0) {
      return AppStatusBadge(
        label: 'متأخر ${-days} يوم',
        tone: BadgeTone.expense,
        icon: Icons.error_outline_rounded,
        dense: true,
      );
    }
    if (days == 0) {
      return const AppStatusBadge(
        label: 'يستحق اليوم',
        tone: BadgeTone.warning,
        icon: Icons.schedule_rounded,
        dense: true,
      );
    }
    if (days <= 7) {
      return AppStatusBadge(
        label: switch (days) {
          1 => 'بكرا',
          2 => 'بعد يومين',
          _ => 'بعد $days أيام',
        },
        tone: BadgeTone.warning,
        icon: Icons.schedule_rounded,
        dense: true,
      );
    }
    return AppStatusBadge(
      label: '${due.day} ${syrianMonthNames[due.month - 1]}',
      icon: Icons.event_rounded,
      dense: true,
    );
  }
}
