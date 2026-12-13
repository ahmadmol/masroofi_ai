import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import 'event_envelope.dart';
import 'storage_failure.dart';
import 'storage_version.dart';

typedef LedgerChange = ({EventEnvelope? event, bool replaced});

/// متجر الأحداث المحلي الدائم (Local Event Store) بصيغة JSON Lines غير القابلة للتعديل (Append-Only).
///
/// لا يستخدم أي قاعدة بيانات خارجية. كل حدث يُحفظ كسطر مع Checksum وSequence متصل.
class LocalEventStore {
  LocalEventStore(this.storageDir, {this.supportedEventTypes});

  final Directory storageDir;
  final Set<String>? supportedEventTypes;
  static const _uuid = Uuid();

  File get _currentSegmentFile =>
      File('${storageDir.path}/segment-000001.jsonl');

  Future<void>? _lastOperation;
  final Map<String, EventEnvelope> _idempotencyIndex = {};
  int _lastSequence = 0;
  bool _isInitialized = false;
  final StreamController<LedgerChange> _changes =
      StreamController<LedgerChange>.broadcast();

  Stream<LedgerChange> get changes => _changes.stream;

  /// بث حي لجميع الأحداث المسجلة حديثاً (لتحديث الـ Projections تفاعلياً)
  Stream<EventEnvelope> get eventStream => changes
      .where((change) => change.event != null)
      .map((change) => change.event!);

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final previous = _lastOperation;
    final completer = Completer<void>();
    _lastOperation = completer.future;

    return Future<void>(() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
    }).then((_) => action()).whenComplete(() {
      completer.complete();
    });
  }

  /// تهيئة المتجر وقراءة الأحداث الحالية للتحقق من سلامتها
  Future<void> init() async {
    await _synchronized(() async {
      await _initInternal();
    });
  }

  Future<void> _initInternal() async {
    if (_isInitialized) return;
    if (!await storageDir.exists()) {
      await storageDir.create(recursive: true);
    }

    final file = _currentSegmentFile;
    final bakFile = File('${file.path}.bak');
    final tmpFile = File('${file.path}.restore_tmp');

    // Recover the missing target left by older restore code. Preserve any
    // existing segment for inspection when it fails verification.
    if (!await file.exists() && await bakFile.exists()) {
      await _loadAndVerifyEvents(source: bakFile);
      await bakFile.copy(tmpFile.path);
      await _flushFile(tmpFile);
      await tmpFile.rename(file.path);
    }

    await _loadAndVerifyEvents();

    // Only clean up an interrupted restore after finding a readable ledger.
    if (await tmpFile.exists()) {
      try {
        await tmpFile.delete();
      } on FileSystemException {
        // A later startup can retry cleanup.
      }
    }
    _isInitialized = true;
  }

  /// قراءة جميع الأحداث والتحقق من Checksum والتسلسل
  Future<List<EventEnvelope>> _loadAndVerifyEvents({File? source}) async {
    _idempotencyIndex.clear();
    _lastSequence = 0;

    final file = source ?? _currentSegmentFile;
    if (!await file.exists()) {
      return [];
    }

    final events = <EventEnvelope>[];
    final bytes = await file.readAsBytes();
    const newline = 0x0a;
    var contentEnd = bytes.length;
    while (contentEnd > 0 &&
        const [0x20, 0x09, 0x0d, newline].contains(bytes[contentEnd - 1])) {
      contentEnd--;
    }

    var lineNumber = 0;
    for (var start = 0; start < contentEnd;) {
      final nextNewline = bytes.indexOf(newline, start);
      final end = nextNewline < 0 ? bytes.length : nextNewline;
      final offset = start;
      start = end + 1;
      lineNumber++;
      late final EventEnvelope event;
      try {
        final line = utf8.decoder.convert(bytes, offset, end).trim();
        if (line.isEmpty) continue;
        event = EventEnvelope.fromJson(
          jsonDecode(line) as Map<String, dynamic>,
        );
      } catch (_) {
        if (source == null && end >= contentEnd) {
          final segment = await file.open(mode: FileMode.append);
          try {
            await segment.truncate(offset);
            await segment.flush();
          } finally {
            await segment.close();
          }
          return events;
        }
        throw CorruptDataFailure(
          file.path,
          cause: 'Invalid event line $lineNumber',
        );
      }

      if (event.schemaVersion > StorageVersion.currentEventStoreSchemaVersion) {
        throw UnsupportedSchemaVersionFailure(
          storedVersion: event.schemaVersion,
          supportedVersion: StorageVersion.currentEventStoreSchemaVersion,
        );
      }
      if (!event.verifyChecksum()) {
        throw CorruptDataFailure(
          file.path,
          cause: 'Invalid checksum on line $lineNumber',
        );
      }
      if (supportedEventTypes?.contains(event.eventType) == false) {
        throw const RequiresNewerAppVersionFailure();
      }

      // التحقق من تسلسل الأرقام (Sequence Gaps)
      final expectedSequence = _lastSequence + 1;
      if (event.sequence != expectedSequence) {
        throw CorruptDataFailure(
          file.path,
          cause: 'Expected sequence $expectedSequence, found ${event.sequence}',
        );
      }

      _lastSequence = event.sequence;
      events.add(event);

      if (event.idempotencyKey != null) {
        _idempotencyIndex[event.idempotencyKey!] = event;
      }
    }

    // A complete, checksummed event can survive a write without its final LF.
    if (source == null && bytes.isNotEmpty && bytes.last != newline) {
      await file.writeAsString('\n', mode: FileMode.append, flush: true);
    }

    return events;
  }

  /// تسجيل حدث جديد في الدفتر
  ///
  /// إذا تم تقديم [idempotencyKey] وكان قد سُجل مسبقاً، يعاد الحدث المسجل دون تكرار.
  Future<EventEnvelope> append({
    required String eventType,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
    DateTime? occurredAtUtc,
    int? schemaVersion,
    void Function(List<EventEnvelope> events)? validate,
  }) async {
    return _synchronized(() async {
      if (!_isInitialized) {
        await _initInternal();
      }

      // التحقق من مفتاح التكرار Idempotency
      if (idempotencyKey != null &&
          _idempotencyIndex.containsKey(idempotencyKey)) {
        return _idempotencyIndex[idempotencyKey]!;
      }

      if (supportedEventTypes?.contains(eventType) == false) {
        throw const RequiresNewerAppVersionFailure();
      }

      if (validate != null) validate(await _readCurrentEvents());

      final nextSequence = _lastSequence + 1;
      final eventId = _uuid.v4();
      final event = EventEnvelope.create(
        schemaVersion:
            schemaVersion ?? StorageVersion.currentEventStoreSchemaVersion,
        eventId: eventId,
        sequence: nextSequence,
        eventType: eventType,
        occurredAtUtc: occurredAtUtc ?? DateTime.now().toUtc(),
        idempotencyKey: idempotencyKey,
        payload: payload,
      );

      try {
        await _currentSegmentFile.writeAsString(
          '${event.toNdJsonLine()}\n',
          mode: FileMode.append,
          flush: true,
        );
      } on FileSystemException {
        // A failed write may have committed the entire line or only its prefix.
        _isInitialized = false;
        _changes.add((event: null, replaced: true));
        rethrow;
      }

      _lastSequence = nextSequence;
      if (idempotencyKey != null) {
        _idempotencyIndex[idempotencyKey] = event;
      }

      _changes.add((event: event, replaced: false));

      return event;
    });
  }

  /// A worker must never run segment recovery or truncate a concurrent write.
  Future<List<EventEnvelope>> readOnlySnapshot() async {
    final file = _currentSegmentFile;
    if (!await file.exists() && await File('${file.path}.bak').exists()) {
      throw const StorageFailure('تعذّر نسخ السجل قبل استرداده محلياً');
    }
    final reader = LocalEventStore(
      storageDir,
      supportedEventTypes: supportedEventTypes,
    );
    try {
      return await reader._loadAndVerifyEvents(source: file);
    } finally {
      await reader.dispose();
    }
  }

  /// قراءة واسترجاع جميع الأحداث بالترتيب
  Future<List<EventEnvelope>> readAll() async {
    return _synchronized(() async {
      if (!_isInitialized) {
        await _initInternal();
      }
      return _readCurrentEvents();
    });
  }

  Future<List<EventEnvelope>> _readCurrentEvents() async {
    try {
      return await _loadAndVerifyEvents();
    } catch (_) {
      _isInitialized = false;
      rethrow;
    }
  }

  /// استبدال جميع الأحداث بأحداث جديدة والتحقق الصارم من صحتها (لأغراض الاستعادة الذرية)
  Future<void> replaceAllEvents(
    List<EventEnvelope> newEvents, {
    bool recoverCorruptSegment = false,
    List<EventEnvelope>? expectedCurrent,
  }) async {
    return _synchronized(() async {
      if (!_isInitialized) {
        try {
          await _initInternal();
        } on CorruptDataFailure {
          if (!recoverCorruptSegment) rethrow;
        }
      }

      if (expectedCurrent != null) {
        final current = await _readCurrentEvents();
        if (current.length != expectedCurrent.length ||
            current.asMap().entries.any(
              (entry) =>
                  entry.value.checksum != expectedCurrent[entry.key].checksum,
            )) {
          throw const StorageFailure(
            'تغير السجل أثناء الاستعادة. أعد المحاولة.',
          );
        }
      }

      // 1. التحقق الصارم من التسلسل والـ Checksum وSchema Version
      var expectedSeq = 1;
      for (final event in newEvents) {
        if (event.sequence != expectedSeq) {
          throw StorageFailure(
            'فجوة في تسلسل الأحداث المستعادة: المتوقع $expectedSeq ولكن وُجد ${event.sequence}',
          );
        }
        if (event.schemaVersion >
            StorageVersion.currentEventStoreSchemaVersion) {
          throw UnsupportedSchemaVersionFailure(
            storedVersion: event.schemaVersion,
            supportedVersion: StorageVersion.currentEventStoreSchemaVersion,
          );
        }
        if (!event.verifyChecksum()) {
          throw CorruptDataFailure(
            _currentSegmentFile.path,
            cause:
                'التحقق الرياضي (Checksum) فشل للحدث المستعاد ${event.eventId}',
          );
        }
        if (supportedEventTypes?.contains(event.eventType) == false) {
          throw const RequiresNewerAppVersionFailure();
        }
        expectedSeq++;
      }

      // Stage both replacements on the same file system as the active segment.
      final tempFile = File('${_currentSegmentFile.path}.restore_tmp');
      final bakFile = File('${_currentSegmentFile.path}.bak');
      final bakTemp = File('${bakFile.path}.restore_tmp');
      try {
        final sink = tempFile.openWrite();
        try {
          for (final event in newEvents) {
            sink.writeln(event.toNdJsonLine());
          }
        } finally {
          await sink.close();
        }
        await _flushFile(tempFile);
        if (await _currentSegmentFile.exists()) {
          await _currentSegmentFile.copy(bakTemp.path);
          await _flushFile(bakTemp);
          await bakTemp.rename(bakFile.path);
        }
        await tempFile.rename(_currentSegmentFile.path);
      } on FileSystemException catch (error) {
        throw StorageFailure(
          'تعذّر استبدال دفتر الحسابات. بقي الملف السابق محفوظاً.',
          cause: error,
        );
      } finally {
        for (final staging in [tempFile, bakTemp]) {
          try {
            if (await staging.exists()) await staging.delete();
          } on FileSystemException {
            // Staged files are never used as the active ledger.
          }
        }
      }

      _lastSequence = newEvents.length;
      _isInitialized = true;
      _idempotencyIndex
        ..clear()
        ..addEntries(
          newEvents
              .where((event) => event.idempotencyKey != null)
              .map((event) => MapEntry(event.idempotencyKey!, event)),
        );
      _changes.add((event: newEvents.lastOrNull, replaced: true));
    });
  }

  Future<void> _flushFile(File file) async {
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  /// عدد الأحداث المسجلة حالياً
  int get count => _lastSequence;

  /// تحرير الموارد
  Future<void> dispose() async {
    await _changes.close();
  }
}
