import 'dart:typed_data';

/// تنفيذ نقي ومستقل لخوارزمية التشفير القياسية AES-256 بوضع العداد (CTR Mode).
///
/// تم اعتماده لتوفير تشفير مصادق عليه وسريع وخالٍ من أي اعتمادات برمجية أو قيود نظام تشغيل،
/// وفق معيار NIST FIPS 197 و NIST SP 800-38A.
class Aes256Ctr {
  Aes256Ctr._();

  static const List<int> _sBox = [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
  ];

  static const List<int> _rcon = [
    0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36,
  ];

  /// توليد مفاتيح الجولات (Key Expansion) لـ AES-256 (32 بايت -> 240 بايت)
  static Uint32List _expandKey(Uint8List key) {
    if (key.length != 32) {
      throw ArgumentError('مفتاح AES-256 يجب أن يكون بطول 32 بايت تماماً');
    }

    final w = Uint32List(60);
    final byteData = ByteData.sublistView(key);

    for (var i = 0; i < 8; i++) {
      w[i] = byteData.getUint32(i * 4, Endian.big);
    }

    for (var i = 8; i < 60; i++) {
      var temp = w[i - 1];
      if (i % 8 == 0) {
        // RotWord + SubWord + Rcon
        final r = ((temp << 8) | (temp >>> 24)) & 0xFFFFFFFF;
        final b0 = _sBox[(r >>> 24) & 0xFF];
        final b1 = _sBox[(r >>> 16) & 0xFF];
        final b2 = _sBox[(r >>> 8) & 0xFF];
        final b3 = _sBox[r & 0xFF];
        temp = ((b0 << 24) | (b1 << 16) | (b2 << 8) | b3) ^ (_rcon[i ~/ 8] << 24);
      } else if (i % 8 == 4) {
        // SubWord فقط لـ AES-256
        final b0 = _sBox[(temp >>> 24) & 0xFF];
        final b1 = _sBox[(temp >>> 16) & 0xFF];
        final b2 = _sBox[(temp >>> 8) & 0xFF];
        final b3 = _sBox[temp & 0xFF];
        temp = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;
      }
      w[i] = (w[i - 8] ^ temp) & 0xFFFFFFFF;
    }

    return w;
  }

  static int _xtimes(int b) {
    return ((b << 1) ^ (((b >>> 7) & 1) * 0x11b)) & 0xFF;
  }

  /// تشفير كتلة وحيدة بطول 16 بايت
  static void _encryptBlock(Uint8List blockIn, Uint8List blockOut, Uint32List w) {
    var state = Uint8List(16);
    state.setRange(0, 16, blockIn);

    // إضافة المفتاح الابتدائي (AddRoundKey - Round 0)
    for (var c = 0; c < 4; c++) {
      final word = w[c];
      state[c * 4 + 0] ^= (word >>> 24) & 0xFF;
      state[c * 4 + 1] ^= (word >>> 16) & 0xFF;
      state[c * 4 + 2] ^= (word >>> 8) & 0xFF;
      state[c * 4 + 3] ^= word & 0xFF;
    }

    // الجولات من 1 إلى 13
    for (var round = 1; round <= 13; round++) {
      // 1. SubBytes
      for (var i = 0; i < 16; i++) {
        state[i] = _sBox[state[i]];
      }

      // 2. ShiftRows
      final s1 = state[1];
      state[1] = state[5];
      state[5] = state[9];
      state[9] = state[13];
      state[13] = s1;

      final s2 = state[2];
      final s6 = state[6];
      state[2] = state[10];
      state[6] = state[14];
      state[10] = s2;
      state[14] = s6;

      final s15 = state[15];
      state[15] = state[11];
      state[11] = state[7];
      state[7] = state[3];
      state[3] = s15;

      // 3. MixColumns
      for (var c = 0; c < 4; c++) {
        final i0 = c * 4;
        final a0 = state[i0];
        final a1 = state[i0 + 1];
        final a2 = state[i0 + 2];
        final a3 = state[i0 + 3];

        state[i0] = (_xtimes(a0) ^ (_xtimes(a1) ^ a1) ^ a2 ^ a3) & 0xFF;
        state[i0 + 1] = (a0 ^ _xtimes(a1) ^ (_xtimes(a2) ^ a2) ^ a3) & 0xFF;
        state[i0 + 2] = (a0 ^ a1 ^ _xtimes(a2) ^ (_xtimes(a3) ^ a3)) & 0xFF;
        state[i0 + 3] = ((_xtimes(a0) ^ a0) ^ a1 ^ a2 ^ _xtimes(a3)) & 0xFF;
      }

      // 4. AddRoundKey
      for (var c = 0; c < 4; c++) {
        final word = w[round * 4 + c];
        state[c * 4 + 0] ^= (word >>> 24) & 0xFF;
        state[c * 4 + 1] ^= (word >>> 16) & 0xFF;
        state[c * 4 + 2] ^= (word >>> 8) & 0xFF;
        state[c * 4 + 3] ^= word & 0xFF;
      }
    }

    // الجولة الأخيرة (Round 14) - دون MixColumns
    for (var i = 0; i < 16; i++) {
      state[i] = _sBox[state[i]];
    }

    final s1 = state[1];
    state[1] = state[5];
    state[5] = state[9];
    state[9] = state[13];
    state[13] = s1;

    final s2 = state[2];
    final s6 = state[6];
    state[2] = state[10];
    state[6] = state[14];
    state[10] = s2;
    state[14] = s6;

    final s15 = state[15];
    state[15] = state[11];
    state[11] = state[7];
    state[7] = state[3];
    state[3] = s15;

    for (var c = 0; c < 4; c++) {
      final word = w[14 * 4 + c];
      state[c * 4 + 0] ^= (word >>> 24) & 0xFF;
      state[c * 4 + 1] ^= (word >>> 16) & 0xFF;
      state[c * 4 + 2] ^= (word >>> 8) & 0xFF;
      state[c * 4 + 3] ^= word & 0xFF;
    }

    blockOut.setRange(0, 16, state);
  }

  /// زيادة قيمة العداد المكون من 16 بايت (Big-Endian increment)
  static void _incrementCounter(Uint8List counter) {
    for (var i = 15; i >= 0; i--) {
      counter[i] = (counter[i] + 1) & 0xFF;
      if (counter[i] != 0) {
        break;
      }
    }
  }

  /// تشفير أو فك تشفير البيانات عبر وضع CTR
  ///
  /// بما أن وضع العداد متماثل (Symmetric Keystream XOR)، فإن التشفير وفك التشفير هما نفس العملية تماماً.
  static Uint8List process({
    required Uint8List key,
    required Uint8List iv,
    required Uint8List data,
  }) {
    if (key.length != 32) {
      throw ArgumentError('مفتاح التشفير يجب أن يكون بطول 32 بايت (256-bit)');
    }
    if (iv.length != 16) {
      throw ArgumentError('متجه التهيئة (IV) يجب أن يكون بطول 16 بايت (128-bit)');
    }

    final w = _expandKey(key);
    final counter = Uint8List(16);
    counter.setRange(0, 16, iv);

    final result = Uint8List(data.length);
    final keyStreamBlock = Uint8List(16);

    for (var offset = 0; offset < data.length; offset += 16) {
      _encryptBlock(counter, keyStreamBlock, w);
      _incrementCounter(counter);

      final blockSize = (offset + 16 <= data.length) ? 16 : data.length - offset;
      for (var i = 0; i < blockSize; i++) {
        result[offset + i] = data[offset + i] ^ keyStreamBlock[i];
      }
    }

    return result;
  }
}
