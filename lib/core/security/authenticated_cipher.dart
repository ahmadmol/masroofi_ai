import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'aes_cipher.dart';

/// استثناء فشل التحقق من كلمة المرور أو تلف البيانات
class BackupAuthenticationFailure implements Exception {
  final String message;
  const BackupAuthenticationFailure(this.message);

  @override
  String toString() => 'BackupAuthenticationFailure: $message';
}

/// تشفير مصادق عليه (Authenticated Encryption) يجمع بين AES-256-CTR و HMAC-SHA256
/// مع اشتقاق المفاتيح عبر PBKDF2-HMAC-SHA256 وفق أعلى معايير الخصوصية والأمان.
class AuthenticatedCipher {
  AuthenticatedCipher._();

  static const String magicHeader = 'MASROOFI_BAK_V1';
  static const int saltLength = 16;
  static const int ivLength = 16;
  static const int macLength = 32;
  static const int pbkdf2Iterations = 10000;

  /// اشتقاق مفاتيح التشفير والمصادقة (64 بايت: 32 بايت AES + 32 بايت HMAC)
  static Uint8List deriveKeys({
    required String password,
    required Uint8List salt,
    int iterations = pbkdf2Iterations,
  }) {
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);

    // نحتاج إلى كتلتين (Block 1: 32 بايت، Block 2: 32 بايت)
    final derived = Uint8List(64);

    for (var blockIndex = 1; blockIndex <= 2; blockIndex++) {
      // U_1 = HMAC(password, salt || INT_32_BE(blockIndex))
      final saltPlusIndex = Uint8List(salt.length + 4);
      saltPlusIndex.setRange(0, salt.length, salt);
      ByteData.view(saltPlusIndex.buffer).setUint32(salt.length, blockIndex, Endian.big);

      var u = Uint8List.fromList(hmac.convert(saltPlusIndex).bytes);
      final t = Uint8List.fromList(u);

      for (var iter = 1; iter < iterations; iter++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var k = 0; k < 32; k++) {
          t[k] ^= u[k];
        }
      }

      derived.setRange((blockIndex - 1) * 32, blockIndex * 32, t);
    }

    return derived;
  }

  /// تشفير البيانات وتغليفها بحزمة مشفرة ومصادق عليها
  static Uint8List encrypt({
    required Uint8List plaintext,
    required String password,
    Uint8List? customSalt,
    Uint8List? customIv,
  }) {
    final secureRandom = Random.secure();

    // 1. توليد الملح (Salt) والمتجه (IV)
    final salt = customSalt ?? Uint8List(saltLength);
    if (customSalt == null) {
      for (var i = 0; i < saltLength; i++) {
        salt[i] = secureRandom.nextInt(256);
      }
    }

    final iv = customIv ?? Uint8List(ivLength);
    if (customIv == null) {
      for (var i = 0; i < ivLength; i++) {
        iv[i] = secureRandom.nextInt(256);
      }
    }

    // 2. اشتقاق المفاتيح
    final derivedKeys = deriveKeys(password: password, salt: salt);
    final encKey = derivedKeys.sublist(0, 32);
    final macKey = derivedKeys.sublist(32, 64);

    // 3. التشفير بـ AES-256-CTR
    final ciphertext = Aes256Ctr.process(key: encKey, iv: iv, data: plaintext);

    // 4. حساب بصمة المصادقة HMAC-SHA256 (Encrypt-then-MAC)
    final headerBytes = utf8.encode(magicHeader);
    final dataToAuthenticate = Uint8List(
      headerBytes.length + salt.length + iv.length + ciphertext.length,
    );

    var offset = 0;
    dataToAuthenticate.setRange(offset, offset + headerBytes.length, headerBytes);
    offset += headerBytes.length;
    dataToAuthenticate.setRange(offset, offset + salt.length, salt);
    offset += salt.length;
    dataToAuthenticate.setRange(offset, offset + iv.length, iv);
    offset += iv.length;
    dataToAuthenticate.setRange(offset, offset + ciphertext.length, ciphertext);

    final hmac = Hmac(sha256, macKey);
    final mac = Uint8List.fromList(hmac.convert(dataToAuthenticate).bytes);

    // 5. تجميع الحزمة النهائية: [Header][Salt][IV][Ciphertext][MAC]
    final package = Uint8List(
      headerBytes.length + salt.length + iv.length + ciphertext.length + mac.length,
    );

    offset = 0;
    package.setRange(offset, offset + headerBytes.length, headerBytes);
    offset += headerBytes.length;
    package.setRange(offset, offset + salt.length, salt);
    offset += salt.length;
    package.setRange(offset, offset + iv.length, iv);
    offset += iv.length;
    package.setRange(offset, offset + ciphertext.length, ciphertext);
    offset += ciphertext.length;
    package.setRange(offset, offset + mac.length, mac);

    return package;
  }

  /// فك تشفير الحزمة والتحقق الصارم من صحتها ومن كلمة المرور
  static Uint8List decrypt({
    required Uint8List package,
    required String password,
  }) {
    final headerBytes = utf8.encode(magicHeader);
    final minLength = headerBytes.length + saltLength + ivLength + macLength;

    if (package.length < minLength) {
      throw const BackupAuthenticationFailure('الملف أصغر من الحجم المعتمد لحزمة النسخ الاحتياطي');
    }

    // 1. التحقق من الترويسة السحرية
    for (var i = 0; i < headerBytes.length; i++) {
      if (package[i] != headerBytes[i]) {
        throw const BackupAuthenticationFailure('الترويسة السحرية غير متطابقة؛ الملف ليس نسخة احتياطية من مصروفي');
      }
    }

    // 2. استخراج المكونات
    var offset = headerBytes.length;
    final salt = package.sublist(offset, offset + saltLength);
    offset += saltLength;
    final iv = package.sublist(offset, offset + ivLength);
    offset += ivLength;

    final ciphertextLength = package.length - offset - macLength;
    final ciphertext = package.sublist(offset, offset + ciphertextLength);
    offset += ciphertextLength;

    final expectedMac = package.sublist(offset, offset + macLength);

    // 3. اشتقاق المفاتيح والتحقق من الـ HMAC في زمن ثابت
    final derivedKeys = deriveKeys(password: password, salt: salt);
    final encKey = derivedKeys.sublist(0, 32);
    final macKey = derivedKeys.sublist(32, 64);

    final dataToAuthenticate = Uint8List(
      headerBytes.length + salt.length + iv.length + ciphertext.length,
    );

    var authOffset = 0;
    dataToAuthenticate.setRange(authOffset, authOffset + headerBytes.length, headerBytes);
    authOffset += headerBytes.length;
    dataToAuthenticate.setRange(authOffset, authOffset + salt.length, salt);
    authOffset += salt.length;
    dataToAuthenticate.setRange(authOffset, authOffset + iv.length, iv);
    authOffset += iv.length;
    dataToAuthenticate.setRange(authOffset, authOffset + ciphertext.length, ciphertext);

    final hmac = Hmac(sha256, macKey);
    final calculatedMac = hmac.convert(dataToAuthenticate).bytes;

    // مقارنة في زمن ثابت (Constant-time comparison) لمنع هجمات التوقيت (Timing Attacks)
    var diff = 0;
    for (var i = 0; i < macLength; i++) {
      diff |= expectedMac[i] ^ calculatedMac[i];
    }

    if (diff != 0) {
      throw const BackupAuthenticationFailure('كلمة المرور غير صحيحة أو تم التلاعب بملف النسخة الاحتياطية');
    }

    // 4. فك التشفير بـ AES-256-CTR
    return Aes256Ctr.process(key: encKey, iv: iv, data: ciphertext);
  }
}
