import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';

/// The labels, touch targets and points share the same seven equal columns.
class SpendingCurve extends StatelessWidget {
  const SpendingCurve({
    super.key,
    required this.days,
    required this.expenses,
    required this.era,
    required this.masked,
    required this.onDay,
  }) : assert(days.length == 7 && expenses.length == 7);

  final List<DateTime> days;
  final List<int> expenses;
  final CurrencyEra era;
  final bool masked;
  final ValueChanged<DateTime> onDay;

  static const _labels = ['اثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت', 'أحد'];
  static const _names = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final peak = masked ? 0 : expenses.reduce(math.max);
    final heights = [
      for (final value in expenses) peak > 0 ? value / peak : 0.0,
    ];
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 86,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                key: ValueKey((masked, era)),
                duration: masked
                    ? Duration.zero
                    : AppMotion.of(context, AppMotion.chart),
                tween: Tween(begin: 0, end: 1),
                curve: AppMotion.curveEnter,
                builder: (_, progress, _) => CustomPaint(
                  painter: _CurvePainter(
                    heights,
                    progress,
                    rtl,
                    masked ? theme.colorScheme.outline : accent,
                    theme.colorScheme.surface,
                  ),
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  label:
                      '${_names[days[i].weekday - 1]} ${days[i].day}/${days[i].month}، '
                      '${masked ? "المبلغ مخفي" : MoneyFormatter.format(amount: MoneyAmount.fromQirsh(expenses[i]), era: era, spellOutCurrency: true)}',
                  child: InkWell(
                    key: ValueKey('spending-day-$i'),
                    borderRadius: AppRadius.br12,
                    onTap: () => onDay(days[i]),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 88, bottom: 4),
                      child: ExcludeSemantics(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            i == 6 ? 'اليوم' : _labels[days[i].weekday - 1],
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: i == 6
                                  ? accent
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: i == 6
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter(
    this.heights,
    this.progress,
    this.rtl,
    this.color,
    this.surface,
  );
  final List<double> heights;
  final double progress;
  final bool rtl;
  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / heights.length;
    final bottom = size.height - 9;
    final points = [
      for (var i = 0; i < heights.length; i++)
        Offset(
          (rtl ? heights.length - i - .5 : i + .5) * step,
          bottom - (bottom - 9) * heights[i] * progress,
        ),
    ];
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final mid = (a.dx + b.dx) / 2;
      // Flat tangents at each daily observation prevent artificial extrema.
      line.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .26), color.withValues(alpha: .01)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final dot = Paint()..color = color;
    final hole = Paint()..color = surface;
    for (final point in points) {
      canvas.drawCircle(point, 3.8, dot);
      canvas.drawCircle(point, 2, hole);
    }
    canvas.drawCircle(
      points.last,
      9,
      Paint()..color = color.withValues(alpha: .14),
    );
    canvas.drawCircle(points.last, 4.5, dot);
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      progress != old.progress ||
      rtl != old.rtl ||
      color != old.color ||
      surface != old.surface ||
      !listEquals(heights, old.heights);
}
