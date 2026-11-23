import 'package:flutter/material.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';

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
    this.backgroundColor = const Color(0xFFDC2626),
    this.foregroundColor = Colors.white,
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

    final childWidget = isLoading
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(
                foregroundColor ??
                    (_variant == _AppButtonVariant.filled
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.primary),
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
                    color: foregroundColor,
                  ),
                ),
              ),
            ],
          );

    final shape = RoundedRectangleBorder(borderRadius: AppRadius.br16);

    Widget button;
    switch (_variant) {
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
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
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
            backgroundColor: backgroundColor ?? const Color(0xFFDC2626),
            foregroundColor: foregroundColor ?? Colors.white,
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
