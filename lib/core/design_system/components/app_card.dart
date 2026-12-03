import 'package:flutter/material.dart';

import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import '../tokens/finance_colors.dart';

/// بطاقة أساسية: سطح أبيض، حد 1px، ظل شبه خفي (لغة المدرسة)، زوايا 20 (إحسان).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.s16),
    this.margin,
    this.onTap,
    this.onLongPress,
    this.borderRadius = AppRadius.br20,
    this.backgroundColor,
    this.borderColor,
    this.gradient,
    this.elevated = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final Gradient? gradient;

  /// ظل خفيف أسفل البطاقة.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = context.finance;
    final bg = backgroundColor ?? theme.colorScheme.surface;
    final border = borderColor ?? theme.colorScheme.outlineVariant;

    Widget current = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? bg : null,
        gradient: gradient,
        borderRadius: borderRadius,
        border: Border.all(color: border),
        boxShadow: elevated ? finance.cardShadow : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null || onLongPress != null
            ? InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: borderRadius,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );

    if (margin != null) {
      current = Padding(padding: margin!, child: current);
    }
    return current;
  }
}
