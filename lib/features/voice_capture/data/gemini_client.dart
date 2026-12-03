import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// أخطاء عميل Gemini المصنّفة لعرض رسالة عربية مفهومة واتخاذ قرار الرجوع.
sealed class AiFailure implements Exception {
  const AiFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiMissingKey extends AiFailure {
  const AiMissingKey() : super('لم يُضبط مفتاح الذكاء الاصطناعي بعد.');
}

class AiInvalidKey extends AiFailure {
  const AiInvalidKey() : super('مفتاح Gemini غير صالح. تحقق منه في الإعدادات.');
}

class AiRateLimited extends AiFailure {
  const AiRateLimited()
      : super('تم بلوغ حد الاستخدام المجاني مؤقتاً. حاول بعد دقيقة.');
}

class AiRegionUnsupported extends AiFailure {
  const AiRegionUnsupported()
      : super('خدمة Gemini غير متاحة من منطقتك حالياً.');
}

class AiNetworkFailure extends AiFailure {
  const AiNetworkFailure()
      : super('تعذر الاتصال بالإنترنت. حُفظ التسجيل لإعادة المحاولة.');
}

class AiBadResponse extends AiFailure {
  const AiBadResponse([super.message = 'رد غير مفهوم من الذكاء الاصطناعي.']);
}

/// جزء من محتوى الطلب: نص أو صوت مضمّن.
sealed class AiPart {
  const AiPart();
  Map<String, Object?> toJson();
}

class AiTextPart extends AiPart {
  const AiTextPart(this.text);
  final String text;
  @override
  Map<String, Object?> toJson() => {'text': text};
}

class AiAudioPart extends AiPart {
  const AiAudioPart({required this.bytes, required this.mimeType});
  final List<int> bytes;
  final String mimeType;
  @override
  Map<String, Object?> toJson() => {
        'inline_data': {'mime_type': mimeType, 'data': base64Encode(bytes)},
      };
}

/// عميل REST خفيف لواجهة Gemini (AI Studio) بمخرجات JSON منظمة.
///
/// - يجرب النموذج المختار ثم نماذج احتياطية مجانية عند عدم توفره.
/// - لا يرسل أي بيانات سوى ما يُمرَّر له (الصوت/النص + أسماء التصنيفات والحسابات).
class GeminiClient {
  GeminiClient({http.Client? httpClient, this.timeout = const Duration(seconds: 45)})
      : _http = httpClient ?? http.Client();

  final http.Client _http;
  final Duration timeout;

  static const String _base =
      'https://generativelanguage.googleapis.com/v1beta/models';

  /// نماذج احتياطية مجانية تدعم الصوت (بالترتيب).
  static const List<String> fallbackModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-2.5-flash-lite',
  ];

  Future<Map<String, dynamic>> generateJson({
    required String apiKey,
    required String model,
    required String systemInstruction,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
  }) async {
    if (apiKey.trim().isEmpty) throw const AiMissingKey();
    final models = <String>[
      model.trim(),
      ...fallbackModels.where((m) => m != model.trim()),
    ];
    AiFailure? last;
    for (final m in models) {
      try {
        return await _call(
          apiKey: apiKey.trim(),
          model: m,
          systemInstruction: systemInstruction,
          parts: parts,
          schema: schema,
        );
      } on _ModelUnavailable {
        last = const AiBadResponse('النموذج المختار غير متاح.');
        continue;
      }
    }
    throw last ?? const AiBadResponse();
  }

  Future<Map<String, dynamic>> _call({
    required String apiKey,
    required String model,
    required String systemInstruction,
    required List<AiPart> parts,
    required Map<String, Object?> schema,
    bool legacySchemaField = false,
  }) async {
    final body = {
      'system_instruction': {
        'parts': [
          {'text': systemInstruction},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [for (final p in parts) p.toJson()],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
        if (legacySchemaField)
          'responseSchema': _toOpenApiSchema(schema)
        else
          'responseJsonSchema': schema,
      },
    };

    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$_base/$model:generateContent'),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiNetworkFailure();
    } on SocketException {
      throw const AiNetworkFailure();
    } on http.ClientException {
      throw const AiNetworkFailure();
    } on HandshakeException {
      throw const AiNetworkFailure();
    }

    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode != 200) {
      final lower = text.toLowerCase();
      if (response.statusCode == 404 ||
          (lower.contains('model') && lower.contains('not found'))) {
        throw const _ModelUnavailable();
      }
      if (response.statusCode == 429) throw const AiRateLimited();
      if (lower.contains('location is not supported') ||
          lower.contains('user location')) {
        throw const AiRegionUnsupported();
      }
      if (lower.contains('api key not valid') ||
          lower.contains('api_key_invalid') ||
          response.statusCode == 401 ||
          response.statusCode == 403) {
        throw const AiInvalidKey();
      }
      if (!legacySchemaField &&
          response.statusCode == 400 &&
          lower.contains('responsejsonschema')) {
        return _call(
          apiKey: apiKey,
          model: model,
          systemInstruction: systemInstruction,
          parts: parts,
          schema: schema,
          legacySchemaField: true,
        );
      }
      if (response.statusCode >= 500) throw const AiNetworkFailure();
      throw AiBadResponse('خطأ ${response.statusCode} من خدمة Gemini.');
    }

    try {
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List?;
      final content = candidates?.isNotEmpty == true
          ? (candidates!.first as Map)['content'] as Map?
          : null;
      final outParts = content?['parts'] as List?;
      final out = outParts
              ?.map((p) => (p as Map)['text'])
              .whereType<String>()
              .join() ??
          '';
      return extractJsonObject(out);
    } catch (e) {
      if (e is AiFailure) rethrow;
      throw const AiBadResponse();
    }
  }

  /// يستخرج أول كائن JSON من نص قد يحتوي أسوار ```json.
  static Map<String, dynamic> extractJsonObject(String raw) {
    var s = raw.trim();
    if (s.startsWith('```')) {
      s = s.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
      s = s.replaceFirst(RegExp(r'```\s*$'), '');
    }
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start < 0 || end <= start) throw const AiBadResponse();
    final obj = jsonDecode(s.substring(start, end + 1));
    if (obj is! Map<String, dynamic>) throw const AiBadResponse();
    return obj;
  }

  /// تحويل JSON Schema إلى صيغة OpenAPI القديمة (أنواع بأحرف كبيرة).
  static Object? _toOpenApiSchema(Object? node) {
    if (node is Map) {
      final out = <String, Object?>{};
      node.forEach((k, v) {
        if (k == 'type' && v is String) {
          out['type'] = v.toUpperCase();
        } else if (k == 'type' && v is List) {
          final types = v.whereType<String>().where((t) => t != 'null');
          out['type'] = types.first.toUpperCase();
          out['nullable'] = true;
        } else if (k == 'additionalProperties') {
          // غير مدعوم في الصيغة القديمة.
        } else {
          out[k as String] = _toOpenApiSchema(v);
        }
      });
      return out;
    }
    if (node is List) return node.map(_toOpenApiSchema).toList();
    return node;
  }

  void close() => _http.close();
}

class _ModelUnavailable implements Exception {
  const _ModelUnavailable();
}
