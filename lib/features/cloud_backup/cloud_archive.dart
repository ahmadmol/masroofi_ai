import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../core/ledger/ledger_event_types.dart';
import '../../core/ledger/ledger_projection.dart';
import '../../core/security/authenticated_cipher.dart';
import '../../core/storage/app_directories.dart';
import '../../core/storage/event_envelope.dart';
import '../../core/storage/local_event_store.dart';
import '../../core/storage/storage_version.dart';
import '../savings_circles/data/savings_circles_repository.dart';
import '../savings_circles/domain/savings_circle.dart';

class CloudFailure implements Exception {
  const CloudFailure(this.message, {this.retry = false});
  final String message;
  final bool retry;
}

String randomCode(int bytes) {
  final rng = Random.secure();
  return base64Url
      .encode(List.generate(bytes, (_) => rng.nextInt(256)))
      .replaceAll('=', '');
}

const invalidArchive = CloudFailure(
  'مفتاح الاستعادة غير صحيح أو النسخة تالفة أو غير متوافقة.',
);
const maxCloudBytes = 50000000;

/// Explicit allowlist. Device settings, PIN, AI keys, audio and drafts never
/// go through the local full-backup serializer.
class CloudArchive {
  CloudArchive(this.owner, this.events, this.circles);
  final String owner;
  final List<EventEnvelope> events;
  final List<SavingsCircle> circles;
  bool get isEmpty => events.isEmpty && circles.isEmpty;

  Uint8List _encode() => utf8.encode(
    jsonEncode({
      'version': 1,
      'owner': owner,
      'events': events.map((e) => e.toJson()).toList(),
      'circles': circles.map((c) => c.toJson()).toList(),
    }),
  );

  Future<String> fingerprint() =>
      Isolate.run(() => sha256.convert(_encode()).toString());

  Future<Uint8List> seal(String key) => Isolate.run(() {
    _validate();
    return AuthenticatedCipher.encrypt(plaintext: _encode(), password: key);
  });

  static Future<CloudArchive> open(
    Uint8List bytes,
    String owner,
    String key,
  ) => Isolate.run(() {
    try {
      final clear = AuthenticatedCipher.decrypt(package: bytes, password: key);
      final data = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      if (data['version'] != 1 || data['owner'] != owner) throw invalidArchive;
      final result = CloudArchive(
        owner,
        (data['events'] as List).map((e) => EventEnvelope.fromJson(e)).toList(),
        (data['circles'] as List)
            .map((e) => SavingsCircle.fromJson(e))
            .toList(),
      );
      result._validate();
      return result;
    } catch (_) {
      throw invalidArchive;
    }
  });

  int transactions = 0;
  int accounts = 0;

  void _validate() {
    var sequence = 1;
    for (final event in events) {
      if (event.sequence != sequence++ ||
          event.schemaVersion < 1 ||
          event.schemaVersion > StorageVersion.currentEventStoreSchemaVersion ||
          !LedgerEventTypes.supportedV1.contains(event.eventType) ||
          !event.verifyChecksum()) {
        throw invalidArchive;
      }
    }
    final ids = <String>{};
    for (final circle in circles) {
      if (!ids.add(circle.id) ||
          SavingsCircle.validate(
                name: circle.name,
                monthlyShareQirsh: circle.monthlyShareQirsh,
                membersCount: circle.membersCount,
                myTurnIndex: circle.myTurnIndex,
              ) !=
              null) {
        throw invalidArchive;
      }
    }
    final ledger = LedgerProjection.project(events);
    transactions = ledger.activeTransactions.length;
    accounts = ledger.activeAccounts.length;
  }
}

class CloudLocalData {
  CloudLocalData(this.directories, this.store, this.circles);
  final AppDirectories directories;
  final LocalEventStore store;
  final SavingsCirclesRepository circles;

  Future<CloudArchive> snapshot(String owner, {bool background = false}) async {
    if (!background) {
      return CloudArchive(
        owner,
        await store.readAll(),
        await circles.loadAll(),
      );
    }
    // The normal repository can repair its file on read. Background work
    // must instead defer on a partial write or a missing primary file.
    final dir = await directories.getBaseStorageDir();
    final file = File('${dir.path}/${LocalSavingsCirclesRepository.fileName}');
    final saved = <SavingsCircle>[];
    if (await file.exists()) {
      final data = jsonDecode(await file.readAsString());
      if (data['schemaVersion'] !=
          LocalSavingsCirclesRepository.schemaVersion) {
        throw invalidArchive;
      }
      for (final c in data['circles'] as List) {
        saved.add(SavingsCircle.fromJson(c));
      }
    } else if (await File('${file.path}.bak').exists()) {
      throw const CloudFailure(
        'افتح التطبيق للتحقق من ملف الجمعيات.',
        retry: true,
      );
    }
    return CloudArchive(owner, await store.readOnlySnapshot(), saved);
  }

  Future<File> rollbackFile(String owner) async {
    final dir = await directories.getBackupsDir();
    final id = sha256.convert(utf8.encode(owner));
    return File('${dir.path}/cloud-rollback-$id.mbak');
  }

  Future<void> replaceSafely(
    CloudArchive current,
    CloudArchive next,
    String key,
  ) async {
    final owner = current.owner;
    final file = await rollbackFile(owner);
    final previous = File('${file.path}.previous');
    final staging = File('${file.path}.tmp');
    await staging.writeAsBytes(await current.seal(key), flush: true);
    final verified = await CloudArchive.open(
      await staging.readAsBytes(),
      owner,
      key,
    );
    if (await current.fingerprint() != await verified.fingerprint()) {
      throw invalidArchive;
    }
    // Maintain the previous undo point until both stores have committed.
    if (await file.exists()) {
      await file.copy(previous.path);
    }
    await staging.rename(file.path);
    try {
      await replace(current, next);
    } catch (_) {
      // Only reinstate the previous checkpoint on a confirmed rollback.
      // If either store may be partially written, keep the current safety copy.
      if (await previous.exists() &&
          await (await snapshot(owner)).fingerprint() ==
              await current.fingerprint()) {
        await previous.rename(file.path);
      }
      rethrow;
    }
    try {
      if (await previous.exists()) await previous.delete();
    } on FileSystemException {
      // A redundant encrypted copy must not mark a committed restore as failed.
    }
  }

  Future<void> replace(CloudArchive before, CloudArchive after) async {
    if (before.owner != after.owner) throw invalidArchive;
    final current = await circles.loadAll();
    if (jsonEncode(current) != jsonEncode(before.circles)) {
      throw const CloudFailure('تغيّرت الجمعيات، أعد معاينة النسخة.');
    }
    await store.replaceAllEvents(after.events, expectedCurrent: before.events);
    try {
      await circles.saveAll(after.circles);
    } catch (_) {
      await store.replaceAllEvents(
        before.events,
        expectedCurrent: after.events,
      );
      await circles.saveAll(before.circles);
      rethrow;
    }
  }
}
