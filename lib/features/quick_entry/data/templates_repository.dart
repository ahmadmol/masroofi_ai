import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../transactions/domain/financial_transaction.dart';

abstract class TemplatesRepository {
  Future<void> createTemplate({
    required String title,
    required TransactionType type,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    int? amountNewSypQirsh,
    String? defaultNote,
  });

  Future<void> updateTemplate({
    required String templateId,
    String? title,
    TransactionType? type,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    int? amountNewSypQirsh,
    String? defaultNote,
  });

  Future<void> archiveTemplate(String templateId);
}

class EventSourcedTemplatesRepository implements TemplatesRepository {
  const EventSourcedTemplatesRepository(this.eventStore);

  final LocalEventStore eventStore;

  @override
  Future<void> createTemplate({
    required String title,
    required TransactionType type,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    int? amountNewSypQirsh,
    String? defaultNote,
  }) async {
    final tplId = 'tpl_${DateTime.now().millisecondsSinceEpoch}';
    await eventStore.append(
      eventType: LedgerEventTypes.templateCreated,
      payload: {
        'templateId': tplId,
        'title': title.trim(),
        'type': type.code,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'categoryId': categoryId,
        'amountNewSypQirsh': amountNewSypQirsh,
        'defaultNote': defaultNote?.trim(),
      },
    );
  }

  @override
  Future<void> updateTemplate({
    required String templateId,
    String? title,
    TransactionType? type,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    int? amountNewSypQirsh,
    String? defaultNote,
  }) async {
    final payload = <String, dynamic>{
      'templateId': templateId,
    };
    if (title != null) payload['title'] = title.trim();
    if (type != null) payload['type'] = type.code;
    if (accountId != null) payload['accountId'] = accountId;
    if (toAccountId != null) payload['toAccountId'] = toAccountId;
    if (categoryId != null) payload['categoryId'] = categoryId;
    if (amountNewSypQirsh != null) payload['amountNewSypQirsh'] = amountNewSypQirsh;
    if (defaultNote != null) payload['defaultNote'] = defaultNote.trim();

    await eventStore.append(
      eventType: LedgerEventTypes.templateUpdated,
      payload: payload,
    );
  }

  @override
  Future<void> archiveTemplate(String templateId) async {
    await eventStore.append(
      eventType: LedgerEventTypes.templateArchived,
      payload: {
        'templateId': templateId,
      },
    );
  }
}

final templatesRepositoryProvider = Provider<TemplatesRepository>((ref) {
  final eventStore = ref.watch(localEventStoreProvider);
  return EventSourcedTemplatesRepository(eventStore);
});
