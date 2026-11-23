import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../data/category_repository.dart';
import '../domain/category.dart';
import 'category_icons.dart';

/// شاشة إدارة وتخصيص التصنيفات
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  static void show(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (ctx) => const CategoriesScreen()));
  }

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _showCategoryEditor(
    CategoryKind kind, {
    Category? category,
  }) async {
    var name = category?.name ?? '';
    var selectedIcon = category?.iconKey ?? 'category';
    var saving = false;
    String? errorMessage;
    final key = const Uuid().v4();
    const icons = [
      'category',
      'shopping_bag',
      'restaurant',
      'directions_bus',
      'home',
      'receipt',
      'local_hospital',
      'attach_money',
      'payments',
      'directions_car',
      'school',
      'wifi',
    ];

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> submit({bool archive = false}) async {
            if (saving || !mounted) return;
            if (!archive && name.trim().isEmpty) {
              setDialogState(() => errorMessage = 'أدخل اسم التصنيف.');
              return;
            }
            setDialogState(() {
              saving = true;
              errorMessage = null;
            });
            try {
              final repository = ref.read(categoriesRepositoryProvider);
              if (category == null) {
                await repository.createCategory(
                  name: name,
                  kind: kind,
                  iconKey: selectedIcon,
                  colorToken: 'teal',
                  idempotencyKey: 'form:category-create:$key',
                );
              } else if (archive) {
                await repository.archiveCategory(
                  category.id,
                  idempotencyKey: 'form:category-archive:$key',
                );
              } else {
                await repository.updateCategory(
                  categoryId: category.id,
                  name: name,
                  iconKey: selectedIcon,
                  idempotencyKey: 'form:category-edit:$key',
                );
              }
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            } catch (error) {
              if (!dialogContext.mounted) return;
              setDialogState(() {
                saving = false;
                errorMessage = FailureMessages.forUser(
                  error,
                  fallback: 'تعذّر حفظ التصنيف. حاول مجدداً.',
                );
              });
            }
          }

          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: Text(category == null ? 'إضافة تصنيف' : 'تعديل التصنيف'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      initialValue: name,
                      enabled: !saving,
                      onChanged: (value) => name = value,
                      decoration: InputDecoration(
                        labelText: 'اسم التصنيف',
                        errorText: errorMessage,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final icon in {
                          ...icons,
                          if (category != null) category.iconKey,
                        })
                          IconButton(
                            icon: Icon(CategoryIcons.getIcon(icon)),
                            isSelected: selectedIcon == icon,
                            color: selectedIcon == icon
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            onPressed: saving
                                ? null
                                : () =>
                                      setDialogState(() => selectedIcon = icon),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('إلغاء'),
                ),
                if (category != null)
                  TextButton(
                    onPressed: saving
                        ? null
                        : () async {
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
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('تأكيد الأرشفة'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true && context.mounted) {
                              await submit(archive: true);
                            }
                          },
                    child: const Text('أرشفة'),
                  ),
                FilledButton(
                  onPressed: saving ? null : () => submit(),
                  child: Text(saving ? 'جارٍ الحفظ…' : 'حفظ'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ledger = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة التصنيفات'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'تصنيفات المصاريف'),
            Tab(text: 'تصنيفات الدخل'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: !ledger.hasValue
            ? null
            : () {
                final currentKind = _tabController.index == 0
                    ? CategoryKind.expense
                    : CategoryKind.income;
                _showCategoryEditor(currentKind);
              },
        child: const Icon(Icons.add_rounded),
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
            _buildCategoryList(
              model.getActiveCategories(CategoryKind.expense),
              theme,
            ),
            _buildCategoryList(
              model.getActiveCategories(CategoryKind.income),
              theme,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryList(List<Category> categories, ThemeData theme) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: categories.length,
      separatorBuilder: (ctx, i) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final cat = categories[i];
        final color = CategoryIcons.getColor(cat.colorToken, theme);

        return AppCard(
          onTap: () => _showCategoryEditor(cat.kind, category: cat),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  CategoryIcons.getIcon(cat.iconKey),
                  color: color,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  cat.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (cat.isBuiltIn)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'أساسي',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
