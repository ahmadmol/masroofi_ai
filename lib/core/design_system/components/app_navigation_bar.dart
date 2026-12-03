import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_motion.dart';
import '../tokens/app_shadows.dart';
import '../tokens/finance_colors.dart';

/// شريط تنقل عائم على شكل كبسولة (المدرسة) مع زر صوت مركزي بتدرج زمردي
/// وحلقة ذهبية (إحسان). العنصر المحدد يحصل على كبسولة ناعمة خلف الأيقونة.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onVoiceTap,
    this.onVoiceLongPress,
  });

  /// 0 الرئيسية، 1 السجل، 2 التقارير، 3 أموالي.
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onVoiceTap;

  /// ضغط مطوّل: إدخال يدوي سريع.
  final VoidCallback? onVoiceLongPress;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'الرئيسية'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'السجل'),
    (Icons.insights_outlined, Icons.insights_rounded, 'التقارير'),
    (Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet_rounded, 'أموالي'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget item(int i) {
      final (icon, selectedIcon, label) = _items[i];
      return Expanded(
        child: _NavItem(
          icon: icon,
          selectedIcon: selectedIcon,
          label: label,
          selected: currentIndex == i,
          onTap: () {
            HapticFeedback.selectionClick();
            onTabSelected(i);
          },
        ),
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
        child: SizedBox(
          height: 78,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                height: 66,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  boxShadow: isDark ? AppShadows.darkCard : AppShadows.navigation,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    item(0),
                    item(1),
                    const SizedBox(width: 76),
                    item(2),
                    item(3),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                child: VoiceOrbButton(
                  onTap: onVoiceTap,
                  onLongPress: onVoiceLongPress,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = theme.colorScheme.primary;
    final inactive = context.finance.textFaint;
    final duration = AppMotion.of(context, AppMotion.fast);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: duration,
              curve: AppMotion.curveEnter,
              width: selected ? 50 : 40,
              height: 30,
              decoration: BoxDecoration(
                color: selected
                    ? active.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                size: 22,
                color: selected ? active : inactive,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: theme.textTheme.labelSmall!.copyWith(
                fontSize: 11,
                color: selected ? active : inactive,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(label, maxLines: 1, overflow: TextOverflow.fade),
            ),
          ],
        ),
      ),
    );
  }
}

/// الزر المركزي للإدخال الصوتي — كرة زمردية بحلقة ذهبية ونبض خفيف.
class VoiceOrbButton extends StatefulWidget {
  const VoiceOrbButton({
    super.key,
    required this.onTap,
    this.onLongPress,
    this.size = 64,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double size;

  @override
  State<VoiceOrbButton> createState() => _VoiceOrbButtonState();
}

class _VoiceOrbButtonState extends State<VoiceOrbButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _pressed = false;
  bool _pulsed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating && !_pulsed) {
      _pulsed = true;
      // نبض لطيف بضع مرات للفت الانتباه ثم هدوء (لا حركة لا نهائية).
      _pulse.repeat(count: 4);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final size = widget.size;
    return Semantics(
      button: true,
      label: 'تسجيل صوتي',
      hint: 'تحدث لتسجيل مصروف أو دخل. اضغط مطولاً للإدخال اليدوي',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.mediumImpact();
          widget.onTap();
        },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                HapticFeedback.heavyImpact();
                widget.onLongPress!();
              },
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: AppMotion.fast,
          child: SizedBox(
            width: size + 16,
            height: size + 16,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) {
                    final t = _pulse.value;
                    return Container(
                      width: size + 16 * t,
                      height: size + 16 * t,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: f.gold.withValues(alpha: 0.5 * (1 - t)),
                          width: 1.5,
                        ),
                      ),
                    );
                  },
                ),
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: f.brandGradient,
                    border: Border.all(
                      color: AppColors.goldLight.withValues(alpha: 0.9),
                      width: 2,
                    ),
                    boxShadow: AppShadows.glow(AppColors.brand, alpha: 0.5),
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
