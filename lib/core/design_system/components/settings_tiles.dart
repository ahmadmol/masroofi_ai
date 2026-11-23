import 'package:flutter/material.dart';
import '../../../features/settings/domain/app_settings.dart';
import '../../money/currency_era.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import 'app_card.dart';

/// صف إعدادات قياسي
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: AppSpacing.s12,
      ),
      margin: const EdgeInsets.only(bottom: AppSpacing.s12),
      child: Row(
        children: [
          if (leadingIcon != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.s8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: AppRadius.br12,
              ),
              child: Icon(
                leadingIcon,
                size: 20,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// منتقي المظهر (Theme Mode Selector)
class ThemeSelector extends StatelessWidget {
  const ThemeSelector({
    super.key,
    required this.currentMode,
    required this.onChanged,
  });

  final AppThemeMode currentMode;
  final ValueChanged<AppThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<AppThemeMode>(
      segments: const [
        ButtonSegment(
          value: AppThemeMode.system,
          label: Text('النظام'),
          icon: Icon(Icons.brightness_auto_rounded),
        ),
        ButtonSegment(
          value: AppThemeMode.light,
          label: Text('فاتح'),
          icon: Icon(Icons.light_mode_rounded),
        ),
        ButtonSegment(
          value: AppThemeMode.dark,
          label: Text('داكن'),
          icon: Icon(Icons.dark_mode_rounded),
        ),
      ],
      selected: {currentMode},
      onSelectionChanged: (set) {
        if (set.isNotEmpty) onChanged(set.first);
      },
    );
  }
}

/// منتقي العملة المفضلة للعرض (جديدة / قديمة)
class CurrencySelector extends StatelessWidget {
  const CurrencySelector({
    super.key,
    required this.currentEra,
    required this.onChanged,
  });

  final CurrencyEra currentEra;
  final ValueChanged<CurrencyEra> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<CurrencyEra>(
      segments: const [
        ButtonSegment(
          value: CurrencyEra.newEra,
          label: Text('ل.س جديدة'),
          icon: Icon(Icons.check_circle_outline_rounded),
        ),
        ButtonSegment(
          value: CurrencyEra.oldEra,
          label: Text('ل.س قديمة'),
          icon: Icon(Icons.history_rounded),
        ),
      ],
      selected: {currentEra},
      onSelectionChanged: (set) {
        if (set.isNotEmpty) onChanged(set.first);
      },
    );
  }
}
