import 'package:flutter/material.dart';
import '../tokens/app_spacing.dart';

/// ويدجت حالة التحميل
class AppLoadingState extends StatelessWidget {
  const AppLoadingState({
    super.key,
    this.message = 'جاري التحميل...',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.s16),
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }
}
