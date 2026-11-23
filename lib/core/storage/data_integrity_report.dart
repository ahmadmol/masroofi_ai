import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../ledger/ledger_projection.dart';
import '../platform/installed_app_info.dart';
import 'app_directories.dart';
import 'local_event_store.dart';
import 'storage_version.dart';

class DataIntegrityReport {
  const DataIntegrityReport({required this.store, required this.directories});

  final LocalEventStore store;
  final AppDirectories directories;

  Future<Map<String, Object?>> read({InstalledAppInfo? version}) async {
    final events = await store.readAll();
    final ledger = LedgerProjection.project(events);
    final support = await directories.getSupportDirectory();
    final storage = p.join(support.path, StorageVersion.storageSubDir);
    final locations = {
      'eventLog': p.join(storage, 'event-log'),
      'settings': p.join(storage, 'settings.json'),
      'backups': p.join(storage, 'backups'),
      'exports': p.join(storage, 'exports'),
      'checkpoints': p.join(storage, 'checkpoints'),
      'voiceDrafts': AppDirectories.voiceDraftsDirectory(support).path,
      'voiceRecordings': AppDirectories.voiceTempDirectory(support).path,
      'voiceDiagnostics': p.join(support.path, 'asr_diagnostics'),
      'models': p.join(support.path, 'models'),
    };
    final sizes = <String, int>{};
    var draftCount = 0;
    for (final MapEntry(key: label, value: path) in locations.entries) {
      var bytes = 0;
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.file) {
        bytes = await File(path).length();
      } else if (type == FileSystemEntityType.directory) {
        await for (final file in Directory(
          path,
        ).list(recursive: true, followLinks: false)) {
          if (file is! File) continue;
          bytes += await file.length();
          if (label == 'voiceDrafts' &&
              p.dirname(file.path) == path &&
              p.extension(file.path) == '.json') {
            draftCount++;
          }
        }
      }
      sizes[label] = bytes;
    }

    final checksums = events.map((event) => event.checksum).join('\n');
    return {
      'versionName': version?.versionName,
      'versionCode': version?.versionCode,
      'eventSchemaVersion': StorageVersion.currentEventStoreSchemaVersion,
      'settingsSchemaVersion': StorageVersion.currentSettingsSchemaVersion,
      'eventCount': events.length,
      'lastSequence': events.isEmpty ? 0 : events.last.sequence,
      'eventChecksumsSha256': sha256.convert(utf8.encode(checksums)).toString(),
      'accountCount': ledger.accounts.length,
      'activeTransactionCount': ledger.transactions.values
          .where((transaction) => !transaction.isDeleted)
          .length,
      'debtCount': ledger.debts.length,
      'draftCount': draftCount,
      'storageBytes': sizes,
    };
  }
}
