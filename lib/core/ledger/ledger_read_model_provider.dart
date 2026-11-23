import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/accounts/data/event_sourced_accounts_repository.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../storage/event_envelope.dart';
import '../storage/local_event_store_provider.dart';
import 'ledger_projection.dart';

final ledgerReadModelProvider =
    AsyncNotifierProvider<LedgerNotifier, LedgerReadModel>(
      LedgerNotifier.new,
      retry: (_, _) => null,
    );

class LedgerNotifier extends AsyncNotifier<LedgerReadModel> {
  @override
  Future<LedgerReadModel> build() async {
    final store = ref.watch(localEventStoreProvider);
    final settingsAsync = ref.watch(settingsControllerProvider);
    final settings = settingsAsync.asData?.value;

    await store.init();

    if (settings != null && settings.onboardingCompleted) {
      final accountsRepo = ref.read(accountsRepositoryProvider);
      await accountsRepo.bootstrapAndMigrateIfNeeded(settings);
    }

    Future<_ProjectionSnapshot> reload() async {
      final events = await store.readAll();
      return (model: LedgerProjection.project(events), last: events.lastOrNull);
    }

    var active = true;
    final initial = reload();
    var pending = initial;
    final sub = store.changes.listen((change) {
      final event = change.event;
      final next = pending.then((current) async {
        if (!active) return current;
        final sequence = current.last?.sequence ?? 0;
        if (change.replaced || event == null || event.sequence > sequence + 1) {
          return reload();
        }
        // The initial read or a rebuild may already contain queued appends.
        if (event.sequence <= sequence) return current;

        final model = LedgerProjection.apply(current.model, event);
        if ((kDebugMode || appFlavor == 'qa') && event.sequence % 50 == 0) {
          final full = await reload();
          if (full.last?.checksum != event.checksum) return full;
          if (!model.hasSameContent(full.model)) {
            throw StateError(
              'Ledger projection differs at event ${event.sequence}',
            );
          }
        }
        return (model: model, last: event);
      }, onError: (Object _, StackTrace _) => reload());
      pending = next;
      unawaited(
        next.then(
          (snapshot) {
            if (active && identical(pending, next)) {
              state = AsyncData(snapshot.model);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (active && identical(pending, next)) {
              state = AsyncError(error, stack);
            }
          },
        ),
      );
    });

    ref.onDispose(() {
      active = false;
      unawaited(sub.cancel());
    });

    return (await initial).model;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

typedef _ProjectionSnapshot = ({LedgerReadModel model, EventEnvelope? last});
