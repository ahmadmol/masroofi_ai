import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../accounts/domain/financial_account.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/financial_transaction.dart';
import 'extraction_candidate.dart';
import 'parsing_result.dart';

/// سياق التحليل المالي المحقون لضمان دقة واستقلالية الاختبارات
class ParsingContext {
  const ParsingContext({
    required this.nowLocal,
    this.requireExplicitEraPerClause = false,
    this.assumeNewSypForTypedDigits = false,
    this.unspecifiedEraIsNew = false,
    this.timeZone = 'Asia/Damascus',
    this.activeAccounts = const [],
    this.defaultAccountId,
    this.availableCategories = const [],
    this.preferredCurrencyEra = CurrencyEra.newEra,
  });

  /// الوقت المحلي الحالي
  final DateTime nowLocal;

  /// المنطقة الزمنية
  final String timeZone;
  final bool requireExplicitEraPerClause;
  final bool assumeNewSypForTypedDigits;

  /// قاعدة المستخدم: المبلغ بلا ذكر للحقبة يُعتبر بالليرة الجديدة كما هو،
  /// وكلمة «قديمة» تعني القسمة على 100.
  final bool unspecifiedEraIsNew;

  /// قائمة الحسابات النشطة في الدفتر
  final List<FinancialAccount> activeAccounts;

  /// الحساب الافتراضي
  final String? defaultAccountId;

  /// التصنيفات المتاحة
  final List<Category> availableCategories;

  /// تفضيل الحقبة الافتراضي للعرض
  final CurrencyEra preferredCurrencyEra;
}

/// العقد الأساسي للمحلل المالي للهجة السورية
abstract interface class ArabicFinancialParser {
  ParsingResult parse(
    String transcript,
    ParsingContext context, {
    String? captureId,
  });
}

/// المحلل المالي القطعي المحلي للهجة السورية (Deterministic Rule-Based Parser)
class DeterministicArabicFinancialParser implements ArabicFinancialParser {
  const DeterministicArabicFinancialParser();

  @override
  ParsingResult parse(
    String transcript,
    ParsingContext context, {
    String? captureId,
  }) {
    final capId = captureId ?? 'cap_${DateTime.now().millisecondsSinceEpoch}';
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) {
      return ParsingResult(originalText: transcript, candidates: const []);
    }

    // 1. فحص النفي الشامل الصريح للجملة
    final normalizedAll = _normalizeArabic(trimmed);
    if (_isCompleteNegation(normalizedAll)) {
      return ParsingResult(
        originalText: transcript,
        candidates: const [],
        unsupportedStatements: [trimmed],
        warnings: const ['تم رصد نفي صريح، لا توجد حركات مالية للحفظ'],
      );
    }

    // 2. معالجة التصحيح الذاتي المسبق للنص العام
    final textAfterPreCorrection = _applyPreCorrection(trimmed);

    // 3. تجزئة النص إلى بنود مستقلة (Clause Segmentation)
    final clauses = _segmentClauses(textAfterPreCorrection);
    final candidates = <ExtractionCandidate>[];
    final unsupported = <String>[];
    final warnings = <String>[];

    // تتبع حقبة العملة الموروثة بين الجمل المتتالية
    CurrencyEra? inheritedEra;

    var candidateIndex = 1;

    for (final rawClause in clauses) {
      if (rawClause.trim().isEmpty) continue;

      if (candidates.length >= 10) {
        warnings.add('تم الوصول للحد الأقصى للمرشحات (10 حركات) في تسجيل واحد');
        break;
      }

      final normalizedClause = _normalizeArabic(rawClause);

      // فحص النفي الخاص بالجملة
      if (_isClauseNegation(normalizedClause)) {
        unsupported.add(rawClause);
        continue;
      }

      // فحص الاستفسارات
      if (_isInquiry(normalizedClause)) {
        unsupported.add(rawClause);
        continue;
      }

      // فحص الالتزامات المستقبلية
      if (_isFutureObligation(normalizedClause)) {
        unsupported.add(rawClause);
        candidates.add(
          ExtractionCandidate(
            candidateId: 'cand_$candidateIndex',
            captureId: capId,
            rawFragment: rawClause.trim(),
            normalizedText: normalizedClause,
            intent: TransactionIntent.futureObligation,
            occurredAtUtc: context.nowLocal.toUtc(),
            reviewStatus: CandidateReviewStatus.needsReview,
            ambiguities: const [AmbiguityReason.futureObligation],
          ),
        );
        candidateIndex++;
        continue;
      }

      // فحص الديون والقروض (يُستخرج كمرشح مراجعة ديون في Script 04 مع حفظ قيد debtUnsupported لحماية الدفتر)
      if (_isDebtOrLoan(normalizedClause)) {
        unsupported.add(rawClause);
        final amtRes = _extractAmountAndEra(
          normalizedClause,
          inheritedEra: context.requireExplicitEraPerClause
              ? null
              : inheritedEra,
        );
        final contact = _extractDebtContact(rawClause, normalizedClause);

        candidates.add(
          ExtractionCandidate(
            candidateId: 'cand_$candidateIndex',
            captureId: capId,
            rawFragment: rawClause.trim(),
            normalizedText: normalizedClause,
            intent: TransactionIntent.debtUnsupported,
            amountNewSypQirsh: amtRes.amountNewSypQirsh,
            rawAmountText: amtRes.rawAmountText,
            enteredCurrencyEra: amtRes.detectedEra ?? CurrencyEra.newEra,
            contactName: contact,
            occurredAtUtc: context.nowLocal.toUtc(),
            reviewStatus: CandidateReviewStatus.needsReview,
            ambiguities: [
              AmbiguityReason.debtUnsupported,
              if (amtRes.isAmbiguousEra) AmbiguityReason.ambiguousEra,
              if (amtRes.amountNewSypQirsh == null)
                AmbiguityReason.missingAmount,
            ],
          ),
        );
        candidateIndex++;
        continue;
      }

      // فحص العملات غير المدعومة.
      if (_hasUnsupportedCurrency(normalizedClause)) {
        candidates.add(
          ExtractionCandidate(
            candidateId: 'cand_$candidateIndex',
            captureId: capId,
            rawFragment: rawClause.trim(),
            normalizedText: normalizedClause,
            intent: TransactionIntent.unknown,
            occurredAtUtc: context.nowLocal.toUtc(),
            reviewStatus: CandidateReviewStatus.needsReview,
            ambiguities: const [AmbiguityReason.unsupportedCurrency],
          ),
        );
        candidateIndex++;
        continue;
      }

      // فحص التصحيح الذاتي في نفس الجملة (Self-Correction)
      final effectiveClause = _applySelfCorrection(rawClause);
      final effectiveNormalized = _normalizeArabic(effectiveClause);

      // 4. استخراج المبلغ وحقبة العملة
      final amountResult = _extractAmountAndEra(
        effectiveNormalized,
        inheritedEra: context.requireExplicitEraPerClause ? null : inheritedEra,
        assumeNewSypForTypedDigits: context.assumeNewSypForTypedDigits,
        unspecifiedEraIsNew: context.unspecifiedEraIsNew,
      );

      if (amountResult.detectedEra != null &&
          amountResult.detectedEra != CurrencyEra.usd) {
        inheritedEra = amountResult.detectedEra;
      }

      // 5. استخراج نوع العملية والنية
      final correctedIntent = _detectIntentAndType(effectiveNormalized);
      final intentResult =
          effectiveClause != rawClause &&
              correctedIntent.intent == TransactionIntent.unknown
          ? _detectIntentAndType(normalizedClause)
          : correctedIntent;

      // 6. استخراج الحساب
      final currency =
          (amountResult.detectedEra ?? context.preferredCurrencyEra)
              .currencyCode;
      final matchingAccounts = context.activeAccounts
          .where((a) => a.currencyCode == currency)
          .toList();
      final accountResult = _detectAccounts(
        effectiveNormalized,
        matchingAccounts,
        defaultAccountId:
            matchingAccounts.any((a) => a.id == context.defaultAccountId)
            ? context.defaultAccountId
            : null,
        isTransfer: intentResult.intent == TransactionIntent.transfer,
      );

      // 7. استخراج التصنيف
      final categoryId = _detectCategory(
        effectiveNormalized,
        context.availableCategories,
        intentResult.intent,
      );

      // 8. استخراج التاريخ
      final dateResult = _detectDate(effectiveNormalized, context.nowLocal);

      // 9. بناء قائمة أسباب الالتباس
      final ambiguities = <AmbiguityReason>[];

      if (amountResult.amountNewSypQirsh == null) {
        ambiguities.add(AmbiguityReason.missingAmount);
      }
      if (amountResult.isAmbiguousEra) {
        ambiguities.add(AmbiguityReason.ambiguousEra);
      }

      if (intentResult.intent == TransactionIntent.unknown) {
        if (amountResult.amountNewSypQirsh != null) {
          ambiguities.add(AmbiguityReason.missingCategory);
        }
      }

      if (intentResult.intent == TransactionIntent.transfer) {
        if (accountResult.fromAccountId == null ||
            accountResult.toAccountId == null ||
            accountResult.fromAccountId == accountResult.toAccountId) {
          ambiguities.add(AmbiguityReason.transferNeedsDifferentAccounts);
        }
      } else {
        if (accountResult.fromAccountId == null) {
          ambiguities.add(AmbiguityReason.missingAccount);
        }
        if (categoryId == null &&
            intentResult.intent != TransactionIntent.unknown) {
          ambiguities.add(AmbiguityReason.missingCategory);
        }
      }

      final status = ambiguities.isEmpty
          ? CandidateReviewStatus.ready
          : CandidateReviewStatus.needsReview;

      candidates.add(
        ExtractionCandidate(
          candidateId: 'cand_$candidateIndex',
          captureId: capId,
          rawFragment: rawClause.trim(),
          normalizedText: effectiveNormalized,
          intent: intentResult.intent,
          transactionType: intentResult.type,
          amountNewSypQirsh: amountResult.amountNewSypQirsh,
          rawAmountText: amountResult.rawAmountText,
          enteredCurrencyEra:
              amountResult.detectedEra ??
              (amountResult.isAmbiguousEra
                  ? CurrencyEra.newEra
                  : context.preferredCurrencyEra),
          conversionRuleVersion: MoneyAmount.defaultConversionRuleVersion,
          accountId: accountResult.fromAccountId,
          toAccountId: accountResult.toAccountId,
          categoryId: categoryId,
          occurredAtUtc: dateResult.toUtc(),
          note: rawClause.trim(),
          reviewStatus: status,
          ambiguities: ambiguities,
        ),
      );

      candidateIndex++;
    }

    return ParsingResult(
      originalText: transcript,
      candidates: candidates,
      unsupportedStatements: unsupported,
      warnings: warnings,
    );
  }

  // =================== دوال التطبيع والتجزئة ===================

  /// تطبيع الحروف العربية للأشكال القياسية لتسهيل المطابقة الدلالية
  static String _normalizeArabic(String text) {
    var s = text.trim();
    // تحويل الأرقام المشرقية والفارسية إلى أرقام لاتينية
    const easternDigits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    const westernDigits = '01234567890123456789';
    for (var i = 0; i < easternDigits.length; i++) {
      s = s.replaceAll(easternDigits[i], westernDigits[i]);
    }

    // إزالة التشكيل والتطويل
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');

    // توحيد الهمزات والألف
    s = s.replaceAll(RegExp(r'[أإآ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');

    // توحيد الفواصل
    s = s.replaceAll('،', ',');
    s = s.replaceAll('٫', '.');
    s = s.replaceAll('٬', ',');

    return s.toLowerCase();
  }

  /// إزالة الجملة الملغاة عند رصد تصحيح صريح مسبق
  static String _applyPreCorrection(String text) {
    final correctionPattern = RegExp(
      r'(?:لا\s+مو|لا\s+بل|عفوا\s+بل|مو)\s+[^،,;\n]+[،,;\n]\s*',
      caseSensitive: false,
    );
    return text
        .replaceAll(correctionPattern, '')
        .replaceAll(
          RegExp(r'[،,؛;]\s*(?=(?:لا\s+)?(?:قصدي|أقصد|اقصد|لا بل)\s)'),
          ' ',
        );
  }

  /// تجزئة الجمل المعقدة إلى بنود محاسبية مستقلة مع الحفاظ على الأرقام المركبة
  static List<String> _segmentClauses(String text) {
    var clean = text.replaceAll(
      RegExp(r'(?<![0-9٠-٩۰-۹])[,،]|[,،](?![0-9٠-٩۰-۹])|[;\n]+'),
      ' | ',
    );

    // 1. التجزئة عند الكلمات الرابطة المستقلة: ثم، بعدين، وأيضاً
    clean = clean.replaceAll(
      RegExp(r'\s+(?:ثم|وبعدين|بعدين|وايضا|وأيضا)\s+', caseSensitive: false),
      ' | ',
    );

    const numberUnits = {
      'ميه',
      'مئه',
      'واحد',
      'تنين',
      'اثنين',
      'تلاته',
      'ثلاثه',
      'تلات',
      'ثلاث',
      'اربعه',
      'خمسه',
      'سته',
      'سبعه',
      'تمانيه',
      'ثمانيه',
      'تسعه',
      'الف',
      'الفين',
    };

    const numberTens = {
      'عشرين',
      'تلاتين',
      'ثلاثين',
      'اربعين',
      'خمسين',
      'ستين',
      'سبعين',
      'تمانين',
      'ثمانين',
      'تسعين',
      'خمسميه',
      'خمسمئه',
      'نص',
      'ربع',
    };

    // 2. تجزئة واو العطف الرابطة
    clean = clean.replaceAllMapped(
      RegExp(r'(\S+)\s+و\s*(\S+)', caseSensitive: false),
      (m) {
        final rawPrev = m.group(1)!;
        final rawNext = m.group(2)!;
        final prev = _normalizeArabic(rawPrev);
        final next = _normalizeArabic(rawNext);

        // إذا كان مركباً عددياً (مثل: مية وخمسين / ثلاثة وعشرين / خمسة وسبعين)
        if (numberUnits.contains(prev) && numberTens.contains(next)) {
          return '$rawPrev و $rawNext';
        }
        if (RegExp(r'^[0-9.,]+$').hasMatch(prev) &&
            RegExp(r'^[0-9]').hasMatch(next)) {
          return '$rawPrev و $rawNext';
        }

        // إذا كان البند التالي يبدأ بفعل أو تاريخ أو بند مالي جديد
        final isFinancialStart =
            next.startsWith('دفعت') ||
            next.startsWith('صرفت') ||
            next.startsWith('اشتريت') ||
            next.startsWith('قبضت') ||
            next.startsWith('استلمت') ||
            next.startsWith('حولت') ||
            next.startsWith('نقلت') ||
            next.startsWith('سلفت') ||
            next.startsWith('استلفت') ||
            next.startsWith('اليوم') ||
            next.startsWith('مبارح') ||
            next.startsWith('امس') ||
            next.startsWith('بكرا') ||
            next.startsWith('الف') ||
            next.startsWith('مليون') ||
            next == 'عشره' ||
            next == 'عشرين' ||
            next == 'ثلاثين' ||
            next == 'اربعين' ||
            next == 'خمسين' ||
            next == 'ميه' ||
            next == 'ميتين' ||
            RegExp(r'^[0-9]+').hasMatch(next) ||
            next == 'لحمه' ||
            next == 'خضره' ||
            next == 'بنزين';

        if (isFinancialStart) {
          return '$rawPrev | $rawNext';
        }

        return '$rawPrev و $rawNext';
      },
    );

    final rawSegments = clean.split('|');
    final result = <String>[];

    for (final seg in rawSegments) {
      final t = seg.trim();
      if (t.isNotEmpty) {
        result.add(t);
      }
    }

    return result.isEmpty ? [text] : result;
  }

  // =================== دوال كشف النوايا والحالات الخاصة ===================

  /// فحص النفي الشامل (مثل: ما صرفت شي، ما دفعت ولا ليرة)
  static bool _isCompleteNegation(String norm) {
    if (norm.contains('ما صرفت شي') ||
        norm.contains('ما دفعت شي') ||
        norm.contains('ما صرفت ولا ليره') ||
        norm.contains('ما صرفت ولا شي') ||
        norm.contains('ما قبضت شي') ||
        norm.contains('ما اشتريت شي')) {
      return true;
    }
    return false;
  }

  static bool _isClauseNegation(String norm) {
    return norm.contains('ما صرفت') ||
        norm.contains('ما دفعت') ||
        norm.contains('ما قبضت') ||
        norm.contains('ما اشتريت');
  }

  /// فحص الاستفسار
  static bool _isInquiry(String norm) {
    return norm.startsWith('ايش صرفت') ||
        norm.startsWith('شو صرفت') ||
        norm.startsWith('كم صرفت') ||
        norm.startsWith('شو معي') ||
        norm.startsWith('اديش معي') ||
        norm.startsWith('قديش معي') ||
        norm.contains('؟') ||
        norm.contains('?');
  }

  /// فحص الالتزام المستقبلي
  static bool _isFutureObligation(String norm) {
    if (norm.contains('لازم ادفع') ||
        norm.contains('بدي ادفع') ||
        norm.contains('بدي اشتري') ||
        norm.contains('لازم يندفع') ||
        norm.contains('ناوي ادفع') ||
        norm.contains('علي دفعه بكرا') ||
        (norm.contains('بكرا') &&
            (norm.contains('ادفع') || norm.contains('اشتري')))) {
      return true;
    }
    return false;
  }

  /// فحص عمليات الديون والقروض
  static bool _isDebtOrLoan(String norm) {
    return RegExp(r'(^|\s)سلفه(\s|$)').hasMatch(norm) ||
        norm.contains('سلفت') ||
        norm.contains('استلفت') ||
        norm.contains('دينت') ||
        norm.contains('استدنت') ||
        norm.contains('قرض') ||
        norm.contains('سددت القرض') ||
        norm.contains('علي لاحمد') ||
        norm.contains('الي عند') ||
        norm.contains('من الدين') ||
        norm.contains('الدين') ||
        norm.contains('رجعلي') ||
        norm.contains('سدد الدين');
  }

  /// استخراج اسم الشخص أو الجهة المعنية بالدين من العبارة المنطوقة
  static String? _extractDebtContact(String raw, String norm) {
    final lendMatch = RegExp(r'(?:سلفت|دينت)\s+([^\s\d،,]+)').firstMatch(raw);
    if (lendMatch != null) return lendMatch.group(1);

    final borrowMatch = RegExp(
      r'(?:استلفت|تداينت|استدنت)\s+من\s+([^\s\d،,]+)',
    ).firstMatch(raw);
    if (borrowMatch != null) return borrowMatch.group(1);

    final returnMatch1 = RegExp(r'([^\s\d،,]+)\s+رجعلي').firstMatch(raw);
    if (returnMatch1 != null) return returnMatch1.group(1);

    final returnMatch2 = RegExp(r'رجعلي\s+([^\s\d،,]+)').firstMatch(raw);
    if (returnMatch2 != null) return returnMatch2.group(1);

    final toMatch = RegExp(
      r'(?:علي|الي)\s+(?:ل|عند)\s*([^\s\d،,]+)',
    ).firstMatch(raw);
    if (toMatch != null) return toMatch.group(1);

    return null;
  }

  /// فحص العملات غير المدعومة في حساب الليرة السورية
  static bool _hasUnsupportedCurrency(String norm) {
    return norm.contains('يورو') ||
        RegExp(r'[€£₺¥﷼]').hasMatch(norm) ||
        RegExp(
          r'\b(?:eur|try|gbp|sar|aed)\b',
          caseSensitive: false,
        ).hasMatch(norm) ||
        norm.contains('ريال') ||
        norm.contains('درهم') ||
        norm.contains('ليره تركي');
  }

  /// معالجة التصحيح الذاتي في الجملة (مثل: لا مو 30 ألف، 20 ألف / دفعت 10.. لا 5 آلاف)
  static String _applySelfCorrection(String clause) {
    final correctionPattern = RegExp(
      r'(?:^|[\s،,])(?:(?:لا\s+)?(?:قصدي|أقصد|اقصد)|لا\s+بل|عفوا\s+بل|لا(?!\s+مو)|مو)\s+(.+)$',
      caseSensitive: false,
    );
    final match = correctionPattern.firstMatch(clause);
    if (match != null && match.group(1) != null) {
      final afterCorrection = match.group(1)!.trim();
      if (afterCorrection.isNotEmpty) {
        return afterCorrection;
      }
    }
    return clause;
  }

  // =================== كشف النية والنوع ===================

  static ({TransactionIntent intent, TransactionType? type})
  _detectIntentAndType(String norm) {
    if (_hasTerm(norm, const ['حولت', 'نقلت', 'تحويل', 'نقل من'])) {
      return (
        intent: TransactionIntent.transfer,
        type: TransactionType.transfer,
      );
    }
    if (_hasTerm(norm, const [
      'قبضت',
      'استلمت',
      'اجاني',
      'جاني',
      'ربحت',
      'اخدت',
      'اخذت',
    ])) {
      return (intent: TransactionIntent.income, type: TransactionType.income);
    }
    if (_hasTerm(norm, const ['صرفت', 'دفعت', 'اشتريت', 'طلعت مني'])) {
      return (intent: TransactionIntent.expense, type: TransactionType.expense);
    }
    if (_hasTerm(norm, const ['راتب', 'مكافاه', 'دخل'])) {
      return (intent: TransactionIntent.income, type: TransactionType.income);
    }
    if (_hasTerm(norm, const [
      'حساب',
      'حق',
      'اكل',
      'طعام',
      'مواصلات',
      'بنزين',
      'تكسي',
      'تاكسي',
      'سرفيس',
      'سيرفيس',
      'خضره',
      'لحمه',
      'ثياب',
      'لبس',
      'فواتير',
    ])) {
      return (intent: TransactionIntent.expense, type: TransactionType.expense);
    }
    return (intent: TransactionIntent.unknown, type: null);
  }

  // =================== استخراج المبالغ والعملات ===================

  static ({
    int? amountNewSypQirsh,
    String? rawAmountText,
    CurrencyEra? detectedEra,
    bool isAmbiguousEra,
  })
  _extractAmountAndEra(
    String normClause, {
    CurrencyEra? inheritedEra,
    bool assumeNewSypForTypedDigits = false,
    bool unspecifiedEraIsNew = false,
  }) {
    final text = normClause.replaceAll(
      RegExp(r'قبل (?:يومين|(?:تلات|ثلاث) ايام)'),
      ' ',
    );
    final numericPattern = RegExp(
      r'(?<![0-9.])([+−-]?(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?)(?:\s*(مليون|تالاف|تلاف|الاف|الف)(?![\u0621-\u064A]))?',
    );
    final numeric = numericPattern.allMatches(text).toList();
    final spoken = _findSpokenNumbers(
      text.replaceAllMapped(numericPattern, (m) => ' ' * m[0]!.length),
    );
    if (numeric.length + spoken.length != 1) {
      return (
        amountNewSypQirsh: null,
        rawAmountText: null,
        detectedEra: null,
        isAmbiguousEra: true,
      );
    }
    final explicit = numeric.firstOrNull;
    final end = explicit?.end ?? spoken.single.end;
    final suffix = text.substring(end);
    final eraMarker = RegExp(
      r'^\s*(?:ليره\s+(?:سوريه\s+)?)?(قديمه?|بالقديم|جديده?|بالجديد|[جق])(?![\u0621-\u064A0-9])',
    );
    final marker = eraMarker.firstMatch(suffix);
    final conflict =
        marker != null && eraMarker.hasMatch(suffix.substring(marker.end));
    final era =
        RegExp(r'دولار|\busd\b|\$', caseSensitive: false).hasMatch(normClause)
        ? CurrencyEra.usd
        : conflict
        ? null
        : switch (marker?.group(1)) {
            'قديم' || 'قديمه' || 'بالقديم' || 'ق' => CurrencyEra.oldEra,
            'جديد' || 'جديده' || 'بالجديد' || 'ج' => CurrencyEra.newEra,
            _ =>
              explicit != null &&
                      explicit.group(2) == null &&
                      assumeNewSypForTypedDigits
                  ? CurrencyEra.newEra
                  : inheritedEra ??
                        (unspecifiedEraIsNew ? CurrencyEra.newEra : null),
          };
    final unit = era == CurrencyEra.oldEra
        ? MoneyAmount.qirshPerOldSyp
        : MoneyAmount.qirshPerNewSyp;
    int? qirsh;
    String? rawAmountText;
    if (explicit != null) {
      final number = explicit.group(1)!.replaceAll(',', '');
      final fraction = number.split('.').last;
      final scale = number.contains('.')
          ? BigInt.from(10).pow(fraction.length)
          : BigInt.one;
      final multiplier = switch (explicit.group(2)) {
        'مليون' || 'مليونين' => 1000000,
        null => 1,
        _ => 1000,
      };
      final digits = BigInt.tryParse(
        number.replaceAll('.', '').replaceAll('−', '-'),
      );
      if (digits != null && digits > BigInt.zero) {
        final scaled = digits * BigInt.from(multiplier * unit);
        final quotient = scaled ~/ scale;
        if (scaled % scale == BigInt.zero &&
            quotient <= BigInt.from(MoneyAmount.maxSafeQirsh)) {
          qirsh = quotient.toInt();
          rawAmountText = explicit.group(0)!.trim();
        }
      }
    } else {
      final phrase = spoken.single;
      rawAmountText = phrase.rawText;
      if (phrase.amount > 0 &&
          phrase.amount <= MoneyAmount.maxSafeQirsh ~/ unit) {
        qirsh = phrase.amount * unit;
      } else if (phrase.amount == 0 &&
          (era == CurrencyEra.newEra || era == CurrencyEra.usd)) {
        qirsh = 50;
      }
    }
    return (
      amountNewSypQirsh: qirsh,
      rawAmountText: rawAmountText,
      detectedEra: era,
      isAmbiguousEra: era == null,
    );
  }

  static List<({int amount, String rawText, int end})> _findSpokenNumbers(
    String text,
  ) {
    final units = <String, int>{
      'واحد': 1,
      'تنين': 2,
      'اثنين': 2,
      'تلاته': 3,
      'ثلاثه': 3,
      'تلات': 3,
      'ثلاث': 3,
      'اربعه': 4,
      'اربع': 4,
      'خمسه': 5,
      'خمس': 5,
      'سته': 6,
      'ست': 6,
      'سبعه': 7,
      'سبع': 7,
      'تمانيه': 8,
      'ثمانيه': 8,
      'تمان': 8,
      'ثمان': 8,
      'تسعه': 9,
      'تسع': 9,
      'عشره': 10,
      'عشر': 10,
      'حدعش': 11,
      'طنعش': 12,
      'تلاتعش': 13,
      'اربعطعش': 14,
      'خمسطعش': 15,
      'ستطعش': 16,
      'سبعتعش': 17,
      'تمنتعش': 18,
      'تسعتعش': 19,
    };

    final tens = <String, int>{
      'عشرين': 20,
      'تلاتين': 30,
      'ثلاثين': 30,
      'اربعين': 40,
      'خمسين': 50,
      'ستين': 60,
      'سبعين': 70,
      'تمانين': 80,
      'ثمانين': 80,
      'تسعين': 90,
    };

    final hundreds = <String, int>{
      'ميه': 100,
      'مئه': 100,
      'ميتين': 200,
      'مئتين': 200,
      'تلتاميه': 300,
      'ثلاثميه': 300,
      'ثلاثمئه': 300,
      'اربعميه': 400,
      'خمسميه': 500,
      'خمسمئه': 500,
      'ستميه': 600,
      'سبعميه': 700,
      'تمنميه': 800,
      'ثمانميه': 800,
      'ثمانمئه': 800,
      'تسعميه': 900,
    };

    final values = {...units, ...tens, ...hundreds};
    const scales = {
      'الف': 1000,
      'الاف': 1000,
      'تالاف': 1000,
      'تلاف': 1000,
      'مليون': 1000000,
    };
    const duals = {'الفين': 2000, 'مليونين': 2000000};
    final words = [...values.keys, ...scales.keys, ...duals.keys].join('|');
    final token = '(?:[وفبل]?(?:$words))(?![\\u0621-\\u064A0-9])';
    final number = RegExp(
      '(?<![\\u0621-\\u064A0-9])(?:'
      r'(?:نص|نصف|ربع)\s+مليون(?![\u0621-\u064A0-9])|'
      r'(?:نص|نصف)(?=\s+ليره)|'
      '$token(?:\\s+(?:و\\s*)?$token)*)',
    );
    return number.allMatches(text).map((match) {
      final phrase = match[0]!;
      if (phrase == 'نص' || phrase == 'نصف') {
        return (amount: 0, rawText: phrase, end: match.end);
      }
      if (phrase.endsWith(' مليون') &&
          (phrase.startsWith('نص') || phrase.startsWith('ربع'))) {
        return (
          amount: phrase.startsWith('ربع') ? 250000 : 500000,
          rawText: phrase,
          end: match.end,
        );
      }
      var total = 0;
      var subtotal = 0;
      final tiers = <int>{};
      var previousScale = 1000001;
      for (final part in phrase.split(RegExp(r'\s+'))) {
        if (part == 'و') continue;
        final word =
            values.containsKey(part) ||
                scales.containsKey(part) ||
                duals.containsKey(part)
            ? part
            : part.substring(1);
        final scale = scales[word];
        final dual = duals[word];
        if (scale != null && scale < previousScale) {
          total += (subtotal == 0 ? 1 : subtotal) * scale;
          subtotal = 0;
          previousScale = scale;
          tiers.clear();
        } else if (dual != null && subtotal == 0 && dual ~/ 2 < previousScale) {
          total += dual;
          previousScale = dual ~/ 2;
        } else {
          final value = values[word];
          if (value == null || !tiers.add(value >= 100 ? 100 : value ~/ 10)) {
            return (amount: -1, rawText: phrase, end: match.end);
          }
          subtotal += value;
        }
      }
      return (amount: total + subtotal, rawText: phrase, end: match.end);
    }).toList();
  }

  // =================== كشف الحسابات والتصنيفات والتواريخ ===================

  static ({String? fromAccountId, String? toAccountId}) _detectAccounts(
    String norm,
    List<FinancialAccount> accounts, {
    String? defaultAccountId,
    required bool isTransfer,
  }) {
    if (accounts.isEmpty) {
      return (fromAccountId: defaultAccountId, toAccountId: null);
    }

    if (isTransfer) {
      FinancialAccount? fromAcc;
      FinancialAccount? toAcc;

      for (final acc in accounts) {
        final accNorm = _normalizeArabic(acc.name);
        if (norm.contains('من $accNorm') || norm.contains('من ال$accNorm')) {
          fromAcc = acc;
        } else if (norm.contains('الي $accNorm') ||
            norm.contains('الى $accNorm') ||
            norm.contains('لـ$accNorm') ||
            norm.contains('ل$accNorm')) {
          toAcc = acc;
        }
      }

      if (fromAcc == null) {
        if (norm.contains('من كاش') ||
            norm.contains('من الكاش') ||
            norm.contains('من نقدي')) {
          fromAcc = accounts
              .where((a) => a.type == AccountType.cash)
              .singleOrNull;
        }
      }
      if (toAcc == null) {
        if (norm.contains('محفظه') ||
            norm.contains('سيريتل') ||
            norm.contains('شام كاش')) {
          toAcc = accounts
              .where((a) => a.type == AccountType.wallet)
              .singleOrNull;
        }
      }

      return (fromAccountId: fromAcc?.id, toAccountId: toAcc?.id);
    } else {
      FinancialAccount? matchedAcc;
      for (final acc in accounts) {
        final accNorm = _normalizeArabic(acc.name);
        if (norm.contains(accNorm)) {
          matchedAcc = acc;
          break;
        }
      }

      if (matchedAcc == null) {
        if (norm.contains('كاش') ||
            norm.contains('نقدي') ||
            norm.contains('جيبتي')) {
          matchedAcc = accounts.firstWhere(
            (a) => a.type == AccountType.cash,
            orElse: () => accounts.first,
          );
        } else if (norm.contains('محفظه') ||
            norm.contains('سيريتل كاش') ||
            norm.contains('شام كاش')) {
          matchedAcc = accounts.firstWhere(
            (a) => a.type == AccountType.wallet,
            orElse: () => accounts.first,
          );
        } else if (norm.contains('بنك') || norm.contains('بطاقه')) {
          matchedAcc = accounts.firstWhere(
            (a) => a.type == AccountType.other,
            orElse: () => accounts.first,
          );
        }
      }

      return (
        fromAccountId: matchedAcc?.id ?? defaultAccountId ?? accounts.first.id,
        toAccountId: null,
      );
    }
  }

  static String? _detectCategory(
    String norm,
    List<Category> categories,
    TransactionIntent intent,
  ) {
    if (intent == TransactionIntent.transfer) return null;
    final matchingCategories = categories.where(
      (category) =>
          !category.archived &&
          switch (intent) {
            TransactionIntent.expense => category.kind == CategoryKind.expense,
            TransactionIntent.income => category.kind == CategoryKind.income,
            _ => true,
          },
    );

    for (final cat in matchingCategories) {
      final catNorm = _normalizeArabic(cat.name);
      if (catNorm.isNotEmpty && _hasTerm(norm, [catNorm])) return cat.id;
    }

    if (_hasTerm(norm, const [
      'مواصلات',
      'بنزين',
      'مازوت',
      'تكسي',
      'تاكسي',
      'سرفيس',
      'سيرفيس',
      'باص',
      'كراج',
    ])) {
      return matchingCategories
          .where(
            (cat) => cat.id == 'cat_transport' || cat.name.contains('مواصلات'),
          )
          .firstOrNull
          ?.id;
    }

    if (_hasTerm(norm, const [
      'قهوه',
      'شاي',
      'اكل',
      'طعام',
      'خضره',
      'لحمه',
      'فواكه',
      'خبز',
      'ماركت',
      'دكان',
      'غدا',
      'غذاء',
      'شاورما',
      'مطعم',
    ])) {
      return matchingCategories
          .where((cat) => cat.id == 'cat_food' || cat.name.contains('طعام'))
          .firstOrNull
          ?.id;
    }

    if (_hasTerm(norm, const ['تسوق', 'شراء', 'لبس', 'ثياب', 'اواعي'])) {
      return matchingCategories
          .where((cat) => cat.id == 'cat_shopping' || cat.name.contains('تسوق'))
          .firstOrNull
          ?.id;
    }

    if (_hasTerm(norm, const [
      'فواتير',
      'كهربا',
      'كهرباء',
      'نت',
      'انترنت',
      'رصيد',
      'اجار',
    ])) {
      return matchingCategories
          .where((cat) => cat.id == 'cat_bills' || cat.name.contains('فواتير'))
          .firstOrNull
          ?.id;
    }

    if (_hasTerm(norm, const ['صحه', 'دوا', 'صيدليه', 'طبيب', 'دكتور'])) {
      return matchingCategories
          .where((cat) => cat.id == 'cat_health' || cat.name.contains('صحة'))
          .firstOrNull
          ?.id;
    }

    if (_hasTerm(norm, const [
      'راتب',
      'شغل',
      'عمل',
      'تصميم',
      'برمجه',
      'مبيعات',
    ])) {
      return matchingCategories
          .where(
            (cat) =>
                cat.id == 'cat_salary' ||
                cat.name.contains('راتب') ||
                cat.name.contains('دخل'),
          )
          .firstOrNull
          ?.id;
    }

    return null;
  }

  static bool _hasTerm(String text, List<String> terms) {
    final alternatives = terms
        .map(
          (term) =>
              '${term.length <= 2 ? '(?:ال|بال|لل)?' : '(?:ال|بال|لل|ب|ل)?'}${RegExp.escape(term)}',
        )
        .join('|');
    return RegExp(
      '(?<![\\u0621-\\u064A])(?:$alternatives)(?![\\u0621-\\u064A])',
    ).hasMatch(text);
  }

  static DateTime _detectDate(String norm, DateTime nowLocal) {
    if (norm.contains('اول مبارح') || norm.contains('قبل يومين')) {
      return nowLocal.subtract(const Duration(days: 2));
    }
    if (norm.contains('قبل تلات ايام') || norm.contains('قبل ثلاث ايام')) {
      return nowLocal.subtract(const Duration(days: 3));
    }
    if (norm.contains('مبارح') || norm.contains('امس')) {
      return nowLocal.subtract(const Duration(days: 1));
    }
    if (norm.contains('السبت الماضي')) {
      var d = nowLocal.subtract(const Duration(days: 1));
      while (d.weekday != DateTime.saturday) {
        d = d.subtract(const Duration(days: 1));
      }
      return d;
    }

    return nowLocal;
  }
}
