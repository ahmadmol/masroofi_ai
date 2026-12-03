import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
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
import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/savings_circle.dart';
import 'savings_circle_editor_sheet.dart';
import 'savings_circles_controller.dart';

/// تبويب الجمعيات (ROSCA) في شاشة أموالي.
class SavingsCirclesTabView extends ConsumerWidget {
  const SavingsCirclesTabView({
    super.key,
    this.inNestedScroll = false,
    this.masked = false,
    this.era = CurrencyEra.newEra,
  });

  final bool inNestedScroll;
  final bool masked;
  final CurrencyEra era;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(savingsCirclesProvider);

    return async.when(
      loading: () => MoneyHubTabScroll(
        inNestedScroll: inNestedScroll,
        storageKey: 'hub-circles',
        children: const [
          Padding(
            padding: EdgeInsets.all(AppSpacing.s32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
      error: (error, _) => MoneyHubTabScroll(
        inNestedScroll: inNestedScroll,
        storageKey: 'hub-circles',
        children: [
          AppErrorState.readFailure(
            error: error,
            onRetry: () => ref.invalidate(savingsCirclesProvider),
          ),
        ],
      ),
      data: (circles) => _CirclesList(
        circles: circles,
        inNestedScroll: inNestedScroll,
        masked: masked,
        era: era,
      ),
    );
  }
}

class _CirclesList extends ConsumerWidget {
  const _CirclesList({
    required this.circles,
    required this.inNestedScroll,
    required this.masked,
    required this.era,
  });

  final List<SavingsCircle> circles;
  final bool inNestedScroll;
  final bool masked;
  final CurrencyEra era;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final now = DateTime.now();
    final active = circles.where((c) => !c.archived).toList()
      ..sort((a, b) {
        // الأقرب دوراً أولاً، والمستلمة بعدها.
        if (a.received != b.received) return a.received ? 1 : -1;
        return a.monthsUntilMyTurn(now).compareTo(b.monthsUntilMyTurn(now));
      });
    final archived = circles.where((c) => c.archived).toList();

    final running = active.where((c) => !c.isFinished(now)).toList();
    final monthlyTotal = running.fold<int>(
      0,
      (s, c) => s + c.monthlyShareQirsh,
    );
    final net = active.fold<int>(0, (s, c) => s + c.netPositionQirsh);

    void add() => SavingsCircleEditorSheet.show(context);

    final children = <Widget>[
      if (active.isNotEmpty) ...[
        FadeSlideIn(
          child: Row(
            children: [
              Expanded(
                child: HubStatTile(
                  label: 'أقساطك كل شهر',
                  qirsh: monthlyTotal,
                  color: f.gold,
                  softColor: f.goldSoft,
                  icon: Icons.calendar_month_rounded,
                  masked: masked,
                  era: era,
                  caption: arabicCount(
                    running.length,
                    one: 'جمعية شغّالة',
                    two: 'جمعيتان شغّالتان',
                    few: 'جمعيات شغّالة',
                    many: 'جمعية شغّالة',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: HubStatTile(
                  label: net >= 0 ? 'إلك بالجمعيات' : 'عليك للجمعيات',
                  qirsh: net.abs(),
                  color: net >= 0 ? f.income : f.expense,
                  softColor: net >= 0 ? f.incomeSoft : f.expenseSoft,
                  icon: net >= 0
                      ? Icons.savings_rounded
                      : Icons.pending_actions_rounded,
                  masked: masked,
                  era: era,
                  caption: net >= 0 ? 'مدفوع ولسا ما قبضته' : 'أقساط بعد القبض',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
      ],
      AppSectionHeader(
        title: 'جمعياتك',
        subtitle: active.isEmpty ? null : 'الأقرب دوراً أولاً',
        actionLabel: active.isEmpty ? null : 'جمعية جديدة',
        onAction: add,
      ),
      if (active.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: Icons.groups_rounded,
            title: 'ما عندك جمعيات',
            description:
                'الجمعية: كل شهر بتدفع قسط ثابت مع أصحابك، وبدورك بتقبض المبلغ كلّه. سجّلها هون لتعرف دورك وكم دفعت.',
            actionLabel: 'إضافة جمعية',
            onActionPressed: add,
          ),
        )
      else
        for (var i = 0; i < active.length; i++)
          FadeSlideIn(
            index: i + 1,
            child: _CircleCard(
              circle: active[i],
              now: now,
              masked: masked,
              era: era,
            ),
          ),
      if (archived.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.s8),
        AppCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: AppIconTile(
                icon: Icons.inventory_2_outlined,
                color: f.textMuted,
                size: 36,
              ),
              title: const Text('جمعيات مؤرشفة'),
              subtitle: Text('${archived.length} مخفية'),
              children: [
                for (final c in archived)
                  ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      c.isCompleted ? 'خلصت' : syrianMonthLabel(c.startMonth),
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => _run(
                            context,
                            () => ref
                                .read(savingsCirclesProvider.notifier)
                                .setArchived(c.id, archived: false),
                          ),
                          child: const Text('استعادة'),
                        ),
                        IconButton(
                          tooltip: 'حذف نهائي',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: f.expense,
                          ),
                          onPressed: () => _confirmDelete(context, ref, c),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ];

    return MoneyHubTabScroll(
      inNestedScroll: inNestedScroll,
      storageKey: 'hub-circles',
      children: children,
    );
  }
}

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          FailureMessages.forUser(error, fallback: 'تعذّر الحفظ. حاول مجدداً.'),
        ),
      ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  SavingsCircle circle,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('حذف الجمعية'),
      content: Text(
        'رح تنحذف «${circle.name}» مع سجل أقساطها من هالجهاز ولا يمكن التراجع. الحركات المسجلة بدفترك (إن وجدت) بتضل.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('تراجع'),
        ),
        AppButton.danger(
          height: 44,
          onPressed: () => Navigator.pop(ctx, true),
          label: 'حذف',
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await _run(
    context,
    () => ref.read(savingsCirclesProvider.notifier).remove(circle.id),
  );
}

class _CircleCard extends ConsumerWidget {
  const _CircleCard({
    required this.circle,
    required this.now,
    required this.masked,
    required this.era,
  });

  final SavingsCircle circle;
  final DateTime now;
  final bool masked;
  final CurrencyEra era;

  String _fmt(int qirsh) => masked
      ? '••••'
      : MoneyFormatter.format(
          amount: MoneyAmount.fromQirsh(qirsh),
          era: era,
          abbreviateCurrency: true,
        );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final raw = circle.rawRoundAt(now);
    final started = circle.hasStarted(now);
    final finished = circle.isFinished(now);
    final until = circle.monthsUntilMyTurn(now);
    final currentRound = circle.currentRound(now);
    final currentPaid = started && !finished && circle.isRoundPaid(raw);
    final overdue = circle.overdueRoundsCount(now);

    final (String roundLabel, BadgeTone roundTone) = !started
        ? ('تبدأ ${syrianMonthLabel(circle.startMonth)}', BadgeTone.neutral)
        : finished
        ? ('خلصت الأدوار', BadgeTone.neutral)
        : ('الدور $currentRound من ${circle.membersCount}', BadgeTone.brand);

    final (String turnLabel, BadgeTone turnTone, IconData turnIcon) =
        circle.received
        ? ('قبضتها ✓', BadgeTone.income, Icons.task_alt_rounded)
        : until > 0
        ? (
            until == 1
                ? 'الشهر الجاي'
                : until == 2
                ? 'بعد شهرين'
                : 'بعد $until أشهر',
            BadgeTone.gold,
            Icons.hourglass_top_rounded,
          )
        : until == 0
        ? ('هالشهر دورك!', BadgeTone.gold, Icons.celebration_rounded)
        : ('فات دورك؟ أكّد القبض', BadgeTone.warning, Icons.help_outline_rounded);

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      onTap: () => SavingsCircleEditorSheet.show(context, initial: circle),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(icon: Icons.groups_rounded, color: f.gold, size: 44),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      circle.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${_fmt(circle.monthlyShareQirsh)} بالشهر · ${circle.membersCount} أعضاء',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'خيارات الجمعية',
                icon: Icon(Icons.more_vert_rounded, color: f.textFaint),
                onSelected: (v) {
                  switch (v) {
                    case 'edit':
                      SavingsCircleEditorSheet.show(context, initial: circle);
                    case 'unreceive':
                      _run(
                        context,
                        () => ref
                            .read(savingsCirclesProvider.notifier)
                            .setReceived(circle.id, received: false),
                      );
                    case 'archive':
                      _run(
                        context,
                        () => ref
                            .read(savingsCirclesProvider.notifier)
                            .setArchived(circle.id, archived: true),
                      );
                    case 'delete':
                      _confirmDelete(context, ref, circle);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                  if (circle.received)
                    const PopupMenuItem(
                      value: 'unreceive',
                      child: Text('إلغاء تعليم القبض'),
                    ),
                  const PopupMenuItem(value: 'archive', child: Text('أرشفة')),
                  const PopupMenuItem(value: 'delete', child: Text('حذف')),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          // المبلغ الكلي + الدور الحالي
          Container(
            padding: const EdgeInsets.all(AppSpacing.s12),
            decoration: BoxDecoration(
              color: f.surfaceWarm,
              borderRadius: AppRadius.br16,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'المبلغ اللي بينقبض',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: f.textMuted,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: MaskableAmount(
                          qirsh: circle.totalPotQirsh,
                          masked: masked,
                          era: era,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: f.gold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AppStatusBadge(label: roundLabel, tone: roundTone),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: [
              Icon(Icons.star_rounded, size: 18, color: f.gold),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'دوري: الشهر ${circle.myTurnIndex} (${syrianMonthLabel(circle.myTurnMonth)})',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AppStatusBadge(
                label: turnLabel,
                tone: turnTone,
                icon: turnIcon,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          _RoundsGrid(
            circle: circle,
            now: now,
            onToggle: (round) => _run(
              context,
              () => ref
                  .read(savingsCirclesProvider.notifier)
                  .setRoundPaid(
                    circle.id,
                    round,
                    paid: !circle.isRoundPaid(round),
                  ),
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            'اضغط على أي دور لتعليمه مدفوع أو لا',
            style: theme.textTheme.labelSmall?.copyWith(color: f.textFaint),
          ),
          const SizedBox(height: AppSpacing.s12),
          AppProgressBar(
            value: circle.paidRoundsCount / circle.membersCount,
            height: 6,
            color: f.income,
          ),
          const SizedBox(height: AppSpacing.s6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'دفعت ${circle.paidRoundsCount} من ${circle.membersCount} أقساط · ${_fmt(circle.paidAmountQirsh)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ),
              if (overdue > 0)
                AppStatusBadge(
                  label: 'متأخر $overdue',
                  icon: Icons.error_outline_rounded,
                  tone: BadgeTone.expense,
                  dense: true,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Row(
            children: [
              if (started && !finished)
                Expanded(
                  child: currentPaid
                      ? Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: f.incomeSoft,
                            borderRadius: AppRadius.br16,
                          ),
                          child: Text(
                            'قسط هالشهر مسجّل ✓',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: f.income,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : AppButton.tonal(
                          height: 44,
                          isFullWidth: true,
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: 'سجّلت دفعة هذا الشهر',
                          onPressed: () => _confirmMovement(
                            context,
                            ref,
                            circle,
                            round: raw,
                          ),
                        ),
                ),
              if (started && !finished && !circle.received)
                const SizedBox(width: AppSpacing.s8),
              if (started && !circle.received)
                Expanded(
                  child: AppButton.outlined(
                    height: 44,
                    isFullWidth: true,
                    icon: const Icon(Icons.savings_outlined, size: 18),
                    label: 'استلمت الجمعية',
                    onPressed: () => _confirmMovement(context, ref, circle),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// تأكيد دفع قسط ([round] != null) أو قبض الجمعية، مع خيار تسجيل حركة في الدفتر.
Future<void> _confirmMovement(
  BuildContext context,
  WidgetRef ref,
  SavingsCircle circle, {
  int? round,
}) async {
  final isPayment = round != null;
  final ledger = ref.read(ledgerReadModelProvider).asData?.value;
  final accounts = ledger?.activeAccounts ?? const [];
  String? accountId = ledger?.primaryAccount?.id;
  var record = false;
  final amount = isPayment ? circle.monthlyShareQirsh : circle.totalPotQirsh;
  final sessionKey = const Uuid().v4();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final theme = Theme.of(ctx);
        final f = ctx.finance;
        return AlertDialog(
          title: Text(isPayment ? 'قسط الدور $round' : 'قبض الجمعية'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isPayment
                      ? 'رح نعلّم قسط ${syrianMonthLabel(circle.monthForRound(round))} بـ«${circle.name}» كمدفوع.'
                      : 'رح نعلّم إنك قبضت «${circle.name}».',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.s12),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.s12),
                  decoration: BoxDecoration(
                    color: isPayment ? f.expenseSoft : f.incomeSoft,
                    borderRadius: AppRadius.br12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(isPayment ? 'المبلغ' : 'المبلغ الكلي'),
                      ),
                      MaskableAmount(
                        qirsh: amount,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isPayment ? f.expense : f.income,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: record,
                  onChanged: accounts.isEmpty
                      ? null
                      : (v) => setState(() => record = v),
                  title: Text(
                    isPayment
                        ? 'سجّلها كمصروف بدفتري'
                        : 'سجّلها كدخل بدفتري',
                  ),
                  subtitle: Text(
                    accounts.isEmpty
                        ? 'أضف حساباً أولاً لتسجيل الحركة'
                        : 'اختياري — بتنحسب من رصيد الحساب',
                  ),
                ),
                AnimatedSize(
                  duration: AppMotion.of(ctx, AppMotion.normal),
                  child: record
                      ? DropdownButtonFormField<String>(
                          initialValue: accountId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'الحساب',
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.br12,
                            ),
                          ),
                          items: [
                            for (final a in accounts)
                              DropdownMenuItem(value: a.id, child: Text(a.name)),
                          ],
                          onChanged: (v) => setState(() => accountId = v),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: record && accountId == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('تأكيد'),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed != true || !context.mounted) return;

  try {
    if (record && accountId != null) {
      await ref
          .read(transactionsRepositoryProvider)
          .recordTransaction(
            type: isPayment ? TransactionType.expense : TransactionType.income,
            amountNewSypQirsh: amount,
            accountId: accountId!,
            categoryId: isPayment ? 'cat_other_expense' : 'cat_other_income',
            note: isPayment
                ? 'جمعية: ${circle.name} — الدور $round'
                : 'جمعية: ${circle.name} — قبض',
            occurredAtUtc: DateTime.now().toUtc(),
            idempotencyKey: isPayment
                ? 'form:circle_pay:${circle.id}:r$round:$sessionKey'
                : 'form:circle_receive:${circle.id}:$sessionKey',
          );
    }
    final notifier = ref.read(savingsCirclesProvider.notifier);
    if (isPayment) {
      await notifier.setRoundPaid(circle.id, round, paid: true);
    } else {
      await notifier.setReceived(circle.id, received: true);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isPayment
              ? (record ? 'سُجّل القسط وانخصم من الحساب' : 'تم تعليم القسط مدفوع')
              : (record ? 'مبروك! انضاف المبلغ لحسابك' : 'مبروك! تم تعليم القبض'),
        ),
      ),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          FailureMessages.forUser(
            error,
            fallback: 'تعذّر الحفظ. ما تغيّر شي، حاول مجدداً.',
          ),
        ),
      ),
    );
  }
}

/// شبكة الأدوار: مدفوع ✓ / مستحق / متأخر / قادم، مع تمييز دوري بنجمة ذهبية.
class _RoundsGrid extends StatelessWidget {
  const _RoundsGrid({
    required this.circle,
    required this.now,
    required this.onToggle,
  });

  final SavingsCircle circle;
  final DateTime now;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var r = 1; r <= circle.membersCount; r++)
          Builder(
            builder: (context) {
              final status = circle.statusOf(r, now);
              final isMine = r == circle.myTurnIndex;
              final (Color fg, Color bg) = switch (status) {
                CircleRoundStatus.paid => (f.income, f.incomeSoft),
                CircleRoundStatus.due => (f.warning, f.warningSoft),
                CircleRoundStatus.overdue => (f.expense, f.expenseSoft),
                CircleRoundStatus.upcoming => (
                  f.textMuted,
                  theme.colorScheme.surfaceContainer,
                ),
              };
              final statusText = switch (status) {
                CircleRoundStatus.paid => 'مدفوع',
                CircleRoundStatus.due => 'مستحق هالشهر',
                CircleRoundStatus.overdue => 'متأخر',
                CircleRoundStatus.upcoming => 'قادم',
              };
              return Tooltip(
                message:
                    'الدور $r · ${syrianMonthLabel(circle.monthForRound(r))} · $statusText${isMine ? ' · دوري' : ''}',
                child: Semantics(
                  button: true,
                  label: 'الدور $r، $statusText${isMine ? '، دوري' : ''}',
                  child: InkWell(
                    onTap: () => onToggle(r),
                    borderRadius: AppRadius.br12,
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.fast),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: AppRadius.br12,
                        border: Border.all(
                          color: isMine
                              ? f.gold
                              : status == CircleRoundStatus.due
                              ? f.warning
                              : bg,
                          width: isMine ? 2 : 1,
                        ),
                      ),
                      child: status == CircleRoundStatus.paid
                          ? Icon(Icons.check_rounded, size: 18, color: fg)
                          : Text(
                              '$r',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: isMine ? f.gold : fg,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
