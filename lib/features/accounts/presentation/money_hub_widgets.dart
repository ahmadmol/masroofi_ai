import 'package:flutter/material.dart';

import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';

/// مكوّنات مشتركة بين تبويبات «أموالي» (الحسابات، الديون، الميزانيات، الجمعيات).

/// قائمة تبويب قابلة للتمرير تعمل داخل [NestedScrollView] الخاص بشاشة أموالي
/// (مع حقن تداخل الترويسة المثبتة) أو مستقلة تماماً.
class MoneyHubTabScroll extends StatelessWidget {
  const MoneyHubTabScroll({
    super.key,
    required this.children,
    this.inNestedScroll = false,
    this.storageKey,
  });

  final List<Widget> children;
  final bool inNestedScroll;
  final String? storageKey;

  /// مساحة سفلية تتجاوز شريط التنقل العائم.
  static const double bottomInset = 128;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      key: storageKey == null ? null : PageStorageKey<String>(storageKey!),
      slivers: [
        if (inNestedScroll)
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
        SliverPadding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.s16,
            AppSpacing.s16,
            AppSpacing.s16,
            bottomInset,
          ),
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }
}

/// مبلغ يحترم وضع إخفاء المبالغ.
class MaskableAmount extends StatelessWidget {
  const MaskableAmount({
    super.key,
    required this.qirsh,
    this.masked = false,
    this.era = CurrencyEra.newEra,
    this.style,
    this.colorType = AmountColorType.standard,
    this.showSign = false,
    this.abbreviate = true,
  });

  final int qirsh;
  final bool masked;
  final CurrencyEra era;
  final TextStyle? style;
  final AmountColorType colorType;
  final bool showSign;
  final bool abbreviate;

  @override
  Widget build(BuildContext context) {
    if (masked) {
      final theme = Theme.of(context);
      return Text(
        '••••••',
        semanticsLabel: 'المبلغ مخفي',
        style: (style ?? theme.textTheme.titleMedium)?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      );
    }
    return AmountText(
      amount: MoneyAmount.fromQirsh(qirsh),
      era: era,
      style: style,
      colorType: colorType,
      showSign: showSign,
      abbreviateCurrency: abbreviate,
    );
  }
}

/// خيار في المحدد المقسّم.
class HubSegment<T> {
  const HubSegment(this.value, this.label, {this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

/// محدد مقسّم على شكل كبسولة (نمط شريط التنقل العائم).
class HubSegmentedControl<T> extends StatelessWidget {
  const HubSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<HubSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final duration = AppMotion.of(context, AppMotion.normal);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: AppRadius.brPill,
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          for (final s in segments)
            Expanded(
              child: Semantics(
                button: true,
                selected: s.value == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(s.value),
                  child: AnimatedContainer(
                    duration: duration,
                    curve: AppMotion.curveDefault,
                    height: 36,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: s.value == selected
                          ? theme.colorScheme.surface
                          : null,
                      borderRadius: AppRadius.brPill,
                      boxShadow: s.value == selected ? f.cardShadow : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (s.icon != null) ...[
                            Icon(
                              s.icon,
                              size: 15,
                              color: s.value == selected
                                  ? theme.colorScheme.primary
                                  : f.textMuted,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            s.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: s.value == selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: s.value == selected
                                  ? theme.colorScheme.primary
                                  : f.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة إحصاء ملوّنة بتعبئة ناعمة (لي/عليّ، المصروف/المتبقي…).
class HubStatTile extends StatelessWidget {
  const HubStatTile({
    super.key,
    required this.label,
    required this.qirsh,
    required this.color,
    required this.softColor,
    required this.icon,
    this.masked = false,
    this.era = CurrencyEra.newEra,
    this.caption,
    this.onTap,
  });

  final String label;
  final int qirsh;
  final Color color;
  final Color softColor;
  final IconData icon;
  final bool masked;
  final CurrencyEra era;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: softColor,
      borderRadius: AppRadius.br16,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.br16,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIconTile(
                    icon: icon,
                    color: color,
                    size: 28,
                    iconSize: 16,
                    circle: true,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: MaskableAmount(
                  qirsh: qirsh,
                  masked: masked,
                  era: era,
                  style: theme.textTheme.titleMedium?.copyWith(color: color),
                ),
              ),
              if (caption != null) ...[
                const SizedBox(height: 2),
                Text(
                  caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.finance.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// مقبض وترويسة موحّدة لأوراق التحرير السفلية في أموالي.
class HubSheetFrame extends StatelessWidget {
  const HubSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.icon,
    this.iconColor,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s20,
            AppSpacing.s12,
            AppSpacing.s20,
            AppSpacing.s20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: AppRadius.brPill,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              Row(
                children: [
                  if (icon != null) ...[
                    AppIconTile(icon: icon!, color: iconColor, size: 40),
                    const SizedBox(width: AppSpacing.s12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.finance.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.surface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// تسمية حقل صغيرة فوق مجموعات الاختيار.
class HubFieldLabel extends StatelessWidget {
  const HubFieldLabel(this.text, {super.key, this.helper});

  final String text;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (helper != null)
            Text(
              helper!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.finance.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

/// صيغة عدّ عربية بسيطة: «حساب واحد»، «حسابان»، «3 حسابات»، «11 حساباً».
String arabicCount(
  int n, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (n == 1) return one;
  if (n == 2) return two;
  final mod100 = n % 100;
  if (mod100 >= 3 && mod100 <= 10) return '$n $few';
  return '$n $many';
}

/// اسم الشهر العربي المستخدم في سوريا (كانون الثاني، شباط…).
const List<String> syrianMonthNames = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

String syrianMonthLabel(DateTime month) =>
    '${syrianMonthNames[month.month - 1]} ${month.year}';
