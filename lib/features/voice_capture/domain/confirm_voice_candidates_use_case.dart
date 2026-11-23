import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import 'extraction_candidate.dart';

/// نتيجة عملية تأكيد وحفظ المرشحات الصوتية في الدفتر
class VoiceCommitResult {
  const VoiceCommitResult({
    required this.captureId,
    required this.committedCandidates,
    required this.failedCandidates,
    required this.savedTransactionIds,
  });

  /// معرف جلسة التسجيل
  final String captureId;

  /// المرشحات التي تم حفظها بنجاح مع معرف الحركة المسجلة
  final List<ExtractionCandidate> committedCandidates;

  /// المرشحات التي فشل حفظها
  final List<ExtractionCandidate> failedCandidates;

  /// قائمة معرفات المعاملات المالية المسجلة فعلياً في الدفتر
  final List<String> savedTransactionIds;

  /// هل نجحت كل المرشحات المؤكدة
  bool get isFullSuccess =>
      failedCandidates.isEmpty && committedCandidates.isNotEmpty;

  /// هل هناك نجاح جزئي
  bool get isPartialSuccess =>
      committedCandidates.isNotEmpty && failedCandidates.isNotEmpty;

  /// عدد الحركات المحفوظة
  int get committedCount => committedCandidates.length;
}

/// حالة استخدام تأكيد وحفظ الحركات المالية المستخرجة من الصوت
class ConfirmVoiceCandidatesUseCase {
  const ConfirmVoiceCandidatesUseCase({
    required this.transactionsRepository,
    this._source = TransactionSource.voice,
  });

  final TransactionsRepository transactionsRepository;
  final TransactionSource _source;

  /// تنفيذ عملية الحفظ مع ضمان عدم التكرار ودعم النجاح الجزئي
  Future<VoiceCommitResult> execute({
    required String captureId,
    required List<ExtractionCandidate> approvedCandidates,
  }) async {
    final committed = <ExtractionCandidate>[];
    final failed = <ExtractionCandidate>[];
    final savedTxIds = <String>[];

    for (final candidate in approvedCandidates) {
      // التحقق الصارم من أهلية المرشح للحفظ
      if (!candidate.canBeCommitted) {
        failed.add(
          candidate.copyWith(reviewStatus: CandidateReviewStatus.failed),
        );
        continue;
      }

      try {
        final txId = await transactionsRepository.recordTransaction(
          type: candidate.transactionType!,
          amountNewSypQirsh: candidate.amountNewSypQirsh!,
          accountId: candidate.accountId!,
          toAccountId: candidate.toAccountId,
          categoryId: candidate.categoryId,
          note: candidate.note,
          occurredAtUtc: candidate.occurredAtUtc,
          source: _source,
          spokenOrEnteredAmount:
              candidate.rawAmountText ?? candidate.rawFragment,
          enteredCurrencyEra: candidate.enteredCurrencyEra,
          idempotencyKey: candidate.idempotencyKey,
        );

        savedTxIds.add(txId);
        committed.add(
          candidate.copyWith(
            reviewStatus: CandidateReviewStatus.committed,
            committedTransactionId: txId,
          ),
        );
      } catch (_) {
        failed.add(
          candidate.copyWith(reviewStatus: CandidateReviewStatus.failed),
        );
      }
    }

    return VoiceCommitResult(
      captureId: captureId,
      committedCandidates: committed,
      failedCandidates: failed,
      savedTransactionIds: savedTxIds,
    );
  }
}
