import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_bottom_sheet.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_loading_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/security/dashboard_visibility.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../voice_capture/presentation/voice_capture_sheet.dart';
import '../data/event_sourced_transactions_repository.dart';
import '../domain/financial_transaction.dart';
import 'day_details_screen.dart';
import 'transaction_details_screen.dart';
import 'transaction_editor_screen.dart';
import 'widgets/history_dates.dart';
import 'widgets/history_filter.dart';
import 'widgets/history_filter_bar.dart';
import 'widgets/history_widgets.dart';

/// شاشة «السجل»: كل ما يخرج من الجيب وما يدخل إليه (مصاريف، دخل، تحويلات)
/// مع بحث وفلاتر وملخص للفترة وتجميع حسب اليوم.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  late final TextEditingController _searchController = TextEditingController(
    text: ref.read(historyFilterProvider).query,
  );
  final FocusNode _searchFocus = FocusNode();
  late bool _searching = _searchController.text.isNotEmpty;

  bool _showTotals = false;

  /// حركات حُذفت بالسحب وما زال الدفتر لم يعكس حذفها بعد.
  final Set<String> _hidden = {};

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _searchController.clear();
    ref.read(historyFilterProvider.notifier).setQuery('');
    _searchFocus.unfocus();
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    final model = ledgerAsync.asData?.value;
    final hasAny = model?.activeTransactions.isNotEmpty ?? false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(context, hasAny ? model : null),
            Expanded(
              child: ledgerAsync.when(
                skipLoadingOnReload: true,
                loading: () => const AppLoadingState(),
                error: (err, _) => AppErrorState.readFailure(
                  error: err,
                  onRetry: () => ref.invalidate(ledgerReadModelProvider),
                ),
                data: (model) => model.activeTransactions.isEmpty
                    ? _buildFirstRun(context)
                    : _buildHistory(context, model),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openFilters(LedgerReadModel model) async {
    await AppBottomSheet.show<void>(
      context: context,
      title: 'تصفية السجل',
      child: HistoryFilterBar(model: model),
    );
    if (!mounted) return;
    final query = ref.read(historyFilterProvider).query;
    if (_searchController.text != query) _searchController.text = query;
  }

  Widget _buildHeader(BuildContext context, LedgerReadModel? model) {
    final filter = ref.watch(historyFilterProvider);
    final theme = Theme.of(context);
    final f = context.finance;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s8,
        AppSpacing.s8,
      ),
      child: SizedBox(
        height: 48,
        child: AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.normal),
          switchInCurve: AppMotion.curveEnter,
          switchOutCurve: AppMotion.curveExit,
          child: _searching
              ? Row(
                  key: const ValueKey('history-search-open'),
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('history-search-field'),
                        controller: _searchController,
                        focusNode: _searchFocus,
                        textInputAction: TextInputAction.search,
                        onChanged: ref
                            .read(historyFilterProvider.notifier)
                            .setQuery,
                        decoration: InputDecoration(
                          hintText:
                              'ابحث بالملاحظة أو التصنيف أو الحساب أو المبلغ',
                          isDense: true,
                          filled: true,
                          fillColor: theme.colorScheme.surface,
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: f.textMuted,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.s12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.brPill,
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: AppRadius.brPill,
                            borderSide: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: AppRadius.brPill,
                            borderSide: BorderSide(
                              color: theme.colorScheme.primary,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق البحث',
                      onPressed: _closeSearch,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                )
              : Row(
                  key: const ValueKey('history-search-closed'),
                  children: [
                    Expanded(
                      child: Text(
                        'السجل',
                        key: const ValueKey('history-title'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (model != null)
                      IconButton(
                        key: const ValueKey('history-filters'),
                        tooltip: 'تصفية السجل',
                        onPressed: () => _openFilters(model),
                        icon: Badge(
                          isLabelVisible: filter.isCustomized,
                          child: const Icon(Icons.tune_rounded),
                        ),
                      ),
                    IconButton(
                      tooltip: 'بحث',
                      onPressed: _openSearch,
                      icon: const Icon(Icons.search_rounded),
                    ),
                    const SizedBox(width: AppSpacing.s4),
                    IconButton.filled(
                      key: const ValueKey('history-add'),
                      tooltip: 'إضافة حركة مالية',
                      onPressed: () => TransactionEditorScreen.show(
                        context,
                        initialType: filter.type ?? TransactionType.expense,
                      ),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildFirstRun(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s24,
      ),
      children: [
        const SizedBox(height: AppSpacing.s48),
        FadeSlideIn(
          child: AppEmptyState(
            iconData: Icons.receipt_long_rounded,
            title: 'سجلك فارغ حتى الآن',
            description:
                'قل ما صرفته أو قبضته بصوتك، وسيظهر هنا كل ما يخرج من جيبك وما يدخل إليه.',
            actionLabel: 'سجّل بصوتك',
            onActionPressed: () => showVoiceCaptureSheet(context),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Center(
          child: AppButton.text(
            label: 'إضافة يدوية',
            icon: const Icon(Icons.edit_note_rounded, size: 20),
            onPressed: () => TransactionEditorScreen.show(context),
          ),
        ),
      ],
    );
  }

  Widget _buildHistory(BuildContext context, LedgerReadModel model) {
    final filter = ref.watch(historyFilterProvider);
    final settings = ref.watch(settingsControllerProvider).asData?.value;
    final masked = settings?.maskAmountsOnDashboard ?? true;

    // الدفتر لحق بالحذف: لم نعد بحاجة لإخفاء هذه الحركات محلياً.
    _hidden.removeWhere((id) => model.transactions[id]?.isDeleted ?? true);

    final now = DateTime.now();
    final result = applyHistoryFilter(
      model,
      filter,
      now: now,
      hiddenIds: _hidden,
    );

    final entries = <_Entry>[
      const _OverviewEntry(),
      if (_showTotals) const _SummaryEntry(CurrencyEra.newEra),
      if (_showTotals && (result.usdIncome != 0 || result.usdExpense != 0))
        const _SummaryEntry(CurrencyEra.usd),
    ];
    if (result.transactions.isEmpty) {
      entries.add(const _NoMatchEntry());
    } else {
      // الحركات مرتبة تنازلياً، فالتجميع حسب اليوم المحلي متتالٍ.
      final days = <(DateTime, List<FinancialTransaction>)>[];
      for (final tx in result.transactions) {
        final local = tx.occurredAtUtc.toLocal();
        final day = DateTime(local.year, local.month, local.day);
        if (days.isEmpty || days.last.$1 != day) days.add((day, []));
        days.last.$2.add(tx);
      }
      for (final (day, txs) in days) {
        final nets = _showTotals ? <String, int>{} : const <String, int>{};
        if (_showTotals) {
          for (final tx in txs) {
            if (tx.isTransfer) continue;
            nets[tx.currencyCode] =
                (nets[tx.currencyCode] ?? 0) +
                (tx.isIncome ? tx.amountNewSypQirsh : -tx.amountNewSypQirsh);
          }
        }
        entries
          ..add(_DayEntry(day, txs.length, nets))
          ..addAll(txs.map(_TxEntry.new));
      }
    }

    final caption = [
      _periodCaption(filter),
      if (filter.type != null) filter.type!.displayName,
      '${result.transactions.length} حركة',
    ].join(' · ');

    return ListView.builder(
      key: const PageStorageKey('history-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s4,
        AppSpacing.s16,
        AppSpacing.s24,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final Widget child = switch (entry) {
          _OverviewEntry() => Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: const ValueKey('history-toggle-totals'),
                  style: TextButton.styleFrom(
                    alignment: AlignmentDirectional.centerStart,
                  ),
                  onPressed: () => setState(() => _showTotals = !_showTotals),
                  icon: Icon(
                    _showTotals
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    semanticLabel: _showTotals ? 'إخفاء الملخص' : 'عرض الملخص',
                  ),
                  label: Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              IconButton(
                tooltip: masked ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                icon: Icon(
                  masked
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: settings == null
                    ? null
                    : () async {
                        if (masked &&
                            !await verifyDashboardFingerprint(context)) {
                          return;
                        }
                        if (!mounted || !context.mounted) return;
                        await ref
                            .read(settingsControllerProvider.notifier)
                            .updateMaskAmountsOnDashboard(!masked);
                      },
              ),
            ],
          ),
          _SummaryEntry(:final currency) => HistorySummaryStrip(
            caption: currency == CurrencyEra.usd ? 'دولار' : 'ليرة سورية',
            era: currency,
            incomeQirsh: currency == CurrencyEra.usd
                ? result.usdIncome
                : result.incomeQirsh,
            expenseQirsh: currency == CurrencyEra.usd
                ? result.usdExpense
                : result.expenseQirsh,
            masked: masked,
          ),
          _NoMatchEntry() => _buildNoMatch(context, filter),
          _DayEntry(:final day, :final count, :final nets) => HistoryDayHeader(
            key: ValueKey('history-day-${day.toIso8601String()}'),
            day: day,
            count: count,
            nets: nets,
            masked: masked,
            onTap: () => DayDetailsScreen.show(context, day),
          ),
          _TxEntry(:final tx) => _buildRow(context, model, tx, masked),
        };
        return index < 12 ? FadeSlideIn(index: index, child: child) : child;
      },
    );
  }

  String _periodCaption(HistoryFilter filter) {
    final range = filter.customRange;
    return switch (filter.period) {
      HistoryPeriod.all => 'كل الفترات',
      HistoryPeriod.custom when range != null =>
        '${HistoryDates.shortDate(range.start)} – ${HistoryDates.shortDate(range.end)}',
      final p => p.label,
    };
  }

  Widget _buildNoMatch(BuildContext context, HistoryFilter filter) {
    final notifier = ref.read(historyFilterProvider.notifier);
    final onlyPeriod = !filter.isCustomized;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s32),
      child: AppEmptyState(
        iconData: onlyPeriod
            ? Icons.event_available_rounded
            : Icons.filter_list_off_rounded,
        title: onlyPeriod ? 'لا حركات هذا الشهر بعد' : 'لا حركات مطابقة',
        description: onlyPeriod
            ? 'لم تُسجَّل أي حركة منذ بداية الشهر. اعرض كل الفترات لرؤية السجل الأقدم.'
            : 'جرّب كلمات بحث أخرى أو امسح بعض الفلاتر.',
        actionLabel: onlyPeriod ? 'عرض كل الفترات' : 'مسح الفلاتر',
        onActionPressed: onlyPeriod
            ? () => notifier.setPeriod(HistoryPeriod.all)
            : () {
                _searchController.clear();
                notifier.reset();
              },
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    LedgerReadModel model,
    FinancialTransaction tx,
    bool masked,
  ) {
    final f = context.finance;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Dismissible(
        key: ValueKey('history-tx-${tx.id}'),
        direction: DismissDirection.horizontal,
        dismissThresholds: const {
          DismissDirection.startToEnd: 0.3,
          DismissDirection.endToStart: 0.35,
        },
        background: HistorySwipeBackground(
          icon: Icons.edit_rounded,
          label: 'تعديل',
          color: scheme.primary,
          background: f.surfaceMint,
          alignment: AlignmentDirectional.centerStart,
        ),
        secondaryBackground: HistorySwipeBackground(
          icon: Icons.delete_outline_rounded,
          label: 'حذف',
          color: f.expense,
          background: f.expenseSoft,
          alignment: AlignmentDirectional.centerEnd,
        ),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            TransactionEditorScreen.show(context, initialTransaction: tx);
            return false;
          }
          return _confirmDelete(context);
        },
        onDismissed: (_) => _delete(tx),
        child: HistoryTransactionTile(
          key: ValueKey('history-row-${tx.id}'),
          masked: masked,
          tx: tx,
          model: model,
          onTap: () => TransactionDetailsScreen.show(context, tx.id),
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final f = context.finance;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: AppIconTile(
          icon: Icons.delete_outline_rounded,
          color: f.expense,
          size: 48,
        ),
        title: const Text('حذف الحركة؟'),
        content: const Text(
          'ستُعدَّل الأرصدة تلقائياً، ويمكنك التراجع فوراً من الشريط السفلي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: f.expense),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _delete(FinancialTransaction tx) async {
    setState(() => _hidden.add(tx.id));
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(transactionsRepositoryProvider);
    try {
      await repo.voidTransaction(tx.id);
    } catch (_) {
      if (mounted) setState(() => _hidden.remove(tx.id));
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر حذف الحركة. حاول مرة أخرى.')),
      );
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('تم حذف الحركة'),
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () async {
              try {
                await repo.restoreTransaction(tx.id);
                if (mounted) setState(() => _hidden.remove(tx.id));
              } catch (_) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('تعذّر استرجاع الحركة.')),
                );
              }
            },
          ),
        ),
      );
  }
}

sealed class _Entry {
  const _Entry();
}

class _OverviewEntry extends _Entry {
  const _OverviewEntry();
}

class _SummaryEntry extends _Entry {
  const _SummaryEntry(this.currency);
  final CurrencyEra currency;
}

class _NoMatchEntry extends _Entry {
  const _NoMatchEntry();
}

class _DayEntry extends _Entry {
  const _DayEntry(this.day, this.count, this.nets);
  final DateTime day;
  final int count;
  final Map<String, int> nets;
}

class _TxEntry extends _Entry {
  const _TxEntry(this.tx);
  final FinancialTransaction tx;
}
