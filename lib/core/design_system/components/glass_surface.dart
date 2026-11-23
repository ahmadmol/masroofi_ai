import 'dart:ui';
import 'package:flutter/material.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_radius.dart';

/// سطح زجاجي خفيف مستوحى من Liquid Glass مع طبقة ضبابية خفيفة (BackdropFilter)
/// وبديل شبه معتم عند تفعيل خيار تقليل الحركة (Reduced Motion).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = AppRadius.br20,
    this.blurSigma = 12.0,
    this.padding,
    this.margin,
    this.borderWidth = 1.0,
    this.forceDisableBlur = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderWidth;
  final bool forceDisableBlur;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor =
        isDark ? AppColors.darkGlassSurface : AppColors.lightGlassSurface;
    final borderColor =
        isDark ? AppColors.darkGlassBorder : AppColors.lightGlassBorder;

    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final shouldBlur = !disableAnimations && !forceDisableBlur && blurSigma > 0;

    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor,
          width: borderWidth,
        ),
      ),
      child: child,
    );

    if (shouldBlur) {
      content = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: content,
        ),
      );
    } else {
      content = ClipRRect(
        borderRadius: borderRadius,
        child: content,
      );
    }

    if (margin != null) {
      content = Padding(
        padding: margin!,
        child: content,
      );
    }

    return content;
  }
}
