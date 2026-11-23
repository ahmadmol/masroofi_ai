/// عقود وصيغ مفاتيح عدم التكرار (Idempotency Keys) المعتمدة عبر النظام
class IdempotencyKeys {
  const IdempotencyKeys._();

  /// مفتاح عدم التكرار لحركة مالية مستخرجة من تسجيل صوتي (Script 03 Contract)
  ///
  /// يدعم التسجيل الصوتي الواحد استخراج حركات مالية متعددة (Multiple Candidates)،
  /// بحيث تأخذ كل حركة مفتاحاً فريداً وثابتاً بصيغة:
  /// `voice:<captureId>:<candidateId>`
  ///
  /// القواعد الصارمة:
  /// 1. كل مرشح (Candidate) مستقل يحصل على مفتاح فريد مما يتيح تسجيل عدة مصاريف أو إيرادات من نفس المقطع الصوتي.
  /// 2. عند إعادة المحاولة لنفس المرشح (Retry)، يُعاد استخدام نفس المفتاح الفريد، مما يمنع التكرار في دفتر الأستاذ (LocalEventStore).
  static String voiceTransaction({
    required String captureId,
    required String candidateId,
  }) {
    final cleanCaptureId = captureId.trim();
    final cleanCandidateId = candidateId.trim();
    if (cleanCaptureId.isEmpty) {
      throw ArgumentError('معرف جلسة الصوت captureId لا يمكن أن يكون فارغاً');
    }
    if (cleanCandidateId.isEmpty) {
      throw ArgumentError(
        'معرف الحركة المرشحة candidateId لا يمكن أن يكون فارغاً',
      );
    }
    return 'voice:$cleanCaptureId:$cleanCandidateId';
  }

  /// مفتاح عدم التكرار لتعديل حركة مالية
  static String amendTransaction({
    required String transactionId,
    required int revision,
    String? sessionId,
  }) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:amend:$transactionId:rev:$revision:${sessionId.trim()}';
    }
    return 'req:amend:$transactionId:rev:$revision';
  }

  /// مفتاح عدم التكرار لإنشاء حساب مالي
  static String createAccount({required String accountId, String? sessionId}) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:acc_create:${sessionId.trim()}';
    }
    return 'req:acc_create:$accountId';
  }

  /// مفتاح عدم التكرار لإنشاء دين مالي (Script 04)
  static String createDebt({required String debtId, String? sessionId}) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:debt_create:$debtId:${sessionId.trim()}';
    }
    return 'req:debt_create:$debtId';
  }

  /// مفتاح عدم التكرار لسداد دفعة دين (Script 04)
  static String debtPayment({
    required String debtId,
    required String paymentId,
    String? sessionId,
  }) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:debt_pay:$debtId:$paymentId:${sessionId.trim()}';
    }
    return 'req:debt_pay:$debtId:$paymentId';
  }

  /// مفتاح عدم التكرار لتعديل دين (Script 04)
  static String amendDebt({
    required String debtId,
    required int revision,
    String? sessionId,
  }) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:debt_amend:$debtId:rev:$revision:${sessionId.trim()}';
    }
    return 'req:debt_amend:$debtId:rev:$revision';
  }

  /// مفتاح عدم التكرار لإنشاء أو تعديل ميزانية (Script 04)
  static String budget({
    required String budgetId,
    required int year,
    required int month,
    String? sessionId,
  }) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:budget:$budgetId:$year:$month:${sessionId.trim()}';
    }
    return 'req:budget:$budgetId:$year:$month';
  }

  static String budgetCopy({
    required int year,
    required int month,
    required String categoryId,
  }) {
    final monthCode = month.toString().padLeft(2, '0');
    return 'budget-copy:$year-$monthCode:$categoryId';
  }

  /// مفتاح عدم التكرار لإنشاء التزام متكرر (Script 04)
  static String obligation({required String obligationId, String? sessionId}) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      return 'form:oblg:$obligationId:${sessionId.trim()}';
    }
    return 'req:oblg:$obligationId';
  }
}
