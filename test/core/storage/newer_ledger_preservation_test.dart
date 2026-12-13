import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/storage/event_envelope.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/core/storage/storage_version.dart';

void main() {
  for (final (type, version) in [
    ('FutureLedgerOperation', 1),
    (
      LedgerEventTypes.accountCreated,
      StorageVersion.currentEventStoreSchemaVersion + 1,
    ),
  ]) {
    test(
      'a newer ledger survives startup with an older fallback ($type, $version)',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'masroofi-newer-ledger-',
        );
        final store = LocalEventStore(
          directory,
          supportedEventTypes: LedgerEventTypes.supportedV1,
        );
        addTearDown(() async {
          await store.dispose();
          await directory.delete(recursive: true);
        });
        String line(String eventType, int schemaVersion) =>
            EventEnvelope.create(
              schemaVersion: schemaVersion,
              eventId: 'synthetic-newer-event',
              sequence: 1,
              eventType: eventType,
              occurredAtUtc: DateTime.utc(2026, 1, 1),
              payload: {'accountId': 'fixture-account', 'name': 'Synthetic'},
            ).toNdJsonLine();

        final segment = File('${directory.path}/segment-000001.jsonl');
        final backup = File('${segment.path}.bak');
        final pending = File('${segment.path}.restore_tmp');
        final currentText = '${line(type, version)}\n';
        final backupText = '${line(LedgerEventTypes.accountCreated, 1)}\n';
        await segment.writeAsString(currentText);
        await backup.writeAsString(backupText);
        await pending.writeAsString(backupText);

        await expectLater(
          store.init(),
          throwsA(
            version == 1
                ? isA<RequiresNewerAppVersionFailure>()
                : isA<UnsupportedSchemaVersionFailure>(),
          ),
        );
        expect(await segment.readAsString(), currentText);
        expect(await backup.readAsString(), backupText);
        expect(await pending.readAsString(), backupText);
      },
    );
  }
}
