/// نوع التصنيف (مصروف أو دخل)
enum CategoryKind {
  expense('expense', 'مصروف'),
  income('income', 'دخل');

  const CategoryKind(this.code, this.displayName);
  final String code;
  final String displayName;

  static CategoryKind fromCode(String? code) {
    switch (code) {
      case 'income':
        return CategoryKind.income;
      case 'expense':
      default:
        return CategoryKind.expense;
    }
  }
}

/// تصنيف الحركات المالية
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorToken,
    this.parentId,
    this.order = 0,
    this.archived = false,
    this.isBuiltIn = false,
  });

  final String id;
  final String name;
  final CategoryKind kind;
  final String iconKey;
  final String colorToken;
  final String? parentId;
  final int order;
  final bool archived;
  final bool isBuiltIn;

  Category copyWith({
    String? id,
    String? name,
    CategoryKind? kind,
    String? iconKey,
    String? colorToken,
    String? parentId,
    int? order,
    bool? archived,
    bool? isBuiltIn,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      iconKey: iconKey ?? this.iconKey,
      colorToken: colorToken ?? this.colorToken,
      parentId: parentId ?? this.parentId,
      order: order ?? this.order,
      archived: archived ?? this.archived,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.code,
        'iconKey': iconKey,
        'colorToken': colorToken,
        'parentId': parentId,
        'order': order,
        'archived': archived,
        'isBuiltIn': isBuiltIn,
      };

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as String,
      name: json['name'] as String,
      kind: CategoryKind.fromCode(json['kind'] as String?),
      iconKey: json['iconKey'] as String,
      colorToken: json['colorToken'] as String,
      parentId: json['parentId'] as String?,
      order: (json['order'] as int?) ?? 0,
      archived: (json['archived'] as bool?) ?? false,
      isBuiltIn: (json['isBuiltIn'] as bool?) ?? false,
    );
  }

  /// التصنيفات المدمجة الافتراضية الثابتة
  static const List<Category> defaultCategories = [
    // مصاريف
    Category(
      id: 'cat_food',
      name: 'طعام وغذاء',
      kind: CategoryKind.expense,
      iconKey: 'restaurant',
      colorToken: 'teal',
      order: 1,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_transport',
      name: 'مواصلات وبنزين',
      kind: CategoryKind.expense,
      iconKey: 'directions_bus',
      colorToken: 'amber',
      order: 2,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_shopping',
      name: 'تسوق ومشتريات',
      kind: CategoryKind.expense,
      iconKey: 'shopping_bag',
      colorToken: 'indigo',
      order: 3,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_bills',
      name: 'سكن وفواتير',
      kind: CategoryKind.expense,
      iconKey: 'receipt',
      colorToken: 'rose',
      order: 4,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_health',
      name: 'صحة وعلاج',
      kind: CategoryKind.expense,
      iconKey: 'local_hospital',
      colorToken: 'red',
      order: 5,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_telecom',
      name: 'اتصالات وإنترنت',
      kind: CategoryKind.expense,
      iconKey: 'wifi',
      colorToken: 'cyan',
      order: 6,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_entertainment',
      name: 'ترفيه وتنزه',
      kind: CategoryKind.expense,
      iconKey: 'movie',
      colorToken: 'purple',
      order: 7,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_education',
      name: 'دراسة وتعليم',
      kind: CategoryKind.expense,
      iconKey: 'school',
      colorToken: 'blue',
      order: 8,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_other_expense',
      name: 'مصاريف أخرى',
      kind: CategoryKind.expense,
      iconKey: 'more_horiz',
      colorToken: 'slate',
      order: 9,
      isBuiltIn: true,
    ),

    // دخل
    Category(
      id: 'cat_salary',
      name: 'راتب شهري',
      kind: CategoryKind.income,
      iconKey: 'payments',
      colorToken: 'teal',
      order: 1,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_freelance',
      name: 'عمل حر وإضافي',
      kind: CategoryKind.income,
      iconKey: 'laptop_mac',
      colorToken: 'indigo',
      order: 2,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_bonus',
      name: 'مكافأة أو أرباح',
      kind: CategoryKind.income,
      iconKey: 'card_giftcard',
      colorToken: 'amber',
      order: 3,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_gift',
      name: 'هدية أو مساعدة',
      kind: CategoryKind.income,
      iconKey: 'volunteer_activism',
      colorToken: 'rose',
      order: 4,
      isBuiltIn: true,
    ),
    Category(
      id: 'cat_other_income',
      name: 'دخل آخر',
      kind: CategoryKind.income,
      iconKey: 'attach_money',
      colorToken: 'emerald',
      order: 5,
      isBuiltIn: true,
    ),
  ];
}
