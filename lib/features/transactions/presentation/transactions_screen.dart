import '../../voice_capture/presentation/voice_draft_entries.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../categories/presentation/category_icons.dart';
import '../domain/financial_transaction.dart';
import 'day_details_screen.dart';
import 'transaction_details_screen.dart';
import 'transaction_editor_screen.dart';

/// شاشة سجل المعاملات (Transactions History) مع البحث والتصفية والتجميع حسب اليوم
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  TransactionType? _filterType;
  String? _filterAccountId;
  String? _filterCategoryId;
  bool _isSearchVisible = false;
  bool _newestFirst = true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _filterType = null;
      _filterAccountId = null;
      _filterCategoryId = null;
    });
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _filterType != null ||
      _filterAccountId != null ||
      _filterCategoryId != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    const era = CurrencyEra.newEra;

    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل العمليات'),
        actions: [
          IconButton(
            icon: Icon(
              _isSearchVisible
                  ? Icons.search_off_rounded
                  : Icons.search_rounded,
            ),
            tooltip: 'بحث وتصفية',
            onPressed: () {
              setState(() {
                _isSearchVisible = !_isSearchVisible;
                if (!_isSearchVisible) _clearFilters();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'إضافة حركة',
            onPressed: () => TransactionEditorScreen.show(context),
          ),
          const SizedBox(width: AppSpacing.s8),
        ],
      ),
      body: ledgerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) {
          final allActive = model.activeTransactions;

          final query = MoneyFormatter.toWesternDigits(
            _searchController.text.trim().toLowerCase(),
          );
          // تطبيق البحث والفلاتر
          final filtered = allActive.where((tx) {
            if (_filterType != null && tx.type != _filterType) return false;
            if (_filterAccountId != null &&
                tx.accountId != _filterAccountId &&
                tx.toAccountId != _filterAccountId) {
              return false;
            }
            if (_filterCategoryId != null &&
                tx.categoryId != _filterCategoryId) {
              return false;
            }

            if (query.isNotEmpty) {
              final fields = [
                tx.type.displayName,
                tx.note ?? '',
                model.categories[tx.categoryId]?.name ?? '',
                model.accounts[tx.accountId]?.name ?? '',
                model.accounts[tx.toAccountId]?.name ?? '',
                MoneyFormatter.format(
                  amount: tx.amount,
                  era: era,
                  abbreviateCurrency: true,
                ),
              ];
              return fields.any(
                (field) => MoneyFormatter.toWesternDigits(
                  field.toLowerCase(),
                ).contains(query),
              );
            }
            return true;
          }).toList();

          // تجميع الحركات حسب التاريخ المحلي
          final Map<DateTime, List<FinancialTransaction>> grouped = {};
          for (final tx in filtered) {
            final local = tx.occurredAtUtc.toLocal();
            final dayKey = DateTime(local.year, local.month, local.day);
            grouped.putIfAbsent(dayKey, () => []).add(tx);
          }

          final sortedDays = grouped.keys.toList()
            ..sort((a, b) => _newestFirst ? b.compareTo(a) : a.compareTo(b));

          return Column(
            children: [
              const VoiceDraftEntries(),
              // شريط البحث والفلاتر
              if (_isSearchVisible)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s16,
                    vertical: AppSpacing.s8,
                  ),
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText:
                              'ابحث في الملاحظات أو التصنيفات أو الحساب...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: AppRadius.br16,
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: AppSpacing.s8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildDimensionFilter(
                            options: {
                              for (final account in model.accounts.values)
                                account.id: account.name,
                            },
                            value: _filterAccountId,
                            label: 'الحساب',
                            onSelect: (id) =>
                                setState(() => _filterAccountId = id),
                          ),
                          _buildDimensionFilter(
                            options: {
                              for (final category in model.categories.values)
                                category.id: category.name,
                            },
                            value: _filterCategoryId,
                            label: 'التصنيف',
                            onSelect: (id) =>
                                setState(() => _filterCategoryId = id),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.sort_rounded),
                            onPressed: () =>
                                setState(() => _newestFirst = !_newestFirst),
                            label: Text(
                              _newestFirst ? 'الأحدث أولاً' : 'الأقدم أولاً',
                            ),
                          ),
                        ],
                      ),
                      // فلاتر النوع
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip(
                              label: 'الكل',
                              isSelected: _filterType == null,
                              onSelected: () =>
                                  setState(() => _filterType = null),
                              theme: theme,
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'مصروف',
                              isSelected:
                                  _filterType == TransactionType.expense,
                              onSelected: () => setState(
                                () => _filterType = TransactionType.expense,
                              ),
                              theme: theme,
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'دخل',
                              isSelected: _filterType == TransactionType.income,
                              onSelected: () => setState(
                                () => _filterType = TransactionType.income,
                              ),
                              theme: theme,
                            ),
                            const SizedBox(width: 6),
                            _buildFilterChip(
                              label: 'تحويل',
                              isSelected:
                                  _filterType == TransactionType.transfer,
                              onSelected: () => setState(
                                () => _filterType = TransactionType.transfer,
                              ),
                              theme: theme,
                            ),
                            if (_hasActiveFilters) ...[
                              const SizedBox(width: 12),
                              TextButton.icon(
                                onPressed: _clearFilters,
                                icon: const Icon(
                                  Icons.filter_alt_off_rounded,
                                  size: 16,
                                ),
                                label: const Text('مسح الفلاتر'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // قائمة المعاملات المجمعة
              Expanded(
                child: allActive.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const AppEmptyState(
                              iconData: Icons.receipt_long_outlined,
                              title: 'لا توجد حركات مسجلة بعد',
                              description:
                                  'اضغط على زر الإضافة لتسجيل أول مصروف أو دخل في دفترك المالي.',
                            ),
                            const SizedBox(height: 16),
                            AppButton.filled(
                              label: 'إضافة حركة جديدة',
                              onPressed: () =>
                                  TransactionEditorScreen.show(context),
                            ),
                          ],
                        ),
                      )
                    : (filtered.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const AppEmptyState(
                                    iconData: Icons.filter_list_off_rounded,
                                    title:
                                        'لا توجد حركات مطابقة للبحث أو التصفية',
                                    description:
                                        'جرّب تغيير كلمات البحث أو مسح الفلاتر المطبقة.',
                                  ),
                                  const SizedBox(height: 16),
                                  AppButton.outlined(
                                    label: 'مسح الفلاتر',
                                    onPressed: _clearFilters,
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(
                                left: AppSpacing.s16,
                                right: AppSpacing.s16,
                                top: AppSpacing.s8,
                                bottom: AppSpacing.s16,
                              ),
                              itemCount: sortedDays.length,
                              itemBuilder: (ctx, dayIndex) {
                                final day = sortedDays[dayIndex];
                                final dayTxs = _newestFirst
                                    ? grouped[day]!
                                    : grouped[day]!.reversed;

                                var dayExp = 0;
                                var dayInc = 0;
                                for (final tx in dayTxs) {
                                  if (tx.type == TransactionType.expense) {
                                    dayExp += tx.amountNewSypQirsh;
                                  } else if (tx.type ==
                                      TransactionType.income) {
                                    dayInc += tx.amountNewSypQirsh;
                                  }
                                }

                                final isToday = _isSameDay(day, DateTime.now());
                                final isYesterday = _isSameDay(
                                  day,
                                  DateTime.now().subtract(
                                    const Duration(days: 1),
                                  ),
                                );

                                final headerText = isToday
                                    ? 'اليوم'
                                    : (isYesterday
                                          ? 'أمس'
                                          : DateFormat(
                                              'EEEE، d MMMM y',
                                              'ar_SY',
                                            ).format(day));

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // شريط ترويسة اليوم
                                    InkWell(
                                      onTap: () =>
                                          DayDetailsScreen.show(context, day),
                                      borderRadius: AppRadius.br8,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: AppSpacing.s8,
                                          horizontal: 4,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      headerText,
                                                      style: theme
                                                          .textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: isToday
                                                                ? theme
                                                                      .colorScheme
                                                                      .primary
                                                                : null,
                                                          ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  const Icon(
                                                    Icons
                                                        .arrow_forward_ios_rounded,
                                                    size: 12,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (dayExp > 0 || dayInc > 0)
                                              Flexible(
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    'مصروف: ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(dayExp), era: era)}',
                                                    style: theme
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: theme
                                                              .textTheme
                                                              .bodySmall
                                                              ?.color,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),

                                    // عناصر معاملات اليوم
                                    ...dayTxs.map((tx) {
                                      final cat = tx.categoryId != null
                                          ? model.categories[tx.categoryId]
                                          : null;
                                      final acc = model.accounts[tx.accountId];
                                      final toAcc = tx.toAccountId != null
                                          ? model.accounts[tx.toAccountId]
                                          : null;

                                      final isExpense =
                                          tx.type == TransactionType.expense;
                                      final isIncome =
                                          tx.type == TransactionType.income;
                                      final isTransfer =
                                          tx.type == TransactionType.transfer;

                                      final color = isExpense
                                          ? const Color(0xFFEF4444)
                                          : (isIncome
                                                ? theme.colorScheme.primary
                                                : const Color(0xFF3B82F6));
                                      final account =
                                          acc?.name ?? 'حساب غير معروف';
                                      final accountPath = isTransfer
                                          ? '$account ← ${toAcc?.name ?? 'حساب غير معروف'}'
                                          : account;
                                      final time = DateFormat.Hm(
                                        'ar_SY',
                                      ).format(tx.occurredAtUtc.toLocal());
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: AppSpacing.s8,
                                        ),
                                        child: AppCard(
                                          onTap: () =>
                                              TransactionDetailsScreen.show(
                                                context,
                                                tx.id,
                                              ),
                                          padding: const EdgeInsets.all(
                                            AppSpacing.s12,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(
                                                  AppSpacing.s8,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: color.withValues(
                                                    alpha: 0.12,
                                                  ),
                                                  borderRadius: AppRadius.br12,
                                                ),
                                                child: Icon(
                                                  cat != null
                                                      ? CategoryIcons.getIcon(
                                                          cat.iconKey,
                                                        )
                                                      : (isTransfer
                                                            ? Icons
                                                                  .swap_horiz_rounded
                                                            : Icons
                                                                  .attach_money),
                                                  color: color,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.s12,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      cat == null
                                                          ? tx.type.displayName
                                                          : '${tx.type.displayName} · ${cat.name}',
                                                      style: theme
                                                          .textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '$accountPath · $time',
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.s8,
                                              ),
                                              Flexible(
                                                child: AmountText(
                                                  amount: isExpense
                                                      ? -tx.amount
                                                      : tx.amount,
                                                  era: era,
                                                  showSign: isIncome,
                                                  abbreviateCurrency: true,
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(color: color),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                                    const SizedBox(height: AppSpacing.s8),
                                  ],
                                );
                              },
                            )),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDimensionFilter({
    required Map<String, String> options,
    required String? value,
    required String label,
    required ValueChanged<String?> onSelect,
  }) {
    return PopupMenuButton<String>(
      tooltip: label,
      initialValue: value ?? '',
      onSelected: (id) => onSelect(id.isEmpty ? null : id),
      itemBuilder: (_) => [
        PopupMenuItem(value: '', child: Text('كل $label')),
        for (final option in options.entries)
          PopupMenuItem(value: option.key, child: Text(option.value)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
        child: Text(options[value] ?? label),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
    required ThemeData theme,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelected(),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
