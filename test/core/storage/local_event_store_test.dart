import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/storage/event_envelope.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/core/storage/storage_version.dart';

void main() {
  late Directory tempDir;
  late LocalEventStore eventStore;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('masroofi_event_store_test_');
    eventStore = LocalEventStore(tempDir);
    await eventStore.init();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('LocalEventStore — سجل الأحداث Append-Only والتحقق الرياضي', () {
    test('المتجر الفارغ يعيد قائمة فارغة', () async {
      final events = await eventStore.readAll();
      expect(events, isEmpty);
      expect(eventStore.count, equals(0));
    });

    test('تسجيل حدث صالح والتحقق من الحقول والـ Checksum', () async {
      final event = await eventStore.append(
        eventType: 'test.init',
        payload: {'amount': 1000, 'label': 'رصيد تجريبي'},
      );

      expect(event.sequence, equals(1));
      expect(event.eventType, equals('test.init'));
      expect(event.verifyChecksum(), isTrue);

      final storedEvents = await eventStore.readAll();
      expect(storedEvents.length, equals(1));
      expect(storedEvents.first.eventId, equals(event.eventId));
      expect(storedEvents.first.verifyChecksum(), isTrue);
    });

    test('تسجيل أحداث متعددة بتسلسل دقيق وتزايدي', () async {
      await eventStore.append(eventType: 'ev.one', payload: {'n': 1});
      await eventStore.append(eventType: 'ev.two', payload: {'n': 2});
      await eventStore.append(eventType: 'ev.three', payload: {'n': 3});

      final all = await eventStore.readAll();
      expect(all.length, equals(3));
      expect(all[0].sequence, equals(1));
      expect(all[1].sequence, equals(2));
      expect(all[2].sequence, equals(3));
      expect(eventStore.count, equals(3));
    });

    test('منع التكرار باستخدام IdempotencyKey دون كتابة مكررة', () async {
      const idempotencyKey = 'unique-key-123';

      final first = await eventStore.append(
        eventType: 'payment.created',
        payload: {'total': 500},
        idempotencyKey: idempotencyKey,
      );

      final second = await eventStore.append(
        eventType: 'payment.created',
        payload: {'total': 500},
        idempotencyKey: idempotencyKey,
      );

      expect(first.eventId, equals(second.eventId));
      expect(first.sequence, equals(second.sequence));

      final all = await eventStore.readAll();
      expect(all.length, equals(1));
    });

    test('استدعاء append مباشرة على متجر جديد دون init لا يسبب Deadlock', () async {
      final uninitializedDir =
          await Directory.systemTemp.createTemp('masroofi_no_init_test_');
      try {
        final freshStore = LocalEventStore(uninitializedDir);
        // استدعاء مباشر دون init مسبق
        final event = await freshStore
            .append(
              eventType: 'auto.init',
              payload: {'direct': true},
            )
            .timeout(const Duration(seconds: 5));

        expect(event.sequence, equals(1));
        expect(event.eventType, equals('auto.init'));
        expect(freshStore.count, equals(1));
      } finally {
        if (await uninitializedDir.exists()) {
          await uninitializedDir.delete(recursive: true);
        }
      }
    });

    test('التعامل الآمن مع السطر الأخير غير المكتمل: reopen -> recover -> append -> replay', () async {
      // 1. كتابة حدثين صحيحين
      await eventStore.append(eventType: 'valid.1', payload: {'step': 1});
      await eventStore.append(eventType: 'valid.2', payload: {'step': 2});

      // 2. إلحاق سطر أخير غير مكتمل يدوياً بنهاية الملف (محاكاة انقطاع مفاجئ)
      final segmentFile = File('${tempDir.path}/segment-000001.jsonl');
      await segmentFile.writeAsString('{"schemaVersion": 1, "eventId": "incomplete', mode: FileMode.append);

      // 3. إنشاء متجر جديد وإعادة القراءة والتسجيل اللاحق (reopen -> recover -> append)
      final newStore = LocalEventStore(tempDir);
      await newStore.init();

      final eventsBefore = await newStore.readAll();
      expect(eventsBefore.length, equals(2));

      // 4. كتابة حدث ثالث بعد التعافي، والتحقق من عدم تداخله مع السطر التالف
      final event3 = await newStore.append(eventType: 'valid.3', payload: {'step': 3});
      expect(event3.sequence, equals(3));

      // 5. متجر جديد يتحقق من صحة التسلسل والـ Checksum للأحداث الثلاثة (replay)
      final thirdStore = LocalEventStore(tempDir);
      await thirdStore.init();
      final allEvents = await thirdStore.readAll();
      expect(allEvents.length, equals(3));
      expect(allEvents[0].eventType, equals('valid.1'));
      expect(allEvents[1].eventType, equals('valid.2'));
      expect(allEvents[2].eventType, equals('valid.3'));
      expect(allEvents[2].sequence, equals(3));
      expect(allEvents[2].verifyChecksum(), isTrue);
    });

    test('eventStream يبث الأحداث فور تسجيلها بنجاح', () async {
      final emitted = <EventEnvelope>[];
      final subscription = eventStore.eventStream.listen(emitted.add);

      await eventStore.append(eventType: 'stream.event.1', payload: {'val': 10});
      await eventStore.append(eventType: 'stream.event.2', payload: {'val': 20});

      await Future<void>.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();

      expect(emitted.length, equals(2));
      expect(emitted[0].eventType, equals('stream.event.1'));
      expect(emitted[1].eventType, equals('stream.event.2'));
    });

    test('كشف تلف Checksum في منتصف السجل ورمي CorruptDataFailure', () async {
      await eventStore.append(eventType: 'ev.1', payload: {'step': 1});
      await eventStore.append(eventType: 'ev.2', payload: {'step': 2});

      // تعديل payload السجل الأول في الملف دون تحديث Checksum
      final segmentFile = File('${tempDir.path}/segment-000001.jsonl');
      final lines = await segmentFile.readAsLines();
      final map = jsonDecode(lines[0]) as Map<String, dynamic>;
      map['payload'] = {'hacked': true}; // تلاعب بالمحتوى
      lines[0] = jsonEncode(map);
      await segmentFile.writeAsString('${lines.join('\n')}\n');

      final verifyStore = LocalEventStore(tempDir);
      expect(
        () => verifyStore.init(),
        throwsA(isA<CorruptDataFailure>()),
      );
    });

    test('رفض إصدار مخطط مستقبلي غير مدعوم ورمي UnsupportedSchemaVersionFailure', () async {
      final invalidEvent = EventEnvelope.create(
        schemaVersion: StorageVersion.currentEventStoreSchemaVersion + 1, // إصدار أحدث
        eventId: 'futuristic-id',
        sequence: 1,
        eventType: 'future.event',
        occurredAtUtc: DateTime.now().toUtc(),
        payload: {},
      );

      final segmentFile = File('${tempDir.path}/segment-000001.jsonl');
      await segmentFile.writeAsString('${invalidEvent.toNdJsonLine()}\n');

      final newStore = LocalEventStore(tempDir);
      expect(
        () => newStore.init(),
        throwsA(isA<UnsupportedSchemaVersionFailure>()),
      );
    });

    test('50 عملية append متزامنة تنتج تسلسلاً صحيحاً غير منقطع', () async {
      final futures = <Future<EventEnvelope>>[];
      for (var i = 1; i <= 50; i++) {
        futures.add(
          eventStore.append(
            eventType: 'concurrent.item',
            payload: {'index': i},
          ),
        );
      }

      await Future.wait(futures);

      final all = await eventStore.readAll();
      expect(all.length, equals(50));
      for (var i = 0; i < 50; i++) {
        expect(all[i].sequence, equals(i + 1));
        expect(all[i].verifyChecksum(), isTrue);
      }
    });

    test('التعامل الآمن مع السطر الأخير غير المكتمل عند وجود أسطر فارغة بنهاية الملف دون حذف الأحداث السابقة', () async {
      await eventStore.append(eventType: 'prior.1', payload: {'k': 1});
      await eventStore.append(eventType: 'prior.2', payload: {'k': 2});

      final segmentFile = File('${tempDir.path}/segment-000001.jsonl');
      // إضافة سطر مبتور متبوعاً بسطر فارغ
      await segmentFile.writeAsString('{"schemaVersion":1,"eventId":"broken\n\n', mode: FileMode.append);

      final recoveryStore = LocalEventStore(tempDir);
      await recoveryStore.init();

      final events = await recoveryStore.readAll();
      expect(events.length, equals(2));
      expect(events[0].eventType, equals('prior.1'));
      expect(events[1].eventType, equals('prior.2'));

      // يمكن إضافة أحداث جديدة بعد التعافي بسلاسة
      final newEvent = await recoveryStore.append(eventType: 'prior.3', payload: {'k': 3});
      expect(newEvent.sequence, equals(3));
      expect(newEvent.verifyChecksum(), isTrue);
    });
  });
}
