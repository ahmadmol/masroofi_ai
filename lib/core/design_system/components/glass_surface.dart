import 'dart:ui';

import 'package:flutter/material.dart';

import '../tokens/app_radius.dart';
import '../tokens/finance_colors.dart';

/// سطح زجاجي: ضباب خلفي + لمعان عمودي (وصفة Liquid Glass من إحسان) + حد بشفافية.
///
/// عند تفعيل «تقليل الحركة» يُستبدل الضباب بسطح شبه معتم.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = AppRadius.br20,
    this.blurSigma = 18.0,
    this.padding,
    this.margin,
    this.borderWidth = 1.0,
    this.forceDisableBlur = false,
    this.tint,
    this.sheen = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderWidth;
  final bool forceDisableBlur;

  /// صبغة اختيارية فوق الزجاج (مثلاً لون العلامة بشفافية 0.06).
  final Color? tint;

  /// لمعان أبيض عمودي من 0.10 إلى 0.02.
  final bool sheen;

  @override
  Widget build(BuildContext context) {
    final finance = context.finance;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final shouldBlur = !disableAnimations && !forceDisableBlur && blurSigma > 0;

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: shouldBlur
            ? finance.glassFill
            : Theme.of(context).colorScheme.surface,
        borderRadius: borderRadius,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          color: tint,
          gradient: sheen
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.10),
                    Colors.white.withValues(alpha: 0.02),
                  ],
                )
              : null,
          border: Border.all(color: finance.glassBorder, width: borderWidth),
        ),
        child: padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );

    content = ClipRRect(
      borderRadius: borderRadius,
      child: shouldBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: content,
            )
          : content,
    );

    if (margin != null) content = Padding(padding: margin!, child: content);
    return content;
  }
}
