import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/app_bottom_sheet.dart';
import '../../../../core/design_system/components/app_buttons.dart';
import '../../../../core/design_system/components/app_primitives.dart';
import '../../../../core/design_system/tokens/app_motion.dart';
import '../../../../core/design_system/tokens/app_radius.dart';
import '../../../../core/design_system/tokens/app_spacing.dart';
import '../../../../core/design_system/tokens/finance_colors.dart';
import '../../../../core/ledger/ledger_projection.dart';
import '../../../categories/domain/category.dart';
import '../../../categories/presentation/category_icons.dart';
import '../../domain/financial_transaction.dart';
import 'history_dates.dart';
import 'history_filter.dart';

/// الفلاتر الفورية داخل ورقة واحدة دون تمرير أفقي.
class HistoryFilterBar extends ConsumerWidget {
  const HistoryFilterBar({super.key, required this.model});

  final LedgerReadModel model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(historyFilterProvider);
    final notifier = ref.read(historyFilterProvider.notifier);
    final theme = Theme.of(context);

    String categoryLabel() {
      final ids = filter.categoryIds;
      if (ids.isEmpty) return 'التصنيف';
      if (ids.length == 1) {
        return model.categories[ids.first]?.name ?? 'تصنيف';
      }
      return 'التصنيفات (${ids.length})';
    }

    String periodLabel() {
      final range = filter.customRange;
      if (filter.period == HistoryPeriod.custom && range != null) {
        return '${HistoryDates.shortDate(range.start)} – '
            '${HistoryDates.shortDate(range.end)}';
      }
      return filter.period.label;
    }

    final typeChips = <(String, TransactionType?)>[
      ('الكل', null),
      ('مصروف', TransactionType.expense),
      ('دخل', TransactionType.income),
      ('تحويل', TransactionType.transfer),
    ];

    return Flexible(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('نوع الحركة', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.s8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, type) in typeChips)
                  HistoryChip(
                    key: ValueKey('history-type-${type?.code ?? 'all'}'),
                    label: label,
                    selected: filter.type == type,
                    onTap: () => notifier.setType(type),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            Text('خيارات التصفية', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.s8),
            LayoutBuilder(
              builder: (context, constraints) {
                final singleColumn =
                    constraints.maxWidth < 272 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19;
                final width = singleColumn
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 8) / 2;
                final options = [
                  HistoryChip(
                    key: const ValueKey('history-period'),
                    label: periodLabel(),
                    icon: Icons.calendar_month_rounded,
                    selected: filter.period != HistoryPeriod.thisMonth,
                    dropdown: true,
                    onTap: () => _pickPeriod(context, ref),
                    onClear: notifier.resetPeriod,
                  ),
                  HistoryChip(
                    key: const ValueKey('history-category'),
                    label: categoryLabel(),
                    icon: Icons.category_rounded,
                    selected: filter.categoryIds.isNotEmpty,
                    dropdown: true,
                    onTap: () => _pickCategories(context, ref),
                    onClear: () => notifier.setCategories(const {}),
                  ),
                  HistoryChip(
                    key: const ValueKey('history-account'),
                    label: model.accounts[filter.accountId]?.name ?? 'الحساب',
                    icon: Icons.account_balance_wallet_rounded,
                    selected: filter.accountId != null,
                    dropdown: true,
                    onTap: () => _pickAccount(context, ref),
                    onClear: () => notifier.setAccount(null),
                  ),
                  HistoryChip(
                    key: const ValueKey('history-source'),
                    label: switch (filter.source) {
                      null => 'المصدر',
                      TransactionSource.voice => 'صوتي',
                      TransactionSource.manual => 'يدوي',
                    },
                    icon: filter.source == TransactionSource.manual
                        ? Icons.edit_note_rounded
                        : Icons.mic_none_rounded,
                    selected: filter.source != null,
                    dropdown: true,
                    onTap: () => _pickSource(context, ref),
                    onClear: () => notifier.setSource(null),
                  ),
                ];
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in options)
                      SizedBox(width: width, child: option),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton.filled(
              isFullWidth: true,
              label: 'عرض النتائج',
              onPressed: () => Navigator.of(context).pop(),
            ),
            if (filter.isCustomized)
              TextButton.icon(
                onPressed: notifier.reset,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: const Text('مسح الكل'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPeriod(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(historyFilterProvider.notifier);
    final current = ref.read(historyFilterProvider);
    final picked = await AppBottomSheet.show<HistoryPeriod>(
      context: context,
      title: 'الفترة',
      child: _OptionList<HistoryPeriod>(
        options: [
          for (final p in HistoryPeriod.values)
            _Option(
              value: p,
              label: p.label,
              icon: p == HistoryPeriod.custom
                  ? Icons.date_range_rounded
                  : Icons.calendar_today_rounded,
            ),
        ],
        selected: current.period,
      ),
    );
    if (picked == null || !context.mounted) return;
    if (picked != HistoryPeriod.custom) {
      notifier.setPeriod(picked);
      return;
    }
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: current.customRange,
      helpText: 'اختر الفترة',
      saveText: 'تطبيق',
    );
    if (range != null && context.mounted) {
      notifier.setPeriod(HistoryPeriod.custom, range: range);
    }
  }

  Future<void> _pickAccount(BuildContext context, WidgetRef ref) async {
    final current = ref.read(historyFilterProvider).accountId;
    final accounts = model.accounts.values.toList()
      ..sort((a, b) {
        if (a.archived != b.archived) return a.archived ? 1 : -1;
        if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
        return a.createdAtUtc.compareTo(b.createdAtUtc);
      });
    final picked = await AppBottomSheet.show<String>(
      context: context,
      title: 'الحساب',
      child: _OptionList<String>(
        options: [
          const _Option(
            value: '',
            label: 'كل الحسابات',
            icon: Icons.all_inclusive_rounded,
          ),
          for (final a in accounts)
            _Option(
              value: a.id,
              label: a.archived ? '${a.name} (مؤرشف)' : a.name,
              icon: Icons.account_balance_wallet_rounded,
            ),
        ],
        selected: current ?? '',
      ),
    );
    if (picked == null || !context.mounted) return;
    ref
        .read(historyFilterProvider.notifier)
        .setAccount(picked.isEmpty ? null : picked);
  }

  Future<void> _pickSource(BuildContext context, WidgetRef ref) async {
    final current = ref.read(historyFilterProvider).source;
    final picked = await AppBottomSheet.show<String>(
      context: context,
      title: 'مصدر التسجيل',
      child: _OptionList<String>(
        options: const [
          _Option(value: '', label: 'الكل', icon: Icons.all_inclusive_rounded),
          _Option(value: 'voice', label: 'صوتي', icon: Icons.mic_rounded),
          _Option(
            value: 'manual',
            label: 'يدوي',
            icon: Icons.edit_note_rounded,
          ),
        ],
        selected: current?.code ?? '',
      ),
    );
    if (picked == null || !context.mounted) return;
    ref
        .read(historyFilterProvider.notifier)
        .setSource(picked.isEmpty ? null : TransactionSource.fromCode(picked));
  }

  Future<void> _pickCategories(BuildContext context, WidgetRef ref) async {
    final current = ref.read(historyFilterProvider).categoryIds;
    final picked = await AppBottomSheet.show<Set<String>>(
      context: context,
      title: 'التصنيفات',
      subtitle: 'اختر تصنيفاً أو أكثر',
      child: _CategoryMultiSelect(model: model, initial: current),
    );
    if (picked == null || !context.mounted) return;
    ref.read(historyFilterProvider.notifier).setCategories(picked);
  }
}

/// شريحة فلتر: محدّدة = تعبئة بلون العلامة مع زر × للمسح.
class HistoryChip extends StatelessWidget {
  const HistoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.dropdown = false,
    this.onClear,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool dropdown;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    final showClear = selected && onClear != null;

    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        curve: AppMotion.curveDefault,
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surface,
          borderRadius: AppRadius.brPill,
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.brPill,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: AppSpacing.s12,
                end: showClear || dropdown ? AppSpacing.s4 : AppSpacing.s12,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: AppSpacing.s4),
                  ],
                  Flexible(
                    fit: dropdown ? FlexFit.tight : FlexFit.loose,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (showClear)
                    InkResponse(
                      onTap: onClear,
                      radius: 16,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.s6),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: fg,
                          semanticLabel: 'مسح الفلتر',
                        ),
                      ),
                    )
                  else if (dropdown)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 2,
                        end: AppSpacing.s4,
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: context.finance.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Option<T> {
  const _Option({required this.value, required this.label, this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

class _OptionList<T> extends StatelessWidget {
  const _OptionList({required this.options, required this.selected});

  final List<_Option<T>> options;
  final T selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.55,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s4),
                child: Material(
                  color: option.value == selected
                      ? context.finance.surfaceMint
                      : Colors.transparent,
                  borderRadius: AppRadius.br16,
                  child: InkWell(
                    borderRadius: AppRadius.br16,
                    onTap: () => Navigator.of(context).pop(option.value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s12,
                        vertical: AppSpacing.s10,
                      ),
                      child: Row(
                        children: [
                          if (option.icon != null) ...[
                            AppIconTile(icon: option.icon!, size: 36),
                            const SizedBox(width: AppSpacing.s12),
                          ],
                          Expanded(
                            child: Text(
                              option.label,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (option.value == selected)
                            Icon(
                              Icons.check_circle_rounded,
                              color: theme.colorScheme.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryMultiSelect extends StatefulWidget {
  const _CategoryMultiSelect({required this.model, required this.initial});

  final LedgerReadModel model;
  final Set<String> initial;

  @override
  State<_CategoryMultiSelect> createState() => _CategoryMultiSelectState();
}

class _CategoryMultiSelectState extends State<_CategoryMultiSelect> {
  late final Set<String> _selected = {...widget.initial};

  List<Category> _of(CategoryKind kind) {
    final list =
        widget.model.categories.values
            .where(
              (c) =>
                  c.kind == kind && (!c.archived || _selected.contains(c.id)),
            )
            .toList()
          ..sort((a, b) {
            final cmp = a.order.compareTo(b.order);
            return cmp != 0 ? cmp : a.name.compareTo(b.name);
          });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = [
      ('مصاريف', _of(CategoryKind.expense)),
      ('دخل', _of(CategoryKind.income)),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (title, cats) in groups)
                  if (cats.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppSpacing.s8,
                        top: AppSpacing.s4,
                      ),
                      child: Text(
                        title,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: context.finance.textMuted,
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: AppSpacing.s8,
                      runSpacing: AppSpacing.s8,
                      children: [
                        for (final c in cats) _categoryPill(context, c),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s16),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          children: [
            Expanded(
              child: AppButton.outlined(
                label: 'مسح',
                onPressed: () => Navigator.of(context).pop(<String>{}),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              flex: 2,
              child: AppButton.filled(
                label: _selected.isEmpty
                    ? 'كل التصنيفات'
                    : 'تطبيق (${_selected.length})',
                isFullWidth: true,
                onPressed: () => Navigator.of(context).pop(_selected),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _categoryPill(BuildContext context, Category c) {
    final theme = Theme.of(context);
    final color = CategoryIcons.getColor(c.colorToken, theme);
    final selected = _selected.contains(c.id);
    return Material(
      color: selected
          ? color.withValues(alpha: 0.14)
          : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.brPill,
        side: BorderSide(
          color: selected ? color : theme.colorScheme.outlineVariant,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => setState(() {
          selected ? _selected.remove(c.id) : _selected.add(c.id);
        }),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconTile(
                icon: selected
                    ? Icons.check_rounded
                    : CategoryIcons.getIcon(c.iconKey),
                color: color,
                size: 26,
                circle: true,
              ),
              const SizedBox(width: AppSpacing.s6),
              Flexible(
                child: Text(
                  c.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? color : null,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
