import 'package:flutter/material.dart';

import '../../money/currency_era.dart';
import '../../money/money_amount.dart';
import '../../money/money_formatter.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_motion.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import '../tokens/app_typography.dart';
import '../tokens/finance_colors.dart';
import 'amount_text.dart';

/// البطاقة البطلة: تدرج زمردي عميق + نقش هندسي + لمسات ذهبية (إحسان)،
/// إحصاءات بأرقام ثقيلة مفصولة بخط شفاف (المدرسة).
class AppBalanceCard extends StatelessWidget {
  const AppBalanceCard({
    super.key,
    required this.preferredCurrencyEra,
    this.totalKnownBalanceQirsh,
    this.hasUnknownBalanceAccounts = false,
    this.onSettingsTap,
    this.onAddAccountTap,
    this.onToggleMask,
    this.isMasked = false,
    this.monthIncomeQirsh,
    this.monthExpenseQirsh,
    this.comparableNetChangeQirsh,
    this.todayExpenseQirsh,
    this.title,
  });

  final CurrencyEra preferredCurrencyEra;
  final int? totalKnownBalanceQirsh;
  final bool hasUnknownBalanceAccounts;
  final bool isMasked;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onAddAccountTap;
  final VoidCallback? onToggleMask;
  final int? monthIncomeQirsh;
  final int? monthExpenseQirsh;
  final int? comparableNetChangeQirsh;
  final int? todayExpenseQirsh;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final balance = totalKnownBalanceQirsh;
    final income = monthIncomeQirsh;
    final expense = monthExpenseQirsh;
    const onHero = Colors.white;
    final onHeroMuted = Colors.white.withValues(alpha: 0.78);

    return Container(
      decoration: BoxDecoration(
        gradient: f.heroGradient,
        borderRadius: AppRadius.br24,
      ),
      child: ClipRRect(
        borderRadius: AppRadius.br24,
        child: CustomPaint(
          painter: const _BalanceRings(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ??
                            (balance == null
                                ? 'صافي الأموال'
                                : 'الرصيد المتاح'),
                        style: AppTypography.eyebrow.copyWith(
                          color: onHeroMuted,
                        ),
                      ),
                    ),
                    if (onToggleMask != null)
                      _HeroIconButton(
                        icon: isMasked
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        tooltip: isMasked ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                        onTap: onToggleMask!,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s6),
                if (balance == null)
                  Text(
                    'الرصيد غير محدد',
                    style: theme.textTheme.titleLarge?.copyWith(color: onHero),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: _balanceAmount(context, balance),
                  ),
                if (todayExpenseQirsh != null) ...[
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      text: 'صرفت اليوم ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onHeroMuted,
                      ),
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: _amount(
                            todayExpenseQirsh!,
                            theme.textTheme.labelLarge?.copyWith(
                              color: const Color(0xFFFFAAAA),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (balance == null || hasUnknownBalanceAccounts) ...[
                  const SizedBox(height: AppSpacing.s4),
                  if (balance != null)
                    Text(
                      'بعض الأرصدة الافتتاحية غير محددة.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onHeroMuted,
                      ),
                    ),
                  if (onAddAccountTap != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.goldLight,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: onAddAccountTap,
                        icon: const Icon(Icons.add_card_rounded, size: 18),
                        label: const Text('مراجعة الحسابات'),
                      ),
                    ),
                ],
                if (income != null && expense != null) ...[
                  const SizedBox(height: AppSpacing.s16),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _stat(
                              context,
                              'دخل الشهر',
                              income,
                              Icons.south_west_rounded,
                              const Color(0xFF84E8C5),
                            ),
                          ),
                          VerticalDivider(
                            color: Colors.white.withValues(alpha: 0.2),
                            width: 20,
                          ),
                          Expanded(
                            child: _stat(
                              context,
                              'مصروف الشهر',
                              expense,
                              Icons.north_east_rounded,
                              const Color(0xFFFFAAAA),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _balanceAmount(BuildContext context, int qirsh) {
    final style = AppTypography.moneyHero.copyWith(color: Colors.white);
    if (isMasked || AppMotion.reduced(context)) return _amount(qirsh, style);
    if (qirsh.abs() > 1000000000000) return _amount(qirsh, style);
    return Semantics(
      label: MoneyFormatter.format(
        amount: MoneyAmount.fromQirsh(qirsh),
        era: preferredCurrencyEra,
        spellOutCurrency: true,
      ),
      excludeSemantics: true,
      child: TweenAnimationBuilder<int>(
        key: ValueKey(preferredCurrencyEra),
        tween: IntTween(begin: qirsh, end: qirsh),
        duration: AppMotion.normal,
        curve: AppMotion.curveEnter,
        builder: (context, value, _) => _amount(value, style),
      ),
    );
  }

  Widget _stat(
    BuildContext context,
    String label,
    int qirsh,
    IconData icon,
    Color accent,
  ) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 15, color: accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.75),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: _amount(
                  qirsh,
                  AppTypography.moneyStat.copyWith(color: accent, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _amount(int qirsh, TextStyle? style, {bool showSign = false}) =>
      isMasked
      ? Text('••••••', style: style, semanticsLabel: 'المبلغ مخفي')
      : AmountText(
          amount: MoneyAmount.fromQirsh(qirsh),
          era: preferredCurrencyEra,
          style: style,
          showSign: showSign,
          abbreviateCurrency: true,
        );
}

class _BalanceRings extends CustomPainter {
  const _BalanceRings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(26, -18);
    final paint = Paint()
      ..color = const Color(0x2269C9AC)
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, 110, paint);
    canvas.drawCircle(center, 144, paint);
  }

  @override
  bool shouldRepaint(_BalanceRings oldDelegate) => false;
}

class _HeroIconButton extends StatelessWidget {
  const _HeroIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      style: IconButton.styleFrom(
        foregroundColor: const Color(0xFFCCF1E6),
        side: const BorderSide(color: Color(0x44FFFFFF)),
        minimumSize: const Size.square(44),
      ),
    );
  }
}
