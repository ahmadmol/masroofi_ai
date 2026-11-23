import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/settings/presentation/settings_controller.dart';
import 'pin_hasher.dart';

/// حالة قفل التطبيق
class AppLockState {
  const AppLockState({
    required this.isLocked,
    required this.isPinConfigured,
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  final bool isLocked;
  final bool isPinConfigured;
  final int failedAttempts;
  final DateTime? lockedUntil;

  bool get isRateLimited {
    if (lockedUntil == null) return false;
    return DateTime.now().isBefore(lockedUntil!);
  }

  int get remainingLockSeconds {
    if (lockedUntil == null) return 0;
    final diff = lockedUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  AppLockState copyWith({
    bool? isLocked,
    bool? isPinConfigured,
    int? failedAttempts,
    DateTime? lockedUntil,
    bool clearLockUntil = false,
  }) {
    return AppLockState(
      isLocked: isLocked ?? this.isLocked,
      isPinConfigured: isPinConfigured ?? this.isPinConfigured,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntil: clearLockUntil ? null : (lockedUntil ?? this.lockedUntil),
    );
  }
}

/// مزود ومتحكم قفل التطبيق ورمز الـ PIN
final appLockControllerProvider =
    NotifierProvider<AppLockNotifier, AppLockState>(() {
  return AppLockNotifier();
});

class AppLockNotifier extends Notifier<AppLockState> {
  @override
  AppLockState build() {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final settings = settingsAsync.asData?.value;

    final isConfigured = settings != null &&
        settings.appLockEnabled &&
        settings.appLockPinHash != null &&
        settings.appLockSalt != null;

    return AppLockState(
      isLocked: isConfigured,
      isPinConfigured: isConfigured,
    );
  }

  /// تعيين رمز PIN جديد
  Future<void> setPin(String newPin) async {
    if (newPin.length < 4) {
      throw ArgumentError('رمز PIN يجب أن يتكون من 4 أرقام على الأقل');
    }

    final salt = PinHasher.generateSalt();
    final hash = PinHasher.hashPin(newPin, salt);

    await ref.read(settingsControllerProvider.notifier).updateAppLock(
          enabled: true,
          pinHash: hash,
          salt: salt,
        );

    state = state.copyWith(
      isPinConfigured: true,
      isLocked: false,
      failedAttempts: 0,
      clearLockUntil: true,
    );
  }

  /// إزالة وإلغاء رمز PIN وقفل التطبيق
  Future<void> removePin() async {
    await ref.read(settingsControllerProvider.notifier).updateAppLock(
          enabled: false,
          clearPin: true,
        );

    state = const AppLockState(
      isLocked: false,
      isPinConfigured: false,
    );
  }

  /// محاولة فك القفل بالرمز
  bool unlock(String pin) {
    if (!state.isPinConfigured) {
      state = state.copyWith(isLocked: false);
      return true;
    }

    if (state.isRateLimited) {
      return false;
    }

    final settings = ref.read(settingsControllerProvider).asData?.value;
    if (settings == null || settings.appLockSalt == null || settings.appLockPinHash == null) {
      // مبدأ الأمان الصارم (Fail-Closed): إذا تعذرت قراءة الإعدادات أو مفاتيح الـ PIN
      // يُمنع الفتح التلقائي تماماً ويظل التطبيق مغلقاً.
      return false;
    }

    final isValid = PinHasher.verifyPin(
      enteredPin: pin,
      salt: settings.appLockSalt!,
      storedHash: settings.appLockPinHash!,
    );

    if (isValid) {
      state = state.copyWith(
        isLocked: false,
        failedAttempts: 0,
        clearLockUntil: true,
      );
      return true;
    } else {
      final newAttempts = state.failedAttempts + 1;
      DateTime? lockUntil;
      if (newAttempts >= 5) {
        lockUntil = DateTime.now().add(const Duration(seconds: 30));
      }

      state = state.copyWith(
        failedAttempts: newAttempts,
        lockedUntil: lockUntil,
      );
      return false;
    }
  }

  /// قفل التطبيق فوراً
  void lock() {
    if (state.isPinConfigured) {
      state = state.copyWith(isLocked: true);
    }
  }
}
