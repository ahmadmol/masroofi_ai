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
import '../../accounts/presentation/money_hub_widgets.dart';
import '../data/category_repository.dart';
import '../domain/category.dart';
import 'category_icons.dart';

/// شاشة إدارة وتخصيص التصنيفات
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  /// تُفتح فوق شريط التنقل العائم (المستكشف الجذري).
  static void show(BuildContext context) {
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (ctx) => const CategoriesScreen()));
  }

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
  );

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  CategoryKind get _currentKind =>
      _tabController.index == 0 ? CategoryKind.expense : CategoryKind.income;

  Future<void> _openEditor(CategoryKind kind, {Category? category}) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryEditorSheet(kind: kind, category: category),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final ledger = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة التصنيفات'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s12,
            ),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: AppRadius.brPill,
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: TabBar(
                controller: _tabController,
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                splashBorderRadius: AppRadius.brPill,
                indicator: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: AppRadius.brPill,
                  boxShadow: f.cardShadow,
                ),
                labelColor: theme.colorScheme.primary,
                unselectedLabelColor: f.textMuted,
                labelStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(
                    height: 36,
                    child: _TabLabel(
                      icon: Icons.north_east_rounded,
                      text: 'مصاريف',
                    ),
                  ),
                  Tab(
                    height: 36,
                    child: _TabLabel(
                      icon: Icons.south_west_rounded,
                      text: 'دخل',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: !ledger.hasValue ? null : () => _openEditor(_currentKind),
        icon: const Icon(Icons.add_rounded),
        label: const Text('تصنيف جديد'),
      ),
      body: ledger.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorState.readFailure(
          error: error,
          onRetry: () => ref.invalidate(ledgerReadModelProvider),
        ),
        data: (model) => TabBarView(
          controller: _tabController,
          children: [
            _CategoryGrid(
              kind: CategoryKind.expense,
              categories: model.getActiveCategories(CategoryKind.expense),
              onEdit: (c) => _openEditor(c.kind, category: c),
              onAdd: () => _openEditor(CategoryKind.expense),
            ),
            _CategoryGrid(
              kind: CategoryKind.income,
              categories: model.getActiveCategories(CategoryKind.income),
              onEdit: (c) => _openEditor(c.kind, category: c),
              onAdd: () => _openEditor(CategoryKind.income),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
        ),
      ],
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.kind,
    required this.categories,
    required this.onEdit,
    required this.onAdd,
  });

  final CategoryKind kind;
  final List<Category> categories;
  final ValueChanged<Category> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final scaler = MediaQuery.textScalerOf(context);
    // Reserve two lines for names and a line for the built-in badge.
    final tileHeight = 90 + 3 * scaler.scale(14) + 1.6 * scaler.scale(11);

    return CustomScrollView(
      key: PageStorageKey('categories-${kind.code}'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s16,
            AppSpacing.s16,
            AppSpacing.s16,
            AppSpacing.s12,
          ),
          sliver: SliverToBoxAdapter(
            child: Text(
              'اضغط على التصنيف لتعديله أو أرشفته.',
              style: theme.textTheme.bodySmall?.copyWith(color: f.textMuted),
            ),
          ),
        ),
        if (categories.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s24),
              child: AppEmptyState(
                iconData: Icons.category_outlined,
                title: 'ما في تصنيفات',
                description: 'أضف تصنيفاً لتبدأ بترتيب حركاتك',
                actionLabel: 'إضافة تصنيف',
                onActionPressed: onAdd,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              MoneyHubTabScroll.bottomInset,
            ),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: scaler.scale(14) > 18 ? 220 : 152,
                mainAxisSpacing: AppSpacing.s10,
                crossAxisSpacing: AppSpacing.s10,
                mainAxisExtent: tileHeight,
              ),
              delegate: SliverChildBuilderDelegate((context, i) {
                if (i == categories.length) {
                  return FadeSlideIn(
                    index: i,
                    child: _AddTile(onTap: onAdd),
                  );
                }
                final cat = categories[i];
                return FadeSlideIn(
                  index: i,
                  child: _CategoryTile(category: cat, onTap: () => onEdit(cat)),
                );
              }, childCount: categories.length + 1),
            ),
          ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap});

  final Category category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = CategoryIcons.getColor(category.colorToken, theme);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s12,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIconTile(
            icon: CategoryIcons.getIcon(category.iconKey),
            color: color,
            size: 48,
          ),
          const SizedBox(height: AppSpacing.s8),
          Flexible(
            child: Text(
              category.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (category.isBuiltIn) ...[
            const SizedBox(height: 4),
            const FittedBox(
              fit: BoxFit.scaleDown,
              child: AppStatusBadge(label: 'أساسي', dense: true),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return AppCard(
      onTap: onTap,
      elevated: false,
      backgroundColor: f.surfaceMint,
      borderColor: theme.colorScheme.primary.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(AppSpacing.s8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIconTile(
            icon: Icons.add_rounded,
            color: theme.colorScheme.primary,
            size: 48,
            circle: true,
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            'إضافة',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// ورقة إضافة/تعديل/أرشفة تصنيف.
class _CategoryEditorSheet extends ConsumerStatefulWidget {
  const _CategoryEditorSheet({required this.kind, this.category});

  final CategoryKind kind;
  final Category? category;

  @override
  ConsumerState<_CategoryEditorSheet> createState() =>
      _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends ConsumerState<_CategoryEditorSheet> {
  static const _icons = [
    'category',
    'shopping_bag',
    'restaurant',
    'directions_bus',
    'directions_car',
    'home',
    'receipt',
    'local_hospital',
    'wifi',
    'school',
    'movie',
    'fitness_center',
    'payments',
    'attach_money',
    'laptop_mac',
    'card_giftcard',
    'volunteer_activism',
  ];

  static const _colors = [
    'teal',
    'emerald',
    'cyan',
    'blue',
    'indigo',
    'purple',
    'rose',
    'red',
    'amber',
    'slate',
  ];

  late String _name = widget.category?.name ?? '';
  late String _icon = widget.category?.iconKey ?? 'category';
  late String _color = widget.category?.colorToken ?? 'teal';
  final String _key = const Uuid().v4();
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.category != null;

  Future<void> _submit({bool archive = false}) async {
    if (_saving) return;
    if (!archive && _name.trim().isEmpty) {
      setState(() => _error = 'أدخل اسم التصنيف.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = ref.read(categoriesRepositoryProvider);
      final category = widget.category;
      if (category == null) {
        await repository.createCategory(
          name: _name,
          kind: widget.kind,
          iconKey: _icon,
          colorToken: _color,
          idempotencyKey: 'form:category-create:$_key',
        );
      } else if (archive) {
        await repository.archiveCategory(
          category.id,
          idempotencyKey: 'form:category-archive:$_key',
        );
      } else {
        await repository.updateCategory(
          categoryId: category.id,
          name: _name,
          iconKey: _icon,
          colorToken: _color == category.colorToken ? null : _color,
          idempotencyKey: 'form:category-edit:$_key',
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = FailureMessages.forUser(
          error,
          fallback: 'تعذّر حفظ التصنيف. حاول مجدداً.',
        );
      });
    }
  }

  Future<void> _confirmArchive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('أرشفة التصنيف'),
        content: const Text(
          'يختفي التصنيف من خيارات الإدخال وتبقى حركاته في السجل والتقارير.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد الأرشفة'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _submit(archive: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final color = CategoryIcons.getColor(_color, theme);
    final isExpense = widget.kind == CategoryKind.expense;

    return PopScope(
      canPop: !_saving,
      child: HubSheetFrame(
        title: _isEditing ? 'تعديل التصنيف' : 'إضافة تصنيف',
        subtitle: isExpense ? 'تصنيف مصاريف' : 'تصنيف دخل',
        icon: CategoryIcons.getIcon(_icon),
        iconColor: color,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              initialValue: _name,
              enabled: !_saving,
              autofocus: !_isEditing,
              onChanged: (value) => _name = value,
              decoration: InputDecoration(
                labelText: 'اسم التصنيف',
                hintText: isExpense
                    ? 'مثلاً: سوبرماركت، إيجار، دوا…'
                    : 'مثلاً: راتب، شغل حر، مكافأة…',
                errorText: _error,
                border: OutlineInputBorder(borderRadius: AppRadius.br12),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            const HubFieldLabel('الأيقونة'),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                for (final icon in {..._icons, ?widget.category?.iconKey})
                  _Selectable(
                    selected: _icon == icon,
                    color: color,
                    onTap: _saving ? null : () => setState(() => _icon = icon),
                    child: Icon(
                      CategoryIcons.getIcon(icon),
                      size: 22,
                      color: _icon == icon ? color : f.textMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            const HubFieldLabel('اللون'),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                for (final token in {..._colors, ?widget.category?.colorToken})
                  Semantics(
                    button: true,
                    selected: _color == token,
                    label: 'لون $token',
                    child: GestureDetector(
                      onTap: _saving
                          ? null
                          : () => setState(() => _color = token),
                      child: AnimatedContainer(
                        duration: AppMotion.of(context, AppMotion.fast),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: CategoryIcons.getColor(token, theme),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == token
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.outlineVariant,
                            width: _color == token ? 3 : 1,
                          ),
                        ),
                        child: _color == token
                            ? Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: theme.colorScheme.surface,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton.filled(
              isFullWidth: true,
              isLoading: _saving,
              label: 'حفظ',
              onPressed: () => _submit(),
            ),
            if (_isEditing) ...[
              const SizedBox(height: AppSpacing.s8),
              AppButton.text(
                isFullWidth: true,
                foregroundColor: f.expense,
                icon: Icon(Icons.archive_outlined, size: 18, color: f.expense),
                label: 'أرشفة',
                onPressed: _saving ? null : _confirmArchive,
              ),
              Text(
                'الأرشفة بتخفي التصنيف من الإدخال وبتضل حركاته محفوظة.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(color: f.textFaint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Selectable extends StatelessWidget {
  const _Selectable({
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.br12,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.14)
                : theme.colorScheme.surface,
            borderRadius: AppRadius.br12,
            border: Border.all(
              color: selected ? color : theme.colorScheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
