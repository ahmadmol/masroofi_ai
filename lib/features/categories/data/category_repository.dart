import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../domain/category.dart';

abstract class CategoriesRepository {
  Future<void> createCategory({
    required String name,
    required CategoryKind kind,
    required String iconKey,
    required String colorToken,
    String? idempotencyKey,
  });

  Future<void> updateCategory({
    required String categoryId,
    String? name,
    String? iconKey,
    String? colorToken,
    int? order,
    String? idempotencyKey,
  });

  Future<void> archiveCategory(String categoryId, {String? idempotencyKey});
}

class EventSourcedCategoriesRepository implements CategoriesRepository {
  const EventSourcedCategoriesRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();

  @override
  Future<void> createCategory({
    required String name,
    required CategoryKind kind,
    required String iconKey,
    required String colorToken,
    String? idempotencyKey,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('A category name is required.');
    }
    final catId = 'cat_${_uuid.v4()}';
    await eventStore.append(
      eventType: LedgerEventTypes.categoryCreated,
      idempotencyKey: idempotencyKey ?? 'req:category-create:$catId',
      payload: {
        'categoryId': catId,
        'name': name.trim(),
        'kind': kind.code,
        'iconKey': iconKey,
        'colorToken': colorToken,
      },
    );
  }

  @override
  Future<void> updateCategory({
    required String categoryId,
    String? name,
    String? iconKey,
    String? colorToken,
    int? order,
    String? idempotencyKey,
  }) async {
    if (name?.trim().isEmpty == true) {
      throw ArgumentError('A category name is required.');
    }
    final payload = <String, dynamic>{'categoryId': categoryId};
    if (name != null) payload['name'] = name.trim();
    if (iconKey != null) payload['iconKey'] = iconKey;
    if (colorToken != null) payload['colorToken'] = colorToken;
    if (order != null) payload['order'] = order;

    await eventStore.append(
      eventType: LedgerEventTypes.categoryUpdated,
      idempotencyKey: idempotencyKey,
      validate: (events) {
        if (LedgerProjection.project(events).categories[categoryId]?.archived !=
            false) {
          throw StateError('Only an active category can be edited.');
        }
      },
      payload: payload,
    );
  }

  @override
  Future<void> archiveCategory(
    String categoryId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.categoryArchived,
      idempotencyKey: idempotencyKey,
      validate: (events) {
        if (LedgerProjection.project(events).categories[categoryId]?.archived !=
            false) {
          throw StateError('Only an active category can be archived.');
        }
      },
      payload: {'categoryId': categoryId},
    );
  }
}

final categoriesRepositoryProvider = Provider<CategoriesRepository>((ref) {
  final eventStore = ref.watch(localEventStoreProvider);
  return EventSourcedCategoriesRepository(eventStore);
});
