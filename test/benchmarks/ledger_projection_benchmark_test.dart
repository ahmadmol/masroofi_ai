import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/event_envelope.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_version.dart';

void main() {
  test(
    'measure append and projection with 10k and 50k synthetic events',
    () async {
      final date = DateTime.utc(2026, 11, 1);
      for (final count in [10000, 50000]) {
        final directory = await Directory.systemTemp.createTemp(
          'ledger-benchmark-',
        );
        final store = LocalEventStore(directory);
        addTearDown(() async {
          await store.dispose();
          await directory.delete(recursive: true);
        });
        Map<String, Object> expense(int sequence) => {
          'transactionId': 'benchmark-$sequence',
          'amountNewSypQirsh': 3450,
          'type': 'expense',
          'accountId': 'benchmark-account',
          'occurredAtUtc': date.toIso8601String(),
        };
        final events = List.generate(count, (index) {
          final sequence = index + 1;
          return EventEnvelope.create(
            schemaVersion: StorageVersion.currentEventStoreSchemaVersion,
            eventId: 'benchmark-event-$sequence',
            sequence: sequence,
            eventType: LedgerEventTypes.transactionRecorded,
            occurredAtUtc: date,
            payload: expense(sequence),
          );
        });
        await store.replaceAllEvents(events);
        var model = LedgerProjection.project(await store.readAll());
        final incremental = <int>[];
        final full = <int>[];
        for (var sample = 0; sample <= 5; sample++) {
          final timer = Stopwatch()..start();
          final event = await store.append(
            eventType: LedgerEventTypes.transactionRecorded,
            payload: expense(count + sample + 1),
          );
          final appendMicros = timer.elapsedMicroseconds;
          model = LedgerProjection.apply(model, event);
          final incrementalMicros = timer.elapsedMicroseconds;
          timer.reset();
          final replay = LedgerProjection.project(await store.readAll());
          final fullMicros = timer.elapsedMicroseconds + appendMicros;
          expect(model.hasSameContent(replay), isTrue);
          if (sample == 0) continue;
          incremental.add(incrementalMicros);
          full.add(fullMicros);
        }
        String median(List<int> samples) {
          samples.sort();
          return (samples[samples.length ~/ 2] / 1000).toStringAsFixed(2);
        }

        // The stopwatch ends at model creation, before Flutter publishes or renders it.
        // ignore: avoid_print
        print(
          '$count events, median append + model: full ${median(full)}ms, incremental ${median(incremental)}ms',
        );
      }
    },
    skip: Platform.environment['MASROOFI_LEDGER_BENCHMARK'] != '1',
  );
}
