import '../../../core/ledger/idempotency_keys.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../transactions/domain/financial_transaction.dart';

/// النية المستخرجة من الجملة المنطوقة
enum TransactionIntent {
  /// مصروف مؤكد
  expense,

  /// دخل مؤكد
  income,

  /// تحويل بين حسابين
  transfer,

  /// عملية دين/سلف/قرض (غير مدعومة مالياً في Script 03 وتُرحل لـ Script 04)
  debtUnsupported,

  /// نية دفع مستقبلية / التزام (غير مسجلة كحركة حالية)
  futureObligation,

  /// استفسار صوتي (لا يُسجل في الدفتر)
  inquiry,

  /// نفي صريح (مثل: ما صرفت شي)
  negated,

  /// نية غير واضحة
  unknown,
}

/// حالة مراجعة المرشح قبل الحفظ
enum CandidateReviewStatus {
  /// يحتاج لمراجعة وحل الالتباس (لا يمكن حفظه حتى يكتمل)
  needsReview,

  /// جاهز ومؤكد للحفظ
  ready,

  /// مستبعد بقرار المستخدم (لن يُحفظ في الدفتر)
  excluded,

  /// تم حفظه بنجاح في الدفتر المالي
  committed,

  /// فشل حفظه في الدفتر المالي
  failed,
}

/// أسباب الغموض والالتباس المانعة للحفظ التلقائي
enum AmbiguityReason {
  /// المبلغ مفقود أو غير واضح
  missingAmount,

  /// حقبة العملة غير مؤكدة (قديمة أم جديدة)
  ambiguousEra,

  /// لم يُحدد حساب مصرفي أو نقدي صالح
  missingAccount,

  /// لم يُحدد تصنيف للمصروف أو الدخل
  missingCategory,

  /// التحويل يتطلب حسابين مختلفين ومحددين
  transferNeedsDifferentAccounts,

  /// حركة ديون أو سلف (غير مدعومة حالياً)
  debtUnsupported,

  /// التزام مستقبلي وليس حركة مسددة
  futureObligation,

  /// نفي صريح
  negatedStatement,

  /// عملة أجنبية غير مدعومة (مثل الدولار أو اليورو)
  unsupportedCurrency,
}

/// كائن يمثل حركة مالية مرشحة مستخرجة من المقطع الصوتي
class ExtractionCandidate {
  const ExtractionCandidate({
    required this.candidateId,
    required this.captureId,
    required this.rawFragment,
    required this.normalizedText,
    required this.intent,
    this.transactionType,
    this.amountNewSypQirsh,
    this.rawAmountText,
    this.enteredCurrencyEra = CurrencyEra.newEra,
    this.conversionRuleVersion = MoneyAmount.defaultConversionRuleVersion,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.occurredAtUtc,
    this.note,
    this.contactName,
    this.reviewStatus = CandidateReviewStatus.needsReview,
    this.ambiguities = const [],
    this.committedTransactionId,
  });

  /// معرف الحركة المرشحة الفريد ضمن جلسة التسجيل
  final String candidateId;

  /// معرف جلسة التسجيل الثابت
  final String captureId;

  /// النص الأصلي المجتزأ من التسجيل
  final String rawFragment;

  /// النص المطبع الموجه للتحليل
  final String normalizedText;

  /// النية المستنبطة
  final TransactionIntent intent;

  /// نوع الحركة المحاسبي إن كان صالحاً
  final TransactionType? transactionType;

  /// المبلغ بوحدة القرش السوري الجديد (Strict int minor unit)
  final int? amountNewSypQirsh;

  /// النص المنطوق الدال على المبلغ
  final String? rawAmountText;

  /// حقبة العملة المنطوقة
  final CurrencyEra enteredCurrencyEra;

  /// رقم إصدار قاعدة التحويل
  final String conversionRuleVersion;

  /// معرف الحساب المصدر
  final String? accountId;

  /// معرف الحساب الوجهة (للتحويل)
  final String? toAccountId;

  /// معرف التصنيف المالي
  final String? categoryId;

  /// تاريخ ووقت وقوع العملية
  final DateTime occurredAtUtc;

  /// ملاحظة أو وصف
  final String? note;

  /// اسم الشخص أو الجهة المعنية في حال ارتبط المرشح بدين أو سلفة
  final String? contactName;

  /// حالة المراجعة الحالية
  final CandidateReviewStatus reviewStatus;

  /// قائمة أسباب الالتباس إن وجدت
  final List<AmbiguityReason> ambiguities;

  /// معرف الحركة المسجلة في الدفتر عند اكتمال الحفظ
  final String? committedTransactionId;

  bool get lacksRecognizableFinancialContent =>
      intent == TransactionIntent.unknown &&
      ambiguities.contains(AmbiguityReason.missingAmount);

  /// مفتاح عدم التكرار الثابت وفق عقد النظام: `voice:captureId:candidateId`
  String get idempotencyKey => IdempotencyKeys.voiceTransaction(
    captureId: captureId,
    candidateId: candidateId,
  );

  /// هل المرشح مؤهل للحفظ المالي الصارم
  bool get canBeCommitted {
    if (reviewStatus == CandidateReviewStatus.excluded ||
        reviewStatus == CandidateReviewStatus.committed) {
      return false;
    }
    if (intent != TransactionIntent.expense &&
        intent != TransactionIntent.income &&
        intent != TransactionIntent.transfer) {
      return false;
    }
    if (transactionType == null) return false;
    if (amountNewSypQirsh == null ||
        amountNewSypQirsh! <= 0 ||
        amountNewSypQirsh! > MoneyAmount.maxSafeQirsh) {
      return false;
    }
    if (accountId == null || accountId!.trim().isEmpty) return false;

    if (transactionType == TransactionType.transfer) {
      if (toAccountId == null ||
          toAccountId!.trim().isEmpty ||
          toAccountId == accountId) {
        return false;
      }
    } else {
      if (categoryId == null || categoryId!.trim().isEmpty) return false;
    }

    // لا يمكن الحفظ إذا بقيت أسباب مانعة للالتباس
    if (ambiguities.isNotEmpty) return false;

    return true;
  }

  ExtractionCandidate copyWith({
    String? candidateId,
    String? captureId,
    String? rawFragment,
    String? normalizedText,
    TransactionIntent? intent,
    TransactionType? transactionType,
    int? amountNewSypQirsh,
    String? rawAmountText,
    CurrencyEra? enteredCurrencyEra,
    String? conversionRuleVersion,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    bool clearDestination = false,
    bool clearCategory = false,
    DateTime? occurredAtUtc,
    String? note,
    String? contactName,
    CandidateReviewStatus? reviewStatus,
    List<AmbiguityReason>? ambiguities,
    String? committedTransactionId,
  }) {
    return ExtractionCandidate(
      candidateId: candidateId ?? this.candidateId,
      captureId: captureId ?? this.captureId,
      rawFragment: rawFragment ?? this.rawFragment,
      normalizedText: normalizedText ?? this.normalizedText,
      intent: intent ?? this.intent,
      transactionType: transactionType ?? this.transactionType,
      amountNewSypQirsh: amountNewSypQirsh ?? this.amountNewSypQirsh,
      rawAmountText: rawAmountText ?? this.rawAmountText,
      enteredCurrencyEra: enteredCurrencyEra ?? this.enteredCurrencyEra,
      conversionRuleVersion:
          conversionRuleVersion ?? this.conversionRuleVersion,
      accountId: accountId ?? this.accountId,
      toAccountId: clearDestination ? null : toAccountId ?? this.toAccountId,
      categoryId: clearCategory ? null : categoryId ?? this.categoryId,
      occurredAtUtc: occurredAtUtc ?? this.occurredAtUtc,
      note: note ?? this.note,
      contactName: contactName ?? this.contactName,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      ambiguities: ambiguities ?? this.ambiguities,
      committedTransactionId:
          committedTransactionId ?? this.committedTransactionId,
    );
  }
}
