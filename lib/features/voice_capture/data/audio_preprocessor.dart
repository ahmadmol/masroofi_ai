import 'dart:math' as math;
import 'dart:typed_data';

/// نتائج تقسيم ومعالجة العينات الصوتية
class ProcessedAudioChunks {
  const ProcessedAudioChunks({
    required this.chunks,
    required this.sampleRate,
    required this.isSilent,
    required this.originalSampleCount,
    this.retainedStartSample = 0,
    this.retainedEndSample = 0,
  });

  /// المقاطع الصوتية المعالجة والمقسمة بما لا يتجاوز 25 ثانية لكل مقطع
  final List<Float32List> chunks;

  /// تردد العينات (مثلاً 16000Hz)
  final int sampleRate;

  /// هل التسجيل بأكمله عبارة عن صمت دون نشاط صوتي حقيقي
  final bool isSilent;

  /// عدد العينات الأصلي قبل المعالجة
  final int originalSampleCount;
  final int retainedStartSample;
  final int retainedEndSample;
}

/// معالج الإشارات الصوتية المحلية قبل الاستدلال (Audio Preprocessor)
///
/// يعالج ثلاث مشكلات حرجة في نماذج Whisper دون إنترنت:
/// 1. إزالة الصمت والضوضاء المحيطة (Silence Trimming / VAD):
///    اقتطاع الصمت الأولي والنهائي الذي يتسبب في هلوسة وتكرار نموذج Whisper (مثل «لقد أعرف أن تتعرف…»).
/// 2. تطبيع سعة الصوت (Peak & RMS Normalization):
///    رفع مستوى صوت الكلام المنخفض الصادر عن ميكروفونات الهواتف ليصل لمدى ديناميكي مثالي (~0.90).
/// 3. تقسيم المقاطع الطويلة بأمان (Safe Slicing / Chunking):
///    تفتيت التسجيلات التي تتجاوز 25 ثانية إلى مقاطع متسلسلة عند نقاط الهدوء الطبيعي،
///    مما يمنع تحذير Sherpa-ONNX ويضمن عدم فقدان أي ثانية من كلام المستخدم.
/// 4. تصفية التكرارات الناتجة عن الهلوسة (Repetition Deduplication Filter):
///    كشف وحذف العبارات المكررة المتتالية الناتجة عن عجز فك التشفير.
class AudioPreprocessor {
  const AudioPreprocessor();

  /// أقصى طول للمقطع الواحد بالثواني (أقل من نافذة Whisper البالغة 30 ثانية)
  static const int maxChunkDurationSeconds = 25;

  /// عتبة كشف الصوت البشري (Energy Threshold)
  static const double silenceThreshold = 0.012;

  /// معالجة وتجهيز العينات الصوتية
  ProcessedAudioChunks process(Float32List samples, {required int sampleRate}) {
    if (samples.isEmpty) {
      return ProcessedAudioChunks(
        chunks: const [],
        sampleRate: sampleRate,
        isSilent: true,
        originalSampleCount: 0,
      );
    }

    // 1. فحص الطاقة القصوى للتأكد من وجود صوت
    double peak = 0.0;
    for (int i = 0; i < samples.length; i++) {
      final abs = samples[i].abs();
      if (abs > peak) peak = abs;
    }

    if (peak < 0.005) {
      // الصوت صامت تماماً دون أي مدخلات
      return ProcessedAudioChunks(
        chunks: const [],
        sampleRate: sampleRate,
        isSilent: true,
        originalSampleCount: samples.length,
      );
    }

    // 2. اقتطاع الصمت في البداية والنهاية (Silence Trimming)
    final (trimmed, trimStart, trimEnd) = _trimSilence(
      samples,
      sampleRate: sampleRate,
    );
    if (trimmed.isEmpty) {
      return ProcessedAudioChunks(
        chunks: const [],
        sampleRate: sampleRate,
        isSilent: true,
        originalSampleCount: samples.length,
      );
    }

    // 3. تطبيع السعة (Peak Normalization)
    final normalized = _normalizePeak(trimmed);

    // 4. تقسيم المقطع إلى أجزاء آمنة إذا تجاوز 25 ثانية (Safe Chunking)
    final maxSamplesPerChunk = maxChunkDurationSeconds * sampleRate;
    if (normalized.length <= maxSamplesPerChunk) {
      return ProcessedAudioChunks(
        chunks: [normalized],
        sampleRate: sampleRate,
        isSilent: false,
        originalSampleCount: samples.length,
        retainedStartSample: trimStart,
        retainedEndSample: trimEnd,
      );
    }

    final chunks = _splitIntoSafeChunks(
      normalized,
      sampleRate: sampleRate,
      maxSamplesPerChunk: maxSamplesPerChunk,
    );

    return ProcessedAudioChunks(
      chunks: chunks,
      sampleRate: sampleRate,
      isSilent: false,
      originalSampleCount: samples.length,
      retainedStartSample: trimStart,
      retainedEndSample: trimEnd,
    );
  }

  /// قص الصمت الأولي والنهائي مع الاحتفاظ بهامش أمان (Padding) يمنع قطع الحروف
  (Float32List, int, int) _trimSilence(
    Float32List samples, {
    required int sampleRate,
  }) {
    final frameSize = (sampleRate * 0.02)
        .round(); // 20ms frame = 320 samples at 16kHz
    if (samples.length < frameSize * 2) {
      return (samples, 0, samples.length);
    }

    int startIndex = 0;
    int endIndex = samples.length;

    // البحث عن نقطة بداية الكلام
    for (int i = 0; i < samples.length - frameSize; i += frameSize) {
      double frameRms = 0.0;
      for (int j = 0; j < frameSize; j++) {
        final val = samples[i + j];
        frameRms += val * val;
      }
      frameRms = math.sqrt(frameRms / frameSize);

      if (frameRms >= silenceThreshold) {
        // هامش أمان قبل الكلام بمقدار 160ms (2560 عينة)
        startIndex = math.max(0, i - (sampleRate * 0.16).round());
        break;
      }
    }

    // البحث عن نقطة نهاية الكلام من الخلف
    for (int i = samples.length - frameSize; i >= frameSize; i -= frameSize) {
      double frameRms = 0.0;
      for (int j = 0; j < frameSize; j++) {
        final val = samples[i + j];
        frameRms += val * val;
      }
      frameRms = math.sqrt(frameRms / frameSize);

      if (frameRms >= silenceThreshold) {
        // هامش أمان بعد الكلام بمقدار 200ms
        endIndex = math.min(
          samples.length,
          i + frameSize + (sampleRate * 0.20).round(),
        );
        break;
      }
    }

    if (startIndex >= endIndex) {
      return (Float32List(0), startIndex, endIndex);
    }

    final trimmedLength = endIndex - startIndex;
    final result = Float32List(trimmedLength);
    for (int i = 0; i < trimmedLength; i++) {
      result[i] = samples[startIndex + i];
    }
    return (result, startIndex, endIndex);
  }

  /// رفع سعة الصوت لتصل إلى قمة 0.90 دون تشويه
  Float32List _normalizePeak(Float32List samples) {
    double peak = 0.0;
    for (int i = 0; i < samples.length; i++) {
      final abs = samples[i].abs();
      if (abs > peak) peak = abs;
    }

    if (peak <= 0.0001) return samples;

    // معامل تكبير لا يتجاوز 10 أضعاف لمنع تضخيم الضوضاء الخفية
    final gain = math.min(10.0, 0.90 / peak);

    final normalized = Float32List(samples.length);
    for (int i = 0; i < samples.length; i++) {
      normalized[i] = (samples[i] * gain).clamp(-1.0, 1.0);
    }
    return normalized;
  }

  /// تقسيم الصوت الطويل عند نقاط الهدوء الطبيعي
  List<Float32List> _splitIntoSafeChunks(
    Float32List samples, {
    required int sampleRate,
    required int maxSamplesPerChunk,
  }) {
    final chunks = <Float32List>[];
    int currentStart = 0;

    while (currentStart < samples.length) {
      final remaining = samples.length - currentStart;
      if (remaining <= maxSamplesPerChunk) {
        final lastChunk = Float32List(remaining);
        for (int i = 0; i < remaining; i++) {
          lastChunk[i] = samples[currentStart + i];
        }
        chunks.add(lastChunk);
        break;
      }

      // البحث عن نقطة الهدوء الأدنى بين 18 ثانية و 24 ثانية
      final searchStart = currentStart + (sampleRate * 18);
      final searchEnd = currentStart + (sampleRate * 24);
      final boundedEnd = math.min(searchEnd, samples.length - (sampleRate * 2));

      int bestSplitPoint = currentStart + maxSamplesPerChunk;
      double minEnergy = double.infinity;
      final step = (sampleRate * 0.1).round(); // 100ms step

      for (int p = searchStart; p < boundedEnd; p += step) {
        // حساب الطاقة في نافذة 100ms
        double localEnergy = 0.0;
        final checkLen = math.min(step, samples.length - p);
        for (int k = 0; k < checkLen; k++) {
          final val = samples[p + k];
          localEnergy += val * val;
        }
        if (localEnergy < minEnergy) {
          minEnergy = localEnergy;
          bestSplitPoint = p + (step ~/ 2);
        }
      }

      final chunkLength = bestSplitPoint - currentStart;
      final chunk = Float32List(chunkLength);
      for (int i = 0; i < chunkLength; i++) {
        chunk[i] = samples[currentStart + i];
      }
      chunks.add(chunk);

      currentStart = bestSplitPoint;
    }

    return chunks;
  }

  /// تنقية النص المفرغ من الهلوسات والتكرارات المتتالية باستخدام تقسيم الكلمات
  ///
  /// تحل مشكلة التكرار اللانهائي في Whisper مثل:
  /// «لقد أعرف أن تتعرف أن تتعرف أن تتعرف» -> «لقد أعرف أن تتعرف»
  static String deduplicateRepetitivePhrases(String rawText) {
    var text = rawText.trim();
    if (text.isEmpty) return text;

    final words = text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length <= 2) return text;

    final resultWords = <String>[];
    int i = 0;

    while (i < words.length) {
      bool matchedRepeat = false;

      // فحص أصغر وحدة تكرار أولاً (n من 1 إلى 5 تصاعدياً)
      final maxN = math.min(5, (words.length - i) ~/ 2);
      for (int n = 1; n <= maxN; n++) {
        final phrase = words.sublist(i, i + n);
        int repeatCount = 1;

        while (i + (repeatCount + 1) * n <= words.length) {
          final nextPhrase = words.sublist(
            i + repeatCount * n,
            i + (repeatCount + 1) * n,
          );
          if (_areWordListsEqual(phrase, nextPhrase)) {
            repeatCount++;
          } else {
            break;
          }
        }

        // إذا تكررت العبارة مرتين أو أكثر
        if (repeatCount >= 2) {
          resultWords.addAll(phrase);
          i += repeatCount * n;
          matchedRepeat = true;
          break;
        }
      }

      if (!matchedRepeat) {
        resultWords.add(words[i]);
        i++;
      }
    }

    return resultWords.join(' ');
  }

  static bool _areWordListsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int k = 0; k < a.length; k++) {
      if (a[k] != b[k]) return false;
    }
    return true;
  }
}
