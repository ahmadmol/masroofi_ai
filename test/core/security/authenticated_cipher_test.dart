import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/security/aes_cipher.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';

void main() {
  test('NIST SP 800-38A F.5.5 AES-256-CTR known answer', () {
    final encrypted = Aes256Ctr.process(
      key: _hex(
        '603deb1015ca71be2b73aef0857d7781'
        '1f352c073b6108d72d9810a30914dff4',
      ),
      iv: _hex('f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff'),
      data: _hex(
        '6bc1bee22e409f96e93d7e117393172a'
        'ae2d8a571e03ac9c9eb76fac45af8e51'
        '30c81c46a35ce411e5fbc1191a0a52ef'
        'f69f2445df4f9b17ad2b417be66c3710',
      ),
    );
    expect(
      encrypted,
      _hex(
        '601ec313775789a5b7a7f504bbf3d228'
        'f443e3ca4d62b59aca84e990cacaf5c5'
        '2b0930daa23de94ce87017ba2d84988d'
        'dfc9c58db67aada613c2dd08457941a6',
      ),
    );
  });

  test('RFC 4231 HMAC-SHA256 test case 1', () {
    final hmac = Hmac(sha256, List.filled(20, 0x0b));
    expect(
      hmac.convert(utf8.encode('Hi There')).toString(),
      'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7',
    );
  });

  test('RFC 7914 section 11 PBKDF2-HMAC-SHA256 known answer', () {
    final derived = AuthenticatedCipher.deriveKeys(
      password: 'Password',
      salt: Uint8List.fromList(utf8.encode('NaCl')),
      iterations: 80000,
    );
    expect(
      derived,
      _hex(
        '4ddcd8f60b98be21830cee5ef22701f9'
                '641a4418d04c0414aeff08876b34ab56'
                'a1d425a1225833549adb841b51c9b317'
                '6a272bdebb a1d078478f62b397f33c8d'
            .replaceAll(' ', ''),
      ),
    );
  });

  group('Aes256Ctr & AuthenticatedCipher Cryptography Tests', () {
    test('Aes256Ctr symmetric roundtrip encrypts and decrypts correctly', () {
      final key = Uint8List.fromList(List.generate(32, (i) => i * 7 % 256));
      final iv = Uint8List.fromList(List.generate(16, (i) => i * 13 % 256));
      final plaintext = utf8.encode(
        'تجربة نص عربي سري لتطبيق مصروفي AI - مبالغ وقروش',
      );

      final ciphertext = Aes256Ctr.process(
        key: key,
        iv: iv,
        data: Uint8List.fromList(plaintext),
      );

      expect(ciphertext, isNot(equals(plaintext)));

      final decrypted = Aes256Ctr.process(key: key, iv: iv, data: ciphertext);

      expect(
        utf8.decode(decrypted),
        equals('تجربة نص عربي سري لتطبيق مصروفي AI - مبالغ وقروش'),
      );
    });

    test('AuthenticatedCipher encrypts and decrypts with correct password', () {
      const password = 'SuperSecretPassword@2026';
      final originalText =
          '{"eventCount": 42, "accounts": ["cash-1"], "totalQirsh": 500000}';
      final plaintext = Uint8List.fromList(utf8.encode(originalText));

      final package = AuthenticatedCipher.encrypt(
        plaintext: plaintext,
        password: password,
      );

      expect(package.length, greaterThan(plaintext.length));

      final decryptedBytes = AuthenticatedCipher.decrypt(
        package: package,
        password: password,
      );

      final decryptedText = utf8.decode(decryptedBytes);
      expect(decryptedText, equals(originalText));
    });

    test(
      'AuthenticatedCipher throws BackupAuthenticationFailure on wrong password',
      () {
        const password = 'CorrectPassword123';
        const wrongPassword = 'WrongPassword456';
        final plaintext = Uint8List.fromList(utf8.encode('حركات مالية حساسة'));

        final package = AuthenticatedCipher.encrypt(
          plaintext: plaintext,
          password: password,
        );

        expect(
          () => AuthenticatedCipher.decrypt(
            package: package,
            password: wrongPassword,
          ),
          throwsA(isA<BackupAuthenticationFailure>()),
        );
      },
    );

    test('AuthenticatedCipher throws on tampered ciphertext bytes', () {
      const password = 'Password@999';
      final plaintext = Uint8List.fromList(utf8.encode('بيانات مالية'));

      final package = AuthenticatedCipher.encrypt(
        plaintext: plaintext,
        password: password,
      );

      // تعديل بايت واحد في منتصف الحزمة
      final tampered = Uint8List.fromList(package);
      tampered[tampered.length ~/ 2] ^= 0xFF;

      expect(
        () =>
            AuthenticatedCipher.decrypt(package: tampered, password: password),
        throwsA(isA<BackupAuthenticationFailure>()),
      );
    });

    test('AuthenticatedCipher throws on corrupted or non-backup header', () {
      final invalidPackage = Uint8List.fromList(
        utf8.encode('NOT_A_MASROOFI_FILE_CORRUPT_DATA_EXTRA_BYTES_1234567890'),
      );

      expect(
        () => AuthenticatedCipher.decrypt(
          package: invalidPackage,
          password: 'any',
        ),
        throwsA(isA<BackupAuthenticationFailure>()),
      );
    });
  });
}

Uint8List _hex(String value) => Uint8List.fromList([
  for (var index = 0; index < value.length; index += 2)
    int.parse(value.substring(index, index + 2), radix: 16),
]);
