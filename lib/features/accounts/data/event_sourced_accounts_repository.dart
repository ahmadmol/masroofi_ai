import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../settings/domain/app_settings.dart';
import '../domain/financial_account.dart';

abstract class AccountsRepository {
  Future<void> createAccount({
    required String name,
    AccountType type = AccountType.cash,
    String currencyCode = 'SYP',
    int? openingBalanceQirsh,
    bool isPrimary = false,
    String? idempotencyKey,
  });

  Future<void> renameAccount({
    required String accountId,
    required String newName,
    String? idempotencyKey,
  });

  Future<void> setOpeningBalance({
    required String accountId,
    required int? openingBalanceQirsh,
    String? idempotencyKey,
  });

  Future<void> archiveAccount(String accountId, {String? idempotencyKey});

  Future<void> restoreAccount(String accountId, {String? idempotencyKey});

  Future<void> setDefaultAccount(String accountId, {String? idempotencyKey});

  Future<void> bootstrapAndMigrateIfNeeded(AppSettings settings);
}

class EventSourcedAccountsRepository implements AccountsRepository {
  const EventSourcedAccountsRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();

  static const String defaultCashAccountId = 'acc_primary_cash';

  @override
  Future<void> createAccount({
    required String name,
    AccountType type = AccountType.cash,
    String currencyCode = 'SYP',
    int? openingBalanceQirsh,
    bool isPrimary = false,
    String? idempotencyKey,
  }) async {
    if (currencyCode != 'SYP' && currencyCode != 'USD') {
      throw ArgumentError.value(currencyCode, 'currencyCode');
    }
    final accountId = 'acc_${_uuid.v4()}';
    final key = idempotencyKey ?? 'req:acc_create:$accountId';
    await eventStore.append(
      eventType: LedgerEventTypes.accountCreated,
      idempotencyKey: key,
      payload: {
        'accountId': accountId,
        'name': name.trim(),
        'type': type.code,
        'currencyCode': currencyCode,
        'openingBalanceQirsh': openingBalanceQirsh,
        'isPrimary': isPrimary,
      },
    );
  }

  @override
  Future<void> renameAccount({
    required String accountId,
    required String newName,
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.accountRenamed,
      idempotencyKey:
          idempotencyKey ?? 'req:acc_rename:$accountId:${_uuid.v4()}',
      payload: {'accountId': accountId, 'newName': newName.trim()},
    );
  }

  @override
  Future<void> setOpeningBalance({
    required String accountId,
    required int? openingBalanceQirsh,
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.accountOpeningBalanceSet,
      idempotencyKey:
          idempotencyKey ?? 'req:acc_opening:$accountId:${_uuid.v4()}',
      payload: {
        'accountId': accountId,
        'openingBalanceQirsh': openingBalanceQirsh,
      },
    );
  }

  @override
  Future<void> archiveAccount(
    String accountId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.accountArchived,
      idempotencyKey:
          idempotencyKey ?? 'req:acc_archive:$accountId:${_uuid.v4()}',
      validate: (events) {
        final ledger = LedgerProjection.project(events);
        final account = ledger.accounts[accountId];
        if (account == null ||
            account.archived ||
            ledger.primaryAccount?.id == accountId) {
          throw StateError('A different active primary account is required.');
        }
      },
      payload: {'accountId': accountId},
    );
  }

  @override
  Future<void> restoreAccount(
    String accountId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.accountRestored,
      idempotencyKey:
          idempotencyKey ?? 'req:acc_restore:$accountId:${_uuid.v4()}',
      validate: (events) {
        if (LedgerProjection.project(events).accounts[accountId]?.archived !=
            true) {
          throw StateError('The account is no longer archived.');
        }
      },
      payload: {'accountId': accountId},
    );
  }

  @override
  Future<void> setDefaultAccount(
    String accountId, {
    String? idempotencyKey,
  }) async {
    await eventStore.append(
      eventType: LedgerEventTypes.defaultAccountChanged,
      idempotencyKey:
          idempotencyKey ?? 'req:acc_default:$accountId:${_uuid.v4()}',
      validate: (events) {
        if (LedgerProjection.project(events).accounts[accountId]?.archived !=
            false) {
          throw StateError('The default account must be active.');
        }
      },
      payload: {'accountId': accountId},
    );
  }

  @override
  Future<void> bootstrapAndMigrateIfNeeded(AppSettings settings) async {
    final allEvents = await eventStore.readAll();
    final model = LedgerProjection.project(allEvents);

    if (model.accounts.isEmpty) {
      final draftOpening = settings.onboardingDraft?.openingBalanceNewQirsh;

      await eventStore.append(
        eventType: LedgerEventTypes.accountCreated,
        idempotencyKey: 'migration:bootstrap_primary_cash:v1',
        payload: {
          'accountId': defaultCashAccountId,
          'name': 'نقدي',
          'type': AccountType.cash.code,
          'currencyCode': 'SYP',
          'openingBalanceQirsh': draftOpening,
          'isPrimary': true,
        },
      );
    }
  }
}

final accountsRepositoryProvider = Provider<AccountsRepository>((ref) {
  final eventStore = ref.watch(localEventStoreProvider);
  return EventSourcedAccountsRepository(eventStore);
});
