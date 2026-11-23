import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/local_event_store_provider.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class _Settings extends SettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings();
}

void main() {
  test(
    'live appends, same-sequence restore and empty restore reach listeners',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ledger-notifier-',
      );
      final store = LocalEventStore(directory);
      final container = ProviderContainer(
        overrides: [
          localEventStoreProvider.overrideWithValue(store),
          settingsControllerProvider.overrideWith(_Settings.new),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await store.dispose();
        await directory.delete(recursive: true);
      });
      await container.read(settingsControllerProvider.future);
      final empty = await container.read(ledgerReadModelProvider.future);

      Future<LedgerReadModel> observeAfter(
        bool Function(LedgerReadModel) matches,
        Future<void> Function() change,
      ) async {
        final result = Completer<LedgerReadModel>();
        final sub = container.listen(ledgerReadModelProvider, (_, next) {
          final model = next.asData?.value;
          if (model != null && matches(model) && !result.isCompleted) {
            result.complete(model);
          }
        });
        try {
          await change();
          return await result.future.timeout(const Duration(seconds: 5));
        } finally {
          sub.close();
        }
      }

      Future<void> addAccount(String id) async {
        await store.append(
          eventType: LedgerEventTypes.accountCreated,
          payload: {'accountId': id, 'name': id, 'openingBalanceQirsh': 12345},
        );
      }

      final one = await observeAfter(
        (model) => model.accounts.containsKey('first'),
        () => addAccount('first'),
      );
      expect(one.accounts['first']!.openingBalanceQirsh, 12345);
      expect(one.transactions, same(empty.transactions));
      final original = await store.readAll();
      final alternativeDir = await Directory.systemTemp.createTemp(
        'ledger-alternative-',
      );
      final alternative = LocalEventStore(alternativeDir);
      addTearDown(() async {
        await alternative.dispose();
        await alternativeDir.delete(recursive: true);
      });
      final replacement = await alternative.append(
        eventType: LedgerEventTypes.accountCreated,
        payload: {'accountId': 'replacement', 'name': 'replacement'},
      );
      expect(replacement.sequence, original.single.sequence);
      final replaced = await observeAfter(
        (model) => model.accounts.containsKey('replacement'),
        () => store.replaceAllEvents([replacement]),
      );
      expect(replaced.accounts.containsKey('first'), isFalse);
      expect(one.accounts.containsKey('first'), isTrue);

      await observeAfter(
        (model) => model.accounts.isEmpty,
        () => store.replaceAllEvents([]),
      );
      final finalModel = await observeAfter(
        (model) => model.accounts.containsKey('new'),
        () => addAccount('new'),
      );
      expect(finalModel.accounts.keys, ['new']);
    },
  );
}
