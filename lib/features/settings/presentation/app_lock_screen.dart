import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/components/glass_surface.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/security/app_lock_controller.dart';

/// شاشة قفل التطبيق وطلب رمز PIN
class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({
    super.key,
    this.onSuccess,
    this.isDialogMode = false,
  });

  final VoidCallback? onSuccess;
  final bool isDialogMode;

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  String _enteredPin = '';
  String? _errorMessage;

  void _onDigitPressed(String digit) {
    if (_enteredPin.length >= 6) return;
    HapticFeedback.lightImpact();

    setState(() {
      _enteredPin += digit;
      _errorMessage = null;
    });

    if (_enteredPin.length >= 4) {
      _tryUnlock();
    }
  }

  void _onBackspacePressed() {
    if (_enteredPin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _errorMessage = null;
    });
  }

  void _tryUnlock() {
    final lockNotifier = ref.read(appLockControllerProvider.notifier);
    final success = lockNotifier.unlock(_enteredPin);

    if (success) {
      HapticFeedback.mediumImpact();
      widget.onSuccess?.call();
    } else {
      HapticFeedback.heavyImpact();
      final lockState = ref.read(appLockControllerProvider);
      setState(() {
        _enteredPin = '';
        if (lockState.isRateLimited) {
          _errorMessage = 'تم تجاوز المحاولات. انتظر ${lockState.remainingLockSeconds} ثانية.';
        } else {
          _errorMessage = 'رمز PIN غير صحيح (${lockState.failedAttempts}/5)';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // أيقونة القفل بتأثير الزجاج
                GlassSurface(
                  borderRadius: AppRadius.br24,
                  padding: const EdgeInsets.all(AppSpacing.s20),
                  child: Icon(
                    Icons.lock_rounded,
                    size: 48,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.s24),

                Text(
                  'تطبيق مصروفي مقفل',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),

                Text(
                  'أدخل رمز الـ PIN المكوّن من 4 أرقام لفتح الدفتر',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.s32),

                // مؤشرات إدخال الـ PIN
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (index) {
                    final isFilled = index < _enteredPin.length;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isFilled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                        border: Border.all(
                          color: isFilled
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outlineVariant,
                          width: 2,
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: AppSpacing.s16),

                // رسالة الخطأ إن وُجدت
                if (_errorMessage != null)
                  Text(
                    _errorMessage!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  const SizedBox(height: 20),

                const SizedBox(height: AppSpacing.s24),

                // لوحة الأرقام (Numpad)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Column(
                    children: [
                      _buildKeyRow(['1', '2', '3']),
                      const SizedBox(height: AppSpacing.s12),
                      _buildKeyRow(['4', '5', '6']),
                      const SizedBox(height: AppSpacing.s12),
                      _buildKeyRow(['7', '8', '9']),
                      const SizedBox(height: AppSpacing.s12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          const SizedBox(width: 72, height: 72),
                          _buildKeyButton('0'),
                          _buildBackspaceButton(),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map(_buildKeyButton).toList(),
    );
  }

  Widget _buildKeyButton(String digit) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onDigitPressed(digit),
        borderRadius: BorderRadius.circular(36),
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            digit,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackspaceButton() {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _onBackspacePressed,
        borderRadius: BorderRadius.circular(36),
        child: SizedBox(
          width: 72,
          height: 72,
          child: Icon(
            Icons.backspace_outlined,
            color: theme.colorScheme.onSurfaceVariant,
            size: 26,
          ),
        ),
      ),
    );
  }
}
