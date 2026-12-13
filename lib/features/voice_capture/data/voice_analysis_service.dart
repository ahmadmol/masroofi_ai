import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../accounts/domain/financial_account.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/arabic_financial_parser.dart';
import '../domain/extraction_candidate.dart';
import 'gemini_client.dart';

/// مصدر التحليل الذي أنتج المرشحات.
enum AnalysisSource {
  ai('الذكاء الاصطناعي'),
  local('المحلل المحلي');

  const AnalysisSource(this.label);
  final String label;
}

/// سياق التحليل: الوقت والحسابات والتصنيفات المتاحة.
class VoiceAnalysisContext {
  const VoiceAnalysisContext({
    required this.captureId,
    required this.nowLocal,
    required this.accounts,
    required this.categories,
    this.defaultAccountId,
    this.apiKey,
    this.model = 'gemini-3.5-flash-lite',
  });

  final String captureId;
  final DateTime nowLocal;
  final List<FinancialAccount> accounts;
  final List<Category> categories;
  final String? defaultAccountId;
  final String? apiKey;
  final String model;

  bool get hasAi => (apiKey ?? '').trim().isNotEmpty;
}

class VoiceAnalysisResult {
  const VoiceAnalysisResult({
    required this.transcript,
    required this.candidates,
    required this.source,
    this.notice,
  });

  final String transcript;
  final List<ExtractionCandidate> candidates;
  final AnalysisSource source;

  /// ملاحظة للمستخدم (مثلاً: تم الرجوع للمحلل المحلي لأن الشبكة غير متاحة).
  final String? notice;
}

final geminiClientProvider = Provider<GeminiClient>((ref) {
  final client = GeminiClient();
  ref.onDispose(client.close);
  return client;
});

final localFinancialParserProvider = Provider<ArabicFinancialParser>(
  (_) => const DeterministicArabicFinancialParser(),
);

final voiceAnalysisServiceProvider = Provider<VoiceAnalysisService>(
  (ref) => VoiceAnalysisService(
    client: ref.watch(geminiClientProvider),
    localParser: ref.watch(localFinancialParserProvider),
  ),
);

/// يحوّل الكلام (صوتاً أو نصاً) إلى حركات مالية مرشحة للمراجعة.
///
/// 1. صوت + مفتاح ← Gemini يفرّغ ويحلل في طلب واحد.
/// 2. نص + مفتاح ← Gemini يحلل النص، ومع أي فشل ← المحلل المحلي.
/// 3. نص بلا مفتاح ← المحلل المحلي القطعي (يعمل دون إنترنت).
class VoiceAnalysisService {
  VoiceAnalysisService({required this.client, required this.localParser});

  final GeminiClient client;
  final ArabicFinancialParser localParser;
  static const _uuid = Uuid();

  /// تحليل ملف صوتي مباشرة عبر Gemini. يرمي [AiFailure] عند الفشل.
  Future<VoiceAnalysisResult> analyzeAudio(
    String filePath,
    VoiceAnalysisContext ctx, {
    String mimeType = 'audio/wav',
  }) async {
    if (!ctx.hasAi) throw const AiMissingKey();
    final bytes = await File(filePath).readAsBytes();
    final json = await client.generateJson(
      apiKey: ctx.apiKey!,
      model: ctx.model,
      systemInstruction: buildSystemPrompt(ctx),
      parts: [
        const AiTextPart(
          'فرّغ هذا التسجيل حرفياً بالعربية ثم استخرج منه الحركات المالية.',
        ),
        AiAudioPart(bytes: bytes, mimeType: mimeType),
      ],
      schema: responseSchema,
    );
    return _fromJson(json, ctx, fallbackTranscript: '');
  }

  /// تحليل نص (من التعرف المباشر أو الكتابة). لا يرمي أبداً.
  Future<VoiceAnalysisResult> analyzeText(
    String text,
    VoiceAnalysisContext ctx,
  ) async {
    final cleaned = stripStopWords(text);
    if (ctx.hasAi && cleaned.trim().isNotEmpty) {
      try {
        final json = await client.generateJson(
          apiKey: ctx.apiKey!,
          model: ctx.model,
          systemInstruction: buildSystemPrompt(ctx),
          parts: [AiTextPart('النص المنطوق:\n$cleaned')],
          schema: responseSchema,
        );
        final result = _fromJson(json, ctx, fallbackTranscript: cleaned);
        if (result.candidates.isNotEmpty) return result;
        final local = analyzeLocally(cleaned, ctx);
        return local.candidates.isEmpty ? result : local;
      } on AiFailure catch (e) {
        final local = analyzeLocally(cleaned, ctx);
        return VoiceAnalysisResult(
          transcript: local.transcript,
          candidates: local.candidates,
          source: AnalysisSource.local,
          notice: '${e.message} استُخدم المحلل المحلي.',
        );
      }
    }
    return analyzeLocally(cleaned, ctx);
  }

  /// المحلل المحلي القطعي — دون إنترنت.
  VoiceAnalysisResult analyzeLocally(String text, VoiceAnalysisContext ctx) {
    final parsed = localParser.parse(
      text,
      ParsingContext(
        nowLocal: ctx.nowLocal,
        assumeNewSypForTypedDigits: true,
        unspecifiedEraIsNew: true,
        activeAccounts: ctx.accounts,
        defaultAccountId: ctx.defaultAccountId,
        availableCategories: ctx.categories,
      ),
      captureId: ctx.captureId,
    );
    final candidates = [
      for (final c in parsed.candidates)
        _withDefaults(c.copyWith(candidateId: _uuid.v4()), ctx),
    ];
    return VoiceAnalysisResult(
      transcript: text,
      candidates: candidates,
      source: AnalysisSource.local,
    );
  }

  // ───────────────────────────── التعليمات ─────────────────────────────

  static String buildSystemPrompt(VoiceAnalysisContext ctx) {
    final expense = ctx.categories
        .where((c) => c.kind == CategoryKind.expense && !c.archived)
        .map((c) => '- ${c.id}: ${c.name}')
        .join('\n');
    final income = ctx.categories
        .where((c) => c.kind == CategoryKind.income && !c.archived)
        .map((c) => '- ${c.id}: ${c.name}')
        .join('\n');
    final accounts = ctx.accounts
        .map(
          (a) =>
              '- ${a.id}: ${a.name} (${a.type.displayName} · ${a.currencyCode})'
              '${a.id == ctx.defaultAccountId ? ' [افتراضي]' : ''}',
        )
        .join('\n');
    final d = ctx.nowLocal;
    final today =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    return '''
أنت محاسب شخصي ذكي داخل تطبيق «مصروفي» لمستخدم سوري. تستقبل كلاماً عامياً سورياً (شامي/حلبي/حمصي...) أو نصاً، وتستخرج منه الحركات المالية بدقة.

التاريخ اليوم: $today

## القواعد
1. افصل كل عملية مالية مستقلة في عنصر خاص (مثال: «دفعت تكسي 15 ألف وأكلت شاورما بعشرة» = عنصران).
2. type:
   - expense: دفعت، صرفت، اشتريت، أكلت، عبيت، حاسبت، دفعت فاتورة، أعطيت...
   - income: قبضت، استلمت راتب، إجاني، ربحت، حولولي، أخدت أو أخذت مبلغاً، أخدت مكافأة...
   - transfer: نقلت/حولت مصاري بين حساباتي (من الكاش للمحفظة مثلاً).
   - debt: استدنت، دينت فلان، سلفة، قرض، رجعلي فلان دين (لا تحسبها مصروفاً).
3. amount: الرقم كما قاله المستخدم بالأرقام دون أي تحويل للعملة.
   أمثلة: «ميتين ألف»=200000، «ألف وخمسمية»=1500، «ربع مليون»=250000، «نص مليون»=500000، «مليون ونص»=1500000، «خمس تلاف»=5000، «عشرة»=10، «مية وخمسين»=150، «تلت تلاف»=3000.
4. era (حقبة الليرة السورية عند ذكرها):
   - "old" فقط إذا قال صراحة: قديم/قديمة/بالقديم/عالقديم.
   - "new" إذا قال: جديد/جديدة/بالجديد.
   - "unspecified" إذا لم يذكر شيئاً. لا تخمّن ولا تحوّل الرقم أبداً.
5. currency: "SYP" افتراضياً، و"USD" عند ذكر الدولار. اكتب رمز أي عملة أخرى (EUR, TRY...) إذا ذُكرت حتى يرفضها التطبيق. عند ذكر ليرة قديمة أرجع era: "old" حتى يرفضها التطبيق.
6. category_id: اختر الأنسب من القوائم أدناه حسب نوع العملية. فضّل اسماً يطابق الكلمة المنطوقة حرفياً إذا كان ضمن تصنيفات المستخدم. إذا لم يناسب شيء اختر «أخرى» من نفس النوع. للتحويل والدين اجعله null.
   أمثلة: تكسي/سرفيس/باص/بنزين/مازوت للسيارة → مواصلات. أكل/خبز/خضرة/شاورما/مطعم/قهوة/سمانة → طعام. دخان/سجاير/معسل → مصاريف أخرى (أو تصنيف تدخين إن وجد). دوا/صيدلية/دكتور → صحة. كهربا/مي/أمبيرات/إيجار/غاز → سكن وفواتير. رصيد/باقة/نت → اتصالات.
7. account_id / to_account_id: فقط إذا ذكر الحساب صراحة (كاش، المحفظة، شام كاش، البنك...). وإلا null.
8. day_offset: 0 لليوم، -1 لـ«مبارح/البارحة»، -2 لـ«أول مبارح/قبل يومين»، وهكذا.
9. note: وصف عربي قصير وواضح للعملية (مثل: «تكسي للشغل»، «سندويشة شاورما»، «فاتورة كهربا»). لا تكرر المبلغ.
10. التصحيح: «لا قصدي/لا لا/بالأصح» يلغي القيمة السابقة ويعتمد الجديدة.
11. تجاهل كلمات الإنهاء والحشو مثل: خلص، خلاص، وقف، ستوب، stop، بس هيك، يعني، هلق.
12. النفي («ما دفعت شي») أو الأسئلة («قديش صرفت؟») ليست حركات: أرجع items فارغة.
13. transcript: النص المنطوق حرفياً بالعربية كما سمعته (أو النص المعطى).
14. confidence: من 0 إلى 1 حسب وضوح المبلغ والنوع.

## تصنيفات المصاريف
$expense

## تصنيفات الدخل
$income

## الحسابات
$accounts
''';
  }

  static const Map<String, Object?> responseSchema = {
    'type': 'object',
    'properties': {
      'transcript': {'type': 'string'},
      'items': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'type': {
              'type': 'string',
              'enum': ['expense', 'income', 'transfer', 'debt'],
            },
            'amount': {'type': 'number'},
            'era': {
              'type': 'string',
              'enum': ['old', 'new', 'unspecified'],
            },
            'currency': {'type': 'string'},
            'category_id': {
              'type': ['string', 'null'],
            },
            'account_id': {
              'type': ['string', 'null'],
            },
            'to_account_id': {
              'type': ['string', 'null'],
            },
            'day_offset': {'type': 'integer'},
            'note': {'type': 'string'},
            'confidence': {'type': 'number'},
          },
          'required': ['type', 'amount', 'era', 'note'],
        },
      },
    },
    'required': ['transcript', 'items'],
  };

  // ───────────────────────────── التحويل ─────────────────────────────

  VoiceAnalysisResult _fromJson(
    Map<String, dynamic> json,
    VoiceAnalysisContext ctx, {
    required String fallbackTranscript,
  }) {
    final transcript = stripStopWords(
      (json['transcript'] as String?)?.trim().isNotEmpty == true
          ? json['transcript'] as String
          : fallbackTranscript,
    );
    final items = (json['items'] as List?) ?? const [];
    final candidates = <ExtractionCandidate>[];
    for (final raw in items.take(10)) {
      if (raw is! Map) continue;
      candidates.add(mapItem(Map<String, dynamic>.from(raw), ctx));
    }
    return VoiceAnalysisResult(
      transcript: transcript,
      candidates: candidates,
      source: AnalysisSource.ai,
    );
  }

  /// تحويل عنصر JSON واحد إلى مرشح قابل للمراجعة (عام للاختبار).
  ExtractionCandidate mapItem(
    Map<String, dynamic> item,
    VoiceAnalysisContext ctx,
  ) {
    final typeCode = item['type'] as String?;
    final note = (item['note'] as String?)?.trim();
    final currency = ((item['currency'] as String?) ?? 'SYP').toUpperCase();
    final eraCode = item['era'] as String?;
    final era = currency == 'USD'
        ? CurrencyEra.usd
        : eraCode == 'old'
        ? CurrencyEra.oldEra
        : CurrencyEra.newEra;
    final amountNum = item['amount'];
    final amount = amountNum is num ? amountNum : num.tryParse('$amountNum');

    int? qirsh;
    if (amount != null && amount > 0) {
      final unit = era == CurrencyEra.oldEra
          ? MoneyAmount.qirshPerOldSyp
          : MoneyAmount.qirshPerNewSyp;
      final value = (amount * unit).round();
      if (value > 0 && value <= MoneyAmount.maxSafeQirsh) qirsh = value;
    }

    final dayOffset = (item['day_offset'] as num?)?.toInt() ?? 0;
    final occurred = ctx.nowLocal
        .add(Duration(days: dayOffset.clamp(-60, 0)))
        .toUtc();

    final rawAmountText = amount == null
        ? null
        : '${_fmt(amount)}${era == CurrencyEra.oldEra
              ? ' قديمة'
              : eraCode == 'new'
              ? ' جديدة'
              : ''}';

    final base = ExtractionCandidate(
      candidateId: _uuid.v4(),
      captureId: ctx.captureId,
      rawFragment: note ?? rawAmountText ?? '',
      normalizedText: note ?? '',
      intent: TransactionIntent.unknown,
      amountNewSypQirsh: qirsh,
      rawAmountText: rawAmountText,
      enteredCurrencyEra: era,
      occurredAtUtc: occurred,
      note: note,
    );

    if (!const {'SYP', 'USD', 'ل.س', ''}.contains(currency)) {
      return base.copyWith(
        intent: TransactionIntent.unknown,
        ambiguities: const [AmbiguityReason.unsupportedCurrency],
        reviewStatus: CandidateReviewStatus.needsReview,
      );
    }

    if (typeCode == 'debt') {
      return base.copyWith(
        intent: TransactionIntent.debtUnsupported,
        ambiguities: const [AmbiguityReason.debtUnsupported],
        reviewStatus: CandidateReviewStatus.needsReview,
      );
    }

    final type = switch (typeCode) {
      'income' => TransactionType.income,
      'transfer' => TransactionType.transfer,
      _ => TransactionType.expense,
    };
    final intent = switch (type) {
      TransactionType.income => TransactionIntent.income,
      TransactionType.transfer => TransactionIntent.transfer,
      TransactionType.expense => TransactionIntent.expense,
    };

    final validAccounts = {
      for (final a in ctx.accounts)
        if (a.currencyCode == era.currencyCode) a.id,
    };
    String? account = item['account_id'] as String?;
    if (!validAccounts.contains(account)) account = null;
    String? toAccount = item['to_account_id'] as String?;
    if (!validAccounts.contains(toAccount)) toAccount = null;

    String? categoryId;
    if (type != TransactionType.transfer) {
      final kind = type == TransactionType.income
          ? CategoryKind.income
          : CategoryKind.expense;
      final requested = item['category_id'] as String?;
      final match = ctx.categories.where(
        (c) => c.id == requested && c.kind == kind && !c.archived,
      );
      categoryId = match.isNotEmpty
          ? match.first.id
          : _otherCategory(ctx, kind);
    }

    return _withDefaults(
      base.copyWith(
        intent: intent,
        transactionType: type,
        accountId: account,
        toAccountId: toAccount,
        categoryId: categoryId,
      ),
      ctx,
    );
  }

  /// يملأ الحساب الافتراضي ويعيد حساب أسباب الالتباس وحالة الجاهزية.
  ExtractionCandidate _withDefaults(
    ExtractionCandidate c,
    VoiceAnalysisContext ctx,
  ) {
    if (c.enteredCurrencyEra == CurrencyEra.oldEra) {
      return c.copyWith(
        intent: TransactionIntent.unknown,
        ambiguities: const [AmbiguityReason.unsupportedCurrency],
        reviewStatus: CandidateReviewStatus.needsReview,
      );
    }
    if (c.intent != TransactionIntent.expense &&
        c.intent != TransactionIntent.income &&
        c.intent != TransactionIntent.transfer) {
      return c;
    }
    var candidate = c;
    final accounts = ctx.accounts
        .where((a) => a.currencyCode == c.enteredCurrencyEra.currencyCode)
        .toList();
    if ((candidate.accountId ?? '').isEmpty && accounts.isNotEmpty) {
      final preferred = accounts
          .where((a) => a.id == ctx.defaultAccountId)
          .firstOrNull;
      candidate = candidate.copyWith(
        accountId: (preferred ?? accounts.first).id,
      );
    }
    if (candidate.transactionType == TransactionType.transfer &&
        (candidate.toAccountId ?? '').isEmpty) {
      final other = accounts
          .where((a) => a.id != candidate.accountId)
          .map((a) => a.id);
      if (accounts.length == 2 && other.isNotEmpty) {
        candidate = candidate.copyWith(toAccountId: other.first);
      }
    }
    if (candidate.categoryId == null &&
        candidate.transactionType != TransactionType.transfer) {
      final kind = candidate.transactionType == TransactionType.income
          ? CategoryKind.income
          : CategoryKind.expense;
      candidate = candidate.copyWith(categoryId: _otherCategory(ctx, kind));
    }
    return recomputeAmbiguities(candidate);
  }

  /// إعادة حساب الالتباسات بعد أي تعديل من المستخدم.
  static ExtractionCandidate recomputeAmbiguities(ExtractionCandidate c) {
    final keep = c.ambiguities.where(
      (a) =>
          a == AmbiguityReason.debtUnsupported ||
          a == AmbiguityReason.futureObligation ||
          a == AmbiguityReason.negatedStatement ||
          a == AmbiguityReason.unsupportedCurrency,
    );
    final reasons = <AmbiguityReason>[...keep];
    if (c.amountNewSypQirsh == null || c.amountNewSypQirsh! <= 0) {
      reasons.add(AmbiguityReason.missingAmount);
    }
    if ((c.accountId ?? '').isEmpty) {
      reasons.add(AmbiguityReason.missingAccount);
    }
    if (c.transactionType == TransactionType.transfer) {
      if ((c.toAccountId ?? '').isEmpty || c.toAccountId == c.accountId) {
        reasons.add(AmbiguityReason.transferNeedsDifferentAccounts);
      }
    } else if ((c.categoryId ?? '').isEmpty) {
      reasons.add(AmbiguityReason.missingCategory);
    }
    final status =
        c.reviewStatus == CandidateReviewStatus.excluded ||
            c.reviewStatus == CandidateReviewStatus.committed
        ? c.reviewStatus
        : reasons.isEmpty
        ? CandidateReviewStatus.ready
        : CandidateReviewStatus.needsReview;
    return c.copyWith(ambiguities: reasons, reviewStatus: status);
  }

  static String? _otherCategory(VoiceAnalysisContext ctx, CategoryKind kind) {
    final preferred = kind == CategoryKind.expense
        ? 'cat_other_expense'
        : 'cat_other_income';
    final active = ctx.categories.where((c) => c.kind == kind && !c.archived);
    for (final c in active) {
      if (c.id == preferred) return c.id;
    }
    for (final c in active) {
      if (c.name.contains('أخرى') || c.name.contains('آخر')) return c.id;
    }
    return null;
  }

  static String _fmt(num n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toString();

  /// كلمات الإنهاء التي تُحذف من نهاية النص.
  /// ملاحظة: `\b` في Dart لا يعمل مع الحروف العربية، لذا نشترط فاصلاً قبل الكلمة.
  static final RegExp stopWordsTail = RegExp(
    r'(?:(?:^|[\s،,.!؟?]+)(?:خلص|خلاص|خلصت|وقف|اوقف|أوقف|ستوب|stop|انتهيت|بس\s+هيك|هيك\s+بس))+[\s،,.!؟?]*$',
    caseSensitive: false,
  );

  static String stripStopWords(String text) =>
      text.replaceAll(stopWordsTail, '').trim();

  /// هل ينتهي النص بكلمة إيقاف؟
  static bool endsWithStopWord(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    return stopWordsTail.hasMatch(t);
  }
}
