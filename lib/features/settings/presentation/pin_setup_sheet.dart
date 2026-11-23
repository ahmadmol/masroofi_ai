import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/pin_hasher.dart';
import 'settings_controller.dart';

/// نافذة إعداد وتعديل رمز قفل التطبيق (PIN)
class PinSetupSheet extends ConsumerStatefulWidget {
  const PinSetupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PinSetupSheet(),
    );
  }

  @override
  ConsumerState<PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends ConsumerState<PinSetupSheet> {
  int _step = 0; // 0: Old PIN (if configured), 1: New PIN, 2: Confirm PIN
  String _oldPin = '';
  String _newPin = '';
  String _confirmPin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    final lockState = ref.read(appLockControllerProvider);
    _step = lockState.isPinConfigured ? 0 : 1;
  }

  void _onDigit(String digit) {
    if (_getCurrentPin().length >= 4) return;
    HapticFeedback.lightImpact();

    setState(() {
      _setCurrentPin(_getCurrentPin() + digit);
      _error = null;
    });

    if (_getCurrentPin().length == 4) {
      _processStep();
    }
  }

  void _onBackspace() {
    final current = _getCurrentPin();
    if (current.isEmpty) return;
    HapticFeedback.selectionClick();

    setState(() {
      _setCurrentPin(current.substring(0, current.length - 1));
      _error = null;
    });
  }

  String _getCurrentPin() {
    switch (_step) {
      case 0:
        return _oldPin;
      case 1:
        return _newPin;
      case 2:
      default:
        return _confirmPin;
    }
  }

  void _setCurrentPin(String val) {
    switch (_step) {
      case 0:
        _oldPin = val;
        break;
      case 1:
        _newPin = val;
        break;
      case 2:
      default:
        _confirmPin = val;
        break;
    }
  }

  void _processStep() {
    if (_step == 0) {
      // التحقق من الرمز القديم
      final settings = ref.read(settingsControllerProvider).asData?.value;
      if (settings != null && settings.appLockSalt != null && settings.appLockPinHash != null) {
        final ok = PinHasher.verifyPin(
          enteredPin: _oldPin,
          salt: settings.appLockSalt!,
          storedHash: settings.appLockPinHash!,
        );
        if (ok) {
          setState(() {
            _step = 1;
          });
        } else {
          setState(() {
            _oldPin = '';
            _error = 'الرمز الحالي غير صحيح';
          });
        }
      }
    } else if (_step == 1) {
      setState(() {
        _step = 2;
      });
    } else if (_step == 2) {
      if (_newPin == _confirmPin) {
        ref.read(appLockControllerProvider.notifier).setPin(_newPin);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تفعيل رمز قفل التطبيق بنجاح'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      } else {
        setState(() {
          _confirmPin = '';
          _error = 'الرمزان غير متطابقين، حاول مجدداً';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lockState = ref.watch(appLockControllerProvider);

    String title;
    String subtitle;
    if (_step == 0) {
      title = 'أدخل الرمز الحالي';
      subtitle = 'أدخل رمز الـ PIN الحالي للمتابعة';
    } else if (_step == 1) {
      title = 'تعيين رمز PIN جديد';
      subtitle = 'اختر رمزاً مكوّناً من 4 أرقام';
    } else {
      title = 'تأكيد رمز PIN';
      subtitle = 'أعد إدخال الرمز الجديد للتأكيد';
    }

    final currentPin = _getCurrentPin();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s24),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: AppRadius.br8,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),

            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s24),

            // مؤشرات الـ PIN
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (index) {
                final isFilled = index < currentPin.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                  width: 14,
                  height: 14,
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
            const SizedBox(height: AppSpacing.s12),

            if (_error != null)
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              )
            else
              const SizedBox(height: 20),

            const SizedBox(height: AppSpacing.s16),

            // لوحة أرقام مصغرة
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Column(
                children: [
                  _buildRow(['1', '2', '3']),
                  const SizedBox(height: AppSpacing.s8),
                  _buildRow(['4', '5', '6']),
                  const SizedBox(height: AppSpacing.s8),
                  _buildRow(['7', '8', '9']),
                  const SizedBox(height: AppSpacing.s8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      const SizedBox(width: 64, height: 64),
                      _buildKey('0'),
                      _buildBackspace(),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            if (lockState.isPinConfigured && _step == 0)
              TextButton.icon(
                onPressed: () async {
                  await ref.read(appLockControllerProvider.notifier).removePin();
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم إلغاء قفل التطبيق')),
                    );
                  }
                },
                icon: const Icon(Icons.lock_open_rounded, color: Colors.red),
                label: const Text(
                  'إلغاء قفل التطبيق بالكامل',
                  style: TextStyle(color: Colors.red),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map(_buildKey).toList(),
    );
  }

  Widget _buildKey(String digit) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onDigit(digit),
        borderRadius: BorderRadius.circular(32),
        child: Container(
          width: 64,
          height: 64,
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
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackspace() {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _onBackspace,
        borderRadius: BorderRadius.circular(32),
        child: SizedBox(
          width: 64,
          height: 64,
          child: Icon(
            Icons.backspace_outlined,
            color: theme.colorScheme.onSurfaceVariant,
            size: 22,
          ),
        ),
      ),
    );
  }
}
