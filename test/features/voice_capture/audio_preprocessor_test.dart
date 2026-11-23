import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/voice_capture/data/audio_preprocessor.dart';

void main() {
  const preprocessor = AudioPreprocessor();
  const sampleRate = 16000;

  group('AudioPreprocessor — اختبارات معالجة الصوت والـ VAD والتقطيع', () {
    test('1. كشف الصمت التام وتجنب تشغيل النموذج على الفراغ', () {
      final silentSamples = Float32List(sampleRate * 3); // 3 seconds of zero
      final result = preprocessor.process(silentSamples, sampleRate: sampleRate);

      expect(result.isSilent, isTrue);
      expect(result.chunks.isEmpty, isTrue);
    });

    test('2. اقتطاع الصمت الأولي والنهائي وتطبيع السعة', () {
      // 1 ثانية صمت + 1 ثانية كلام منخفض السعة (0.1) + 1 ثانية صمت
      final samples = Float32List(sampleRate * 3);
      for (int i = sampleRate; i < sampleRate * 2; i++) {
        // نغمة بسيطة بسعة 0.1
        samples[i] = 0.1 * math.sin(2 * math.pi * 440 * (i / sampleRate));
      }

      final result = preprocessor.process(samples, sampleRate: sampleRate);

      expect(result.isSilent, isFalse);
      expect(result.chunks.length, 1);
      final processed = result.chunks.first;

      // يجب أن يكون الطول أقل من 3 ثوانٍ نتيجة قص الصمت
      expect(processed.length, lessThan(sampleRate * 3));

      // يجب أن ترتفع السعة القصوى لتصل قريباً من 0.90
      double maxAbs = 0.0;
      for (int i = 0; i < processed.length; i++) {
        final abs = processed[i].abs();
        if (abs > maxAbs) maxAbs = abs;
      }
      expect(maxAbs, greaterThanOrEqualTo(0.85));
    });

    test('3. تقسيم التسجيل الطويل (> 25 ثانية) إلى مقاطع آمنة تمنع تحذير Sherpa-ONNX', () {
      // إنشاء تسجيل بطول 35 ثانية
      final longSamples = Float32List(sampleRate * 35);
      for (int i = 0; i < longSamples.length; i++) {
        longSamples[i] = 0.15 * math.sin(2 * math.pi * 300 * (i / sampleRate));
      }

      final result = preprocessor.process(longSamples, sampleRate: sampleRate);

      expect(result.isSilent, isFalse);
      expect(result.chunks.length, greaterThanOrEqualTo(2));

      // التحقق من أن كل مقطع لا يتجاوز 25 ثانية (400,000 عينة)
      for (final chunk in result.chunks) {
        expect(chunk.length, lessThanOrEqualTo(25 * sampleRate));
        expect(chunk.isNotEmpty, isTrue);
      }
    });

    test('4. تنقية الهلوسات المتكررة من فك التشفير', () {
      const repetitiveText =
          'لقد أعرف أن تتعرف أن تتعرف أن تتعرف أن تتعرف';
      final cleanText =
          AudioPreprocessor.deduplicateRepetitivePhrases(repetitiveText);

      expect(cleanText, 'لقد أعرف أن تتعرف');

      const singleWordLoop = 'صرفت قهوة قهوة قهوة قهوة اليوم';
      final cleanSingle =
          AudioPreprocessor.deduplicateRepetitivePhrases(singleWordLoop);

      expect(cleanSingle, 'صرفت قهوة اليوم');
    });
  });
}
