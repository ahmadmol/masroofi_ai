import 'package:flutter/foundation.dart';

/// دفعة سداد دين (جزئية أو كلية)
@immutable
class DebtPayment {
  const DebtPayment({
    required this.paymentId,
    required this.debtId,
    required this.amountNewSypQirsh,
    required this.paidAtUtc,
    required this.idempotencyKey,
    this.accountId,
    this.note,
  });

  /// المعرف الفريد للدفعة
  final String paymentId;

  /// معرف الدين المرتبط به
  final String debtId;

  /// المبلغ المسدد بالقروش السورية الجديدة (موجب دائماً)
  final int amountNewSypQirsh;

  /// الحساب المالي الذي خرجت منه أو دخلت إليه الدفعة (اختياري)
  final String? accountId;

  /// وقت وقوع السداد بالتوقيت العالمي
  final DateTime paidAtUtc;

  /// ملاحظة أو وصف الدفعة
  final String? note;

  /// مفتاح عدم التكرار
  final String idempotencyKey;

  Map<String, dynamic> toPayload() {
    return {
      'paymentId': paymentId,
      'debtId': debtId,
      'amountNewSypQirsh': amountNewSypQirsh,
      'accountId': accountId,
      'paidAtUtc': paidAtUtc.toIso8601String(),
      'note': note,
      'idempotencyKey': idempotencyKey,
    };
  }

  factory DebtPayment.fromPayload(Map<String, dynamic> payload) {
    return DebtPayment(
      paymentId: payload['paymentId'] as String,
      debtId: payload['debtId'] as String,
      amountNewSypQirsh: payload['amountNewSypQirsh'] as int,
      accountId: payload['accountId'] as String?,
      paidAtUtc: DateTime.parse(payload['paidAtUtc'] as String).toUtc(),
      note: payload['note'] as String?,
      idempotencyKey: (payload['idempotencyKey'] as String?) ?? '',
    );
  }

  DebtPayment copyWith({
    String? paymentId,
    String? debtId,
    int? amountNewSypQirsh,
    String? accountId,
    DateTime? paidAtUtc,
    String? note,
    String? idempotencyKey,
  }) {
    return DebtPayment(
      paymentId: paymentId ?? this.paymentId,
      debtId: debtId ?? this.debtId,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      accountId: accountId ?? this.accountId,
      paidAtUtc: paidAtUtc ?? this.paidAtUtc,
      note: note ?? this.note,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DebtPayment &&
          runtimeType == other.runtimeType &&
          paymentId == other.paymentId &&
          debtId == other.debtId &&
          amountNewSypQirsh == other.amountNewSypQirsh &&
          accountId == other.accountId &&
          paidAtUtc == other.paidAtUtc &&
          note == other.note &&
          idempotencyKey == other.idempotencyKey;

  @override
  int get hashCode => Object.hash(
        paymentId,
        debtId,
        amountNewSypQirsh,
        accountId,
        paidAtUtc,
        note,
        idempotencyKey,
      );
}
