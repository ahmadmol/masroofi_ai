import 'dart:convert';
import 'package:crypto/crypto.dart';

/// غلاف الحدث المالي / التشغيلي في دفتر الأحداث المحلي (Local Event Store).
class EventEnvelope {
  const EventEnvelope({
    required this.schemaVersion,
    required this.eventId,
    required this.sequence,
    required this.eventType,
    required this.occurredAtUtc,
    this.idempotencyKey,
    required this.payload,
    required this.checksum,
  });

  /// إنشاء حدث جديد مع حساب Checksum تلقائياً
  factory EventEnvelope.create({
    required int schemaVersion,
    required String eventId,
    required int sequence,
    required String eventType,
    required DateTime occurredAtUtc,
    String? idempotencyKey,
    required Map<String, dynamic> payload,
  }) {
    final utcTime = occurredAtUtc.toUtc();
    final checksum = computeChecksum(
      schemaVersion: schemaVersion,
      eventId: eventId,
      sequence: sequence,
      eventType: eventType,
      occurredAtUtc: utcTime,
      idempotencyKey: idempotencyKey,
      payload: payload,
    );

    return EventEnvelope(
      schemaVersion: schemaVersion,
      eventId: eventId,
      sequence: sequence,
      eventType: eventType,
      occurredAtUtc: utcTime,
      idempotencyKey: idempotencyKey,
      payload: payload,
      checksum: checksum,
    );
  }

  final int schemaVersion;
  final String eventId;
  final int sequence;
  final String eventType;
  final DateTime occurredAtUtc;
  final String? idempotencyKey;
  final Map<String, dynamic> payload;
  final String checksum;

  /// حساب Checksum الرياضي المستقر للحدث عبر SHA-256
  static String computeChecksum({
    required int schemaVersion,
    required String eventId,
    required int sequence,
    required String eventType,
    required DateTime occurredAtUtc,
    required String? idempotencyKey,
    required Map<String, dynamic> payload,
  }) {
    // تمثيل قياسي مستقر
    final payloadJson = jsonEncode(_canonicalize(payload));
    final canonicalString =
        '$schemaVersion|$eventId|$sequence|$eventType|${occurredAtUtc.toIso8601String()}|${idempotencyKey ?? ''}|$payloadJson';
    final bytes = utf8.encode(canonicalString);
    return sha256.convert(bytes).toString();
  }

  /// ترتيب المفاتيح في Map لضمان تطابق التمثيل القياسي
  static dynamic _canonicalize(dynamic value) {
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
      final result = <String, dynamic>{};
      for (final key in sortedKeys) {
        result[key] = _canonicalize(value[key]);
      }
      return result;
    } else if (value is List) {
      return value.map(_canonicalize).toList();
    }
    return value;
  }

  /// التحقق من صحة Checksum
  bool verifyChecksum() {
    final expected = computeChecksum(
      schemaVersion: schemaVersion,
      eventId: eventId,
      sequence: sequence,
      eventType: eventType,
      occurredAtUtc: occurredAtUtc.toUtc(),
      idempotencyKey: idempotencyKey,
      payload: payload,
    );
    return checksum == expected;
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'eventId': eventId,
        'sequence': sequence,
        'eventType': eventType,
        'occurredAtUtc': occurredAtUtc.toUtc().toIso8601String(),
        'idempotencyKey': idempotencyKey,
        'payload': payload,
        'checksum': checksum,
      };

  factory EventEnvelope.fromJson(Map<String, dynamic> json) {
    return EventEnvelope(
      schemaVersion: json['schemaVersion'] as int,
      eventId: json['eventId'] as String,
      sequence: json['sequence'] as int,
      eventType: json['eventType'] as String,
      occurredAtUtc: DateTime.parse(json['occurredAtUtc'] as String).toUtc(),
      idempotencyKey: json['idempotencyKey'] as String?,
      payload: Map<String, dynamic>.from(json['payload'] as Map),
      checksum: json['checksum'] as String,
    );
  }

  String toNdJsonLine() {
    return jsonEncode(toJson());
  }
}
