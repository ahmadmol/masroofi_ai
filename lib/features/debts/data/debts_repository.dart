import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/ledger/idempotency_keys.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../domain/financial_debt.dart';

/// واجهة مستودع الديون والسلف
abstract class DebtsRepository {
  /// إنشاء دين جديد (سلفة ممنوحة / دين مستلم)
  Future<String> createDebt({
    required DebtType type,
    required String contactName,
    required int amountNewSypQirsh,
    required DateTime occurredAtUtc,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? spokenOrEnteredAmount,
    String? accountId,
    DateTime? dueDateUtc,
    String? note,
    String? idempotencyKey,
  });

  /// تسجيل دفعة سداد لدين قائم
  Future<String> recordPayment({
    required String debtId,
    required int amountNewSypQirsh,
    required DateTime paidAtUtc,
    String? accountId,
    String? note,
    String? idempotencyKey,
  });

  /// تعديل بيانات دين قائم
  Future<void> amendDebt({
    required String debtId,
    required int revision,
    required String contactName,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? accountId,
    DateTime? dueDateUtc,
    bool clearDueDate = false,
    String? note,
    String? idempotencyKey,
  });

  /// إلغاء دين ناعماً (Soft Void)
  Future<void> voidDebt(String debtId, {String? idempotencyKey});
}

/// تنفيذ مستودع الديون عبر سجل الأحداث المحلي الصارم (Event Sourcing)
class EventSourcedDebtsRepository implements DebtsRepository {
  EventSourcedDebtsRepository(this.eventStore);

  final LocalEventStore eventStore;
  static const _uuid = Uuid();
  static Future<void>? _globalDebtLock;

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final previous = _globalDebtLock;
    final completer = Completer<void>();
    _globalDebtLock = completer.future;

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

  @override
  Future<String> createDebt({
    required DebtType type,
    required String contactName,
    required int amountNewSypQirsh,
    required DateTime occurredAtUtc,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? spokenOrEnteredAmount,
    String? accountId,
    DateTime? dueDateUtc,
    String? note,
    String? idempotencyKey,
  }) async {
    final cleanContact = contactName.trim();
    if (cleanContact.isEmpty) {
      throw ArgumentError('اسم الشخص أو الجهة المعنية لا يمكن أن يكون فارغاً');
    }
    if (amountNewSypQirsh <= 0) {
      throw ArgumentError('مبلغ الدين يجب أن يكون موجباً وأكبر من الصفر');
    }

    return _synchronized(() async {
      if (idempotencyKey != null) {
        final events = await eventStore.readAll();
        for (final event in events) {
          if (event.idempotencyKey == idempotencyKey) {
            if (event.eventType != LedgerEventTypes.debtCreated) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم مسبقاً لعملية أخرى من نوع (${event.eventType})',
              );
            }
            final existingType = event.payload['type'] as String?;
            final existingContact = event.payload['contactName'] as String?;
            final existingAmount = event.payload['amountNewSypQirsh'] as int?;
            if (existingType != type.code ||
                existingContact != cleanContact ||
                existingAmount != amountNewSypQirsh) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): محاولة إنشاء دين ببيانات متعارضة بالمفتاح نفسه "$idempotencyKey"',
              );
            }
            final existingId = (event.payload['debtId'] as String?) ??
                (event.payload['id'] as String?);
            if (existingId == null || existingId.trim().isEmpty) {
              throw StateError('حدث إنشاء الدين السابق لا يحتوي على معرف صالح');
            }
            return existingId;
          }
        }
      }

      final debtId = 'debt_${_uuid.v4()}';
      final key = idempotencyKey ?? IdempotencyKeys.createDebt(debtId: debtId);
      final nowUtc = DateTime.now().toUtc();

      final payload = {
        'debtId': debtId,
        'revision': 1,
        'type': type.code,
        'contactName': cleanContact,
        'amountNewSypQirsh': amountNewSypQirsh,
        'settledAmountNewSypQirsh': 0,
        'currencyEra': currencyEra.code,
        'spokenOrEnteredAmount': spokenOrEnteredAmount,
        'conversionRuleVersion': MoneyAmount.defaultConversionRuleVersion,
        'accountId': accountId,
        'createdAtUtc': nowUtc.toIso8601String(),
        'occurredAtUtc': occurredAtUtc.toUtc().toIso8601String(),
        'dueDateUtc': dueDateUtc?.toUtc().toIso8601String(),
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
        'status': DebtStatus.open.code,
        'isDeleted': false,
        'payments': <Map<String, dynamic>>[],
      };

      final event = await eventStore.append(
        eventType: LedgerEventTypes.debtCreated,
        payload: payload,
        idempotencyKey: key,
        occurredAtUtc: nowUtc,
      );

      return (event.payload['debtId'] as String?) ?? debtId;
    });
  }

  @override
  Future<String> recordPayment({
    required String debtId,
    required int amountNewSypQirsh,
    required DateTime paidAtUtc,
    String? accountId,
    String? note,
    String? idempotencyKey,
  }) async {
    if (amountNewSypQirsh <= 0) {
      throw ArgumentError('مبلغ دفعة السداد يجب أن يكون موجباً وأكبر من الصفر');
    }

    return _synchronized(() async {
      // قراءة الحالة الراهنة للدين
      final events = await eventStore.readAll();

      // فحص عدم التكرار المسبق: إذا كانت الدفعة مسجلة مسبقاً بنفس المفتاح
      // نتحقق من سلامة العملية ومطابقة بياناتها ونعيد معرفها دون اعتبارها سداداً زائداً
      if (idempotencyKey != null) {
        for (final event in events) {
          if (event.idempotencyKey == idempotencyKey) {
            if (event.eventType != LedgerEventTypes.debtPaymentRecorded) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم مسبقاً لعملية أخرى من نوع (${event.eventType}) وليس لدفعة سداد',
              );
            }

            final existingDebtId = event.payload['debtId'] as String?;
            if (existingDebtId != debtId) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم مسبقاً لسداد دين آخر ($existingDebtId) وليس ($debtId)',
              );
            }

            final existingAmount = event.payload['amountNewSypQirsh'] as int?;
            if (existingAmount != amountNewSypQirsh) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم بمبلغ مختلف ($existingAmount قرش) عن المبلغ المطلوب ($amountNewSypQirsh قرش)',
              );
            }

            final existingAccountId = event.payload['accountId'] as String?;
            if (existingAccountId != accountId) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم بحساب مختلف ($existingAccountId)',
              );
            }

            final paymentId = (event.payload['paymentId'] as String?) ??
                (event.payload['id'] as String?);
            if (paymentId == null || paymentId.trim().isEmpty) {
              throw StateError(
                'حدث السداد المسجل سابقاً بالمفتاح "$idempotencyKey" لا يحتوي على معرف دفعة صالح',
              );
            }

            return paymentId;
          }
        }
      }

      final model = LedgerProjection.project(events);
      final debt = model.debts[debtId];

      if (debt == null || debt.isDeleted) {
        throw StateError('الدين المطلوب سداده غير موجود أو ملغى');
      }

      // قاعدة مالية صارمة: منع السداد بأكثر من المبلغ المستحق
      if (amountNewSypQirsh > debt.remainingAmountNewSypQirsh) {
        throw ArgumentError(
          'مبلغ السداد ($amountNewSypQirsh قرش) يتجاوز الرصيد المتبقي للدين (${debt.remainingAmountNewSypQirsh} قرش)',
        );
      }

      final paymentId = 'pay_${_uuid.v4()}';
      final key = idempotencyKey ??
          IdempotencyKeys.debtPayment(debtId: debtId, paymentId: paymentId);
      final nowUtc = DateTime.now().toUtc();

      final payload = {
        'paymentId': paymentId,
        'debtId': debtId,
        'amountNewSypQirsh': amountNewSypQirsh,
        'accountId': accountId,
        'paidAtUtc': paidAtUtc.toUtc().toIso8601String(),
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
        'idempotencyKey': key,
      };

      final event = await eventStore.append(
        eventType: LedgerEventTypes.debtPaymentRecorded,
        payload: payload,
        idempotencyKey: key,
        occurredAtUtc: nowUtc,
      );

      return (event.payload['paymentId'] as String?) ?? paymentId;
    });
  }

  @override
  Future<void> amendDebt({
    required String debtId,
    required int revision,
    required String contactName,
    required int amountNewSypQirsh,
    CurrencyEra currencyEra = CurrencyEra.newEra,
    String? accountId,
    DateTime? dueDateUtc,
    bool clearDueDate = false,
    String? note,
    String? idempotencyKey,
  }) async {
    final cleanContact = contactName.trim();
    if (cleanContact.isEmpty) {
      throw ArgumentError('اسم الشخص أو الجهة المعنية لا يمكن أن يكون فارغاً');
    }
    if (amountNewSypQirsh <= 0) {
      throw ArgumentError('مبلغ الدين المعدل يجب أن يكون موجباً');
    }

    return _synchronized(() async {
      final events = await eventStore.readAll();

      // فحص عدم التكرار المسبق لتعديل الدين قبل فحص revision
      // إذا كانت هذه العملية نُفذت مسبقاً بنفس المفتاح والمراجعة، نعتبرها نجاحاً متطابقاً دون رمي خطأ OCC
      if (idempotencyKey != null) {
        for (final event in events) {
          if (event.idempotencyKey == idempotencyKey) {
            if (event.eventType != LedgerEventTypes.debtAmended) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم مسبقاً لعملية أخرى من نوع (${event.eventType})',
              );
            }

            final existingDebtId = event.payload['debtId'] as String?;
            if (existingDebtId != debtId) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم لتعديل دين آخر ($existingDebtId) وليس ($debtId)',
              );
            }

            final existingAmount = event.payload['amountNewSypQirsh'] as int?;
            final existingContact = event.payload['contactName'] as String?;
            final existingAccountId = event.payload['accountId'] as String?;
            final existingRevision = event.payload['revision'] as int?;

            if (existingAmount != amountNewSypQirsh ||
                existingContact != cleanContact ||
                existingAccountId != accountId ||
                existingRevision != revision + 1) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): محاولة إعادة تعديل الدين ببيانات مختلفة بالمفتاح نفسه "$idempotencyKey"',
              );
            }

            // إعادة المحاولة للعملية نفسها بالضبط بعد نجاحها وارتفاع revision
            return;
          }
        }
      }

      final model = LedgerProjection.project(events);
      final debt = model.debts[debtId];

      if (debt == null || debt.isDeleted) {
        throw StateError('الدين المطلوب تعديله غير موجود أو تم حذفه');
      }

      // التحقق الصارم من رقم المراجعة (Optimistic Concurrency Control)
      if (debt.revision != revision) {
        throw StateError(
          'تعارض في التعديل: تم تعديل الدين مسبقاً بمراجعة أحدث (${debt.revision}) بينما المحاولة تمت بالمراجعة ($revision)',
        );
      }

      // منع تقليص المبلغ لأقل مما تم تسديده فعلياً
      if (amountNewSypQirsh < debt.settledAmountNewSypQirsh) {
        throw ArgumentError(
          'لا يمكن تعديل مبلغ الدين ($amountNewSypQirsh قرش) إلى أقل من المبلغ المسدد فعلياً (${debt.settledAmountNewSypQirsh} قرش)',
        );
      }

      final key = idempotencyKey ??
          IdempotencyKeys.amendDebt(debtId: debtId, revision: revision + 1);
      final nowUtc = DateTime.now().toUtc();

      final payload = {
        'debtId': debtId,
        'revision': revision + 1,
        'contactName': cleanContact,
        'amountNewSypQirsh': amountNewSypQirsh,
        'currencyEra': currencyEra.code,
        'accountId': accountId,
        'dueDateUtc': clearDueDate ? null : dueDateUtc?.toUtc().toIso8601String(),
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
      };

      await eventStore.append(
        eventType: LedgerEventTypes.debtAmended,
        payload: payload,
        idempotencyKey: key,
        occurredAtUtc: nowUtc,
      );
    });
  }

  @override
  Future<void> voidDebt(String debtId, {String? idempotencyKey}) async {
    return _synchronized(() async {
      final events = await eventStore.readAll();

      if (idempotencyKey != null) {
        for (final event in events) {
          if (event.idempotencyKey == idempotencyKey) {
            if (event.eventType != LedgerEventTypes.debtVoided) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم مسبقاً لعملية أخرى من نوع (${event.eventType})',
              );
            }
            final existingDebtId = event.payload['debtId'] as String?;
            if (existingDebtId != debtId) {
              throw ArgumentError(
                'تعارض في مفتاح عدم التكرار (Idempotency Key): المفتاح "$idempotencyKey" مستخدم لإلغاء دين آخر ($existingDebtId)',
              );
            }
            return;
          }
        }
      }

      final model = LedgerProjection.project(events);
      final debt = model.debts[debtId];

      if (debt == null) {
        throw StateError('الدين المطلوب إلغاؤه غير موجود');
      }
      if (debt.isDeleted) {
        return; // ملغى مسبقاً
      }

      // قاعدة محاسبية صارمة: منع إلغاء دين مسجل عليه دفعات سداد سابقة
      if (debt.settledAmountNewSypQirsh > 0 || debt.payments.isNotEmpty) {
        throw StateError(
          'لا يمكن إلغاء دين مسجل عليه دفعات سداد سابقة (${debt.settledAmountNewSypQirsh} قرش). يجب تسوية أو معالجة الدفعات أولاً.',
        );
      }

      final key = idempotencyKey ?? 'req:debt_void:$debtId';

      await eventStore.append(
        eventType: LedgerEventTypes.debtVoided,
        payload: {'debtId': debtId},
        idempotencyKey: key,
      );
    });
  }
}

/// موفر مستودع الديون في Riverpod
final debtsRepositoryProvider = Provider<DebtsRepository>((ref) {
  final store = ref.watch(localEventStoreProvider);
  return EventSourcedDebtsRepository(store);
});
