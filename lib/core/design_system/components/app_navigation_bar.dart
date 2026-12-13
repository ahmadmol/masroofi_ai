import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_motion.dart';
import '../tokens/app_shadows.dart';
import '../tokens/finance_colors.dart';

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
    (
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded,
      'أموالي',
    ),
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

    final navigation = !kIsWeb && Platform.isAndroid
        ? _ComposeNavigation(
            selected: currentIndex,
            onSelect: onTabSelected,
            onVoice: onVoiceTap,
            onType: onVoiceLongPress,
          )
        : Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                height: 66,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(23),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  boxShadow: isDark ? null : AppShadows.navigation,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    item(0),
                    item(1),
                    const SizedBox(width: 64),
                    item(2),
                    item(3),
                  ],
                ),
              ),
              Positioned(
                top: 1,
                child: VoiceOrbButton(
                  onTap: onVoiceTap,
                  onLongPress: onVoiceLongPress,
                ),
              ),
            ],
          );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
        child: SizedBox(height: 76, child: navigation),
      ),
    );
  }
}

class _ComposeNavigation extends StatefulWidget {
  const _ComposeNavigation({
    required this.selected,
    required this.onSelect,
    required this.onVoice,
    required this.onType,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onVoice;
  final VoidCallback? onType;

  @override
  State<_ComposeNavigation> createState() => _ComposeNavigationState();
}

class _ComposeNavigationState extends State<_ComposeNavigation> {
  static const _viewType = 'masroofi/compose_navigation';
  MethodChannel? _channel;
  Map<String, Object>? _sent;

  Map<String, Object> get _style => {
    'selected': widget.selected,
    'rtl': Directionality.of(context) == TextDirection.rtl,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'reducedMotion': AppMotion.reduced(context),
    'canType': widget.onType != null,
  };

  void _sync() {
    final channel = _channel;
    final style = _style;
    if (channel == null || mapEquals(style, _sent)) return;
    _sent = style;
    channel.invokeMethod<void>('update', style);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_ComposeNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('$_viewType/$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        switch (call.method) {
          case 'select':
            final index = call.arguments;
            if (index is int && index >= 0 && index < 4) {
              HapticFeedback.selectionClick();
              widget.onSelect(index);
            }
          case 'voice':
            HapticFeedback.mediumImpact();
            widget.onVoice();
          case 'type':
            HapticFeedback.heavyImpact();
            widget.onType?.call();
        }
      });
    _sent = null;
    _sync();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AndroidView(
    viewType: _viewType,
    creationParams: _style,
    creationParamsCodec: const StandardMessageCodec(),
    onPlatformViewCreated: _created,
  );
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
              width: 36,
              height: 28,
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
            AnimatedOpacity(
              duration: duration,
              opacity: selected ? 1 : 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: active,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(dimension: 4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VoiceOrbButton extends StatefulWidget {
  const VoiceOrbButton({
    super.key,
    required this.onTap,
    this.onLongPress,
    this.size = 61,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double size;

  @override
  State<VoiceOrbButton> createState() => _VoiceOrbButtonState();
}

class _VoiceOrbButtonState extends State<VoiceOrbButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
          scale: _pressed && !AppMotion.reduced(context) ? 0.94 : 1,
          duration: AppMotion.of(context, AppMotion.fast),
          curve: AppMotion.curveEnter,
          child: Container(
            width: widget.size,
            height: widget.size,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border.all(color: colors.primary.withValues(alpha: 0.36)),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic_none_rounded,
                color: colors.onPrimary,
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
