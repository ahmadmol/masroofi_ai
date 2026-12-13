import 'package:flutter/material.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_motion.dart';

enum _AppButtonVariant { filled, tonal, outlined, text, danger }

/// زر قياسي يدعم الأشكال المختلفة والحالة النشطة وحالة التحميل والتعطيل
/// مع ضمان استيفاء شروط إمكانية الوصول (Touch Target >= 48dp).
class AppButton extends StatelessWidget {
  const AppButton.filled({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 52.0,
    this.backgroundColor,
    this.foregroundColor,
  }) : _variant = _AppButtonVariant.filled;

  const AppButton.tonal({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 52.0,
    this.backgroundColor,
    this.foregroundColor,
  }) : _variant = _AppButtonVariant.tonal;

  const AppButton.outlined({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 52.0,
    this.backgroundColor,
    this.foregroundColor,
  }) : _variant = _AppButtonVariant.outlined;

  const AppButton.text({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 48.0,
    this.backgroundColor,
    this.foregroundColor,
  }) : _variant = _AppButtonVariant.text;

  const AppButton.danger({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 52.0,
    this.backgroundColor,
    this.foregroundColor,
  }) : _variant = _AppButtonVariant.danger;

  final VoidCallback? onPressed;
  final String label;
  final Widget? icon;
  final bool isLoading;
  final bool isFullWidth;
  final double height;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final _AppButtonVariant _variant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = onPressed != null && !isLoading;
    final foreground =
        foregroundColor ??
        switch (_variant) {
          _AppButtonVariant.filled => AppColors.onMint,
          _AppButtonVariant.tonal => theme.colorScheme.onSecondaryContainer,
          _AppButtonVariant.danger => theme.colorScheme.onError,
          _ => null,
        };

    final childWidget = isLoading
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(
                foreground ?? theme.colorScheme.primary,
              ),
            ),
          )
        : Row(
            mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                icon!,
                const SizedBox(width: AppSpacing.s8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
              ),
            ],
          );

    final shape = RoundedRectangleBorder(borderRadius: AppRadius.br16);

    Widget button;
    switch (_variant) {
      case _AppButtonVariant.filled when backgroundColor == null:
        button = _MintFilledButton(
          onPressed: isEnabled ? onPressed : null,
          height: height,
          isFullWidth: isFullWidth,
          child: childWidget,
        );
        break;
      case _AppButtonVariant.filled:
        button = FilledButton(
          onPressed: isEnabled ? onPressed : null,
          style: FilledButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            minimumSize: Size(isFullWidth ? double.infinity : 64, height),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          ),
          child: childWidget,
        );
        break;
      case _AppButtonVariant.tonal:
        button = FilledButton.tonal(
          onPressed: isEnabled ? onPressed : null,
          style: FilledButton.styleFrom(
            backgroundColor:
                backgroundColor ?? theme.colorScheme.secondaryContainer,
            foregroundColor: foreground,
            minimumSize: Size(isFullWidth ? double.infinity : 64, height),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          ),
          child: childWidget,
        );
        break;
      case _AppButtonVariant.outlined:
        button = OutlinedButton(
          onPressed: isEnabled ? onPressed : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: foregroundColor,
            side: BorderSide(
              color: backgroundColor ?? theme.colorScheme.outline,
              width: 1.2,
            ),
            minimumSize: Size(isFullWidth ? double.infinity : 64, height),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          ),
          child: childWidget,
        );
        break;
      case _AppButtonVariant.text:
        button = TextButton(
          onPressed: isEnabled ? onPressed : null,
          style: TextButton.styleFrom(
            foregroundColor: foregroundColor,
            minimumSize: Size(isFullWidth ? double.infinity : 48, height),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
          ),
          child: childWidget,
        );
        break;
      case _AppButtonVariant.danger:
        button = FilledButton(
          onPressed: isEnabled ? onPressed : null,
          style: FilledButton.styleFrom(
            backgroundColor: backgroundColor ?? theme.colorScheme.error,
            foregroundColor: foreground,
            minimumSize: Size(isFullWidth ? double.infinity : 64, height),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
          ),
          child: childWidget,
        );
        break;
    }

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: isFullWidth
          ? SizedBox(width: double.infinity, child: button)
          : button,
    );
  }
}

class _MintFilledButton extends StatelessWidget {
  const _MintFilledButton({
    required this.onPressed,
    required this.height,
    required this.isFullWidth,
    required this.child,
  });

  final VoidCallback? onPressed;
  final double height;
  final bool isFullWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    const radius = AppRadius.br12;
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.45,
      duration: AppMotion.of(context, AppMotion.fast),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.mint,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: height,
                minWidth: isFullWidth ? double.infinity : 64,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s20),
                child: Center(
                  widthFactor: isFullWidth ? null : 1,
                  child: IconTheme.merge(
                    data: const IconThemeData(color: AppColors.onMint),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: AppColors.onMint),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
