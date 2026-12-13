import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens/app_motion.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import '../tokens/finance_colors.dart';

/// حاوية أيقونة مصبوغة (نمط مشترك بين المدرسة وإحسان).
class AppIconTile extends StatelessWidget {
  const AppIconTile({
    super.key,
    required this.icon,
    this.color,
    this.background,
    this.size = 44,
    this.iconSize,
    this.circle = false,
  });

  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;
  final double? iconSize;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? fg.withValues(alpha: isDark ? 0.16 : 0.10),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(size * 0.34),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: fg, size: iconSize ?? size * 0.5),
    );
  }
}

/// ترويسة قسم: عنوان + وصف اختياري + زر «عرض الكل».
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.s8),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          if (icon != null) ...[
            AppIconTile(icon: icon!, size: 30, iconSize: 17),
            const SizedBox(width: AppSpacing.s8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null)
                  Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

/// نغمات الشارات الدلالية.
enum BadgeTone { neutral, brand, income, expense, transfer, warning, gold }

/// شارة بتعبئة ناعمة ولون أمامي مطابق (لا تعبئة صلبة أبداً).
class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({
    super.key,
    required this.label,
    this.tone = BadgeTone.neutral,
    this.icon,
    this.dense = false,
  });

  final String label;
  final BadgeTone tone;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final (Color fg, Color bg) = switch (tone) {
      BadgeTone.neutral => (f.textMuted, theme.colorScheme.surfaceContainer),
      BadgeTone.brand => (theme.colorScheme.primary, f.surfaceMint),
      BadgeTone.income => (f.income, f.incomeSoft),
      BadgeTone.expense => (f.expense, f.expenseSoft),
      BadgeTone.transfer => (f.transfer, f.transferSoft),
      BadgeTone.warning => (f.warning, f.warningSoft),
      BadgeTone.gold => (f.gold, f.goldSoft),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 2 : 4,
      ),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.brPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ظهور تدريجي مع انزلاق 10px للأعلى (360ms easeOutCubic) مع تأخير متدرج.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 6,
  });

  final Widget child;
  final int index;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.entrance,
  );

  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _delay?.cancel();
      _delay = null;
      _c.value = 1;
      return;
    }
    if (_c.isAnimating || _c.isCompleted || _delay != null) return;
    final delay = AppMotion.stagger * math.min(widget.index, 8);
    if (delay == Duration.zero) {
      _c.forward();
    } else {
      _delay = Timer(delay, () {
        _delay = null;
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final progress = AppMotion.curveEnter.transform(_c.value);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - progress)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// نقش هندسي خفيف (حلقات ونجمة ثمانية) يُرسم فوق البطاقة البطلة — من إحسان.
class HeroPatternPainter extends CustomPainter {
  const HeroPatternPainter({this.color = Colors.white, this.gold});

  final Color color;
  final Color? gold;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.12, size.height * 0.05);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      ring.color = color.withValues(alpha: 0.09 - i * 0.018);
      canvas.drawCircle(center, size.height * (0.45 + i * 0.28), ring);
    }
    final halo = Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: 0.10), color.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: center, radius: size.height));
    canvas.drawCircle(center, size.height, halo);

    if (gold == null) return;
    // نجمة ثمانية صغيرة ذهبية.
    final starCenter = Offset(size.width * 0.9, size.height * 0.18);
    final star = Paint()
      ..color = gold!.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const r = 9.0;
    for (var k = 0; k < 2; k++) {
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final a = (math.pi / 2) * i + (k * math.pi / 4);
        final p = starCenter + Offset(math.cos(a) * r, math.sin(a) * r);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, star);
    }
  }

  @override
  bool shouldRepaint(covariant HeroPatternPainter old) =>
      old.color != color || old.gold != gold;
}

/// شريط تقدم دائري الزوايا مع لون تحذيري عند تجاوز 85% و100%.
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({
    super.key,
    required this.value,
    this.height = 8,
    this.color,
  });

  final double value;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final primary = Theme.of(context).colorScheme.primary;
    final c =
        color ??
        (value >= 1
            ? f.expense
            : value >= 0.85
            ? f.warning
            : primary);
    return ClipRRect(
      borderRadius: AppRadius.brPill,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: AppMotion.of(context, AppMotion.slow),
        curve: AppMotion.curveEnter,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: c,
          backgroundColor: c.withValues(alpha: 0.14),
        ),
      ),
    );
  }
}
