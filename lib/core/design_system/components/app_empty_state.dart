import 'package:flutter/material.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import 'app_buttons.dart';

/// ويدجت الحالة الفارغة (Empty State) الصادقة وغير المضللة
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.title,
    required this.description,
    this.iconData = Icons.inbox_outlined,
    this.actionLabel,
    this.onActionPressed,
    this.customVisual,
  });

  final String title;
  final String description;
  final IconData iconData;
  final String? actionLabel;
  final VoidCallback? onActionPressed;
  final Widget? customVisual;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            customVisual ??
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: AppRadius.br24,
                  ),
                  child: Icon(
                    iconData,
                    size: 38,
                    color: theme.colorScheme.primary,
                  ),
                ),
            const SizedBox(height: AppSpacing.s20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodySmall?.color,
                height: 1.5,
              ),
            ),
            if (actionLabel != null && onActionPressed != null) ...[
              const SizedBox(height: AppSpacing.s24),
              AppButton.tonal(
                onPressed: onActionPressed!,
                label: actionLabel!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
