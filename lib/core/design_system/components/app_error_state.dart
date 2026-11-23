import 'package:flutter/material.dart';
import '../../errors/failure_messages.dart';
import '../../storage/storage_failure.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import 'app_buttons.dart';

/// ويدجت عرض الأخطاء مع زر إعادة المحاولة
class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
  });

  factory AppErrorState.readFailure({
    Key? key,
    required Object error,
    VoidCallback? onRetry,
  }) => AppErrorState(
    key: key,
    title: 'تعذّر تحميل البيانات',
    message: FailureMessages.forUser(
      error,
      fallback: 'أعد المحاولة لتحميل البيانات.',
    ),
    onRetry:
        error is UnsupportedSchemaVersionFailure ||
            error is RequiresNewerAppVersionFailure
        ? null
        : onRetry,
  );

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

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
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: AppRadius.br24,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: theme.colorScheme.error,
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
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodySmall?.color,
                height: 1.5,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.s24),
              AppButton.filled(
                onPressed: onRetry!,
                label: retryLabel,
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
