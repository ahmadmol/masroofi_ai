import 'package:flutter/material.dart';

/// مساعدة خريطة الأيقونات المعتمدة في التصنيفات
class CategoryIcons {
  const CategoryIcons._();

  static IconData getIcon(String iconKey) {
    switch (iconKey) {
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'directions_bus':
        return Icons.directions_bus_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      case 'receipt':
        return Icons.receipt_long_rounded;
      case 'local_hospital':
        return Icons.local_hospital_rounded;
      case 'wifi':
        return Icons.wifi_rounded;
      case 'movie':
        return Icons.movie_creation_outlined;
      case 'school':
        return Icons.school_rounded;
      case 'payments':
        return Icons.payments_rounded;
      case 'laptop_mac':
        return Icons.laptop_mac_rounded;
      case 'card_giftcard':
        return Icons.card_giftcard_rounded;
      case 'volunteer_activism':
        return Icons.volunteer_activism_rounded;
      case 'attach_money':
        return Icons.attach_money_rounded;
      case 'directions_car':
        return Icons.directions_car_rounded;
      case 'home':
        return Icons.home_rounded;
      case 'fitness_center':
        return Icons.fitness_center_rounded;
      case 'more_horiz':
      default:
        return Icons.category_rounded;
    }
  }

  static Color getColor(String colorToken, ThemeData theme) {
    switch (colorToken) {
      case 'teal':
        return const Color(0xFF0D9488);
      case 'amber':
        return const Color(0xFFD97706);
      case 'indigo':
        return const Color(0xFF4F46E5);
      case 'rose':
        return const Color(0xFFE11D48);
      case 'red':
        return const Color(0xFFDC2626);
      case 'cyan':
        return const Color(0xFF0891B2);
      case 'purple':
        return const Color(0xFF9333EA);
      case 'blue':
        return const Color(0xFF2563EB);
      case 'emerald':
        return const Color(0xFF059669);
      case 'slate':
      default:
        return theme.textTheme.bodySmall?.color ?? const Color(0xFF64748B);
    }
  }
}
