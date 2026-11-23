import 'package:flutter/material.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';

/// شريط التنقل السفلي مع زر التسجيل الصوتي.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onVoiceTap,
  });

  /// الفهرس الحالي بين الفروع الأربعة:
  /// 0: الرئيسية
  /// 1: السجل
  /// 2: التقارير
  /// 3: أموالي
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onVoiceTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.s12,
          right: AppSpacing.s12,
          bottom: AppSpacing.s12,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: AppRadius.br28,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s4,
            vertical: AppSpacing.s6,
          ),
          child: Row(
            children: [
              // 0: الرئيسية
              Expanded(
                child: _buildNavItem(
                  context: context,
                  index: 0,
                  label: 'الرئيسية',
                  iconData: Icons.home_rounded,
                  selectedIconData: Icons.home_filled,
                  isSelected: currentIndex == 0,
                ),
              ),

              // 1: السجل
              Expanded(
                child: _buildNavItem(
                  context: context,
                  index: 1,
                  label: 'السجل',
                  iconData: Icons.receipt_long_outlined,
                  selectedIconData: Icons.receipt_long_rounded,
                  isSelected: currentIndex == 1,
                ),
              ),

              // زر الصوت المركزي
              Semantics(
                button: true,
                label: 'زر التسجيل الصوتي الذكي',
                hint: 'فتح واجهة التسجيل الصوتي الذكي ومراجعة الحركات',
                child: InkWell(
                  onTap: onVoiceTap,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 48,
                    height: 48,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: isDark
                            ? [AppColors.darkPrimary, const Color(0xFF0D9488)]
                            : [AppColors.lightPrimary, const Color(0xFF14B8A6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              (isDark
                                      ? AppColors.darkPrimary
                                      : AppColors.lightPrimary)
                                  .withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.mic_rounded,
                      color: isDark ? AppColors.darkOnPrimary : Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),

              // 2: التقارير
              Expanded(
                child: _buildNavItem(
                  context: context,
                  index: 2,
                  label: 'التقارير',
                  iconData: Icons.bar_chart_outlined,
                  selectedIconData: Icons.bar_chart_rounded,
                  isSelected: currentIndex == 2,
                ),
              ),

              // 3: أموالي
              Expanded(
                child: _buildNavItem(
                  context: context,
                  index: 3,
                  label: 'أموالي',
                  iconData: Icons.account_balance_wallet_outlined,
                  selectedIconData: Icons.account_balance_wallet_rounded,
                  isSelected: currentIndex == 3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required int index,
    required String label,
    required IconData iconData,
    required IconData selectedIconData,
    required bool isSelected,
  }) {
    final theme = Theme.of(context);
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.textTheme.bodySmall?.color ?? Colors.grey;

    return Semantics(
      selected: isSelected,
      label: label,
      button: true,
      child: InkWell(
        onTap: () => onTabSelected(index),
        borderRadius: AppRadius.br20,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? selectedIconData : iconData,
                color: isSelected ? activeColor : inactiveColor,
                size: 20,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isSelected ? activeColor : inactiveColor,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
