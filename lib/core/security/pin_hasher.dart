import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// إدارة تجزئة والتحقق من رمز الدخول (PIN) بصورة مشفرة وآمنة ومقاومة لهجمات التوقيت.
class PinHasher {
  PinHasher._();

  /// توليد ملح عشوائي بطول 16 بايت (32 حرف هكس)
  static String generateSalt() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// تجزئة رمز الـ PIN باستخدام SHA-256 مع الملح
  static String hashPin(String pin, String salt) {
    final combined = utf8.encode('$salt:$pin');
    return sha256.convert(combined).toString();
  }

  /// التحقق من صحة رمز الـ PIN في زمن ثابت
  static bool verifyPin({
    required String enteredPin,
    required String salt,
    required String storedHash,
  }) {
    final computedHash = hashPin(enteredPin, salt);
    if (computedHash.length != storedHash.length) {
      return false;
    }

    var diff = 0;
    for (var i = 0; i < computedHash.length; i++) {
      diff |= computedHash.codeUnitAt(i) ^ storedHash.codeUnitAt(i);
    }
    return diff == 0;
  }
}
