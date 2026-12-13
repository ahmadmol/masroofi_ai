import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/voice_capture/data/gemini_client.dart';
import 'package:masroofi_ai/features/voice_capture/data/voice_analysis_service.dart';
import 'package:masroofi_ai/features/voice_capture/domain/arabic_financial_parser.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';

void main() {
  final accounts = [
    FinancialAccount(
      id: 'acc_cash',
      name: 'كاش',
      createdAtUtc: DateTime.utc(2026),
      isPrimary: true,
      openingBalanceQirsh: 0,
    ),
    FinancialAccount(
      id: 'acc_wallet',
      name: 'شام كاش',
      type: AccountType.wallet,
      createdAtUtc: DateTime.utc(2026),
      openingBalanceQirsh: 0,
    ),
  ];
  final categories = Category.defaultCategories;
  final now = DateTime(2026, 12, 2, 18, 30);

  VoiceAnalysisContext ctx({String? key}) => VoiceAnalysisContext(
    captureId: 'quick_test',
    nowLocal: now,
    accounts: accounts,
    categories: categories,
    defaultAccountId: 'acc_cash',
    apiKey: key,
  );

  VoiceAnalysisService service([http.Client? client]) => VoiceAnalysisService(
    client: GeminiClient(
      httpClient:
          client ??
          MockClient((_) async {
            throw StateError('network must not be used');
          }),
    ),
    localParser: const DeterministicArabicFinancialParser(),
  );

  group('mapItem — قاعدة العملة السورية', () {
    test('بدون ذكر الحقبة: الرقم يبقى كما هو بالجديدة', () {
      final c = service().mapItem({
        'type': 'expense',
        'amount': 20000,
        'era': 'unspecified',
        'category_id': 'cat_transport',
        'note': 'تكسي',
      }, ctx());
      expect(c.amountNewSypQirsh, 20000 * 100);
      expect(c.enteredCurrencyEra, CurrencyEra.newEra);
      expect(c.canBeCommitted, isTrue);
      expect(c.accountId, 'acc_cash');
    });

    test('تسجيل ليرة قديمة مرفوض', () {
      final c = service().mapItem({
        'type': 'expense',
        'amount': 200000,
        'era': 'old',
        'category_id': 'cat_transport',
        'note': 'سرفيس',
      }, ctx());
      // 200,000 قديمة = 2,000 جديدة = 200,000 قرش
      expect(c.amountNewSypQirsh, 200000);
      expect(c.amount2000New, isTrue);
      expect(c.enteredCurrencyEra, CurrencyEra.oldEra);
      expect(c.canBeCommitted, isFalse);
      expect(c.ambiguities, contains(AmbiguityReason.unsupportedCurrency));
    });

    test('تصنيف غير صالح يرجع إلى «مصاريف أخرى»', () {
      final c = service().mapItem({
        'type': 'expense',
        'amount': 5000,
        'era': 'unspecified',
        'category_id': 'cat_salary',
        'note': 'دخان',
      }, ctx());
      expect(c.categoryId, 'cat_other_expense');
      expect(c.canBeCommitted, isTrue);
    });

    test('الدخل يأخذ تصنيف دخل والتاريخ يحترم «مبارح»', () {
      final c = service().mapItem({
        'type': 'income',
        'amount': 1500000,
        'era': 'new',
        'category_id': 'cat_salary',
        'day_offset': -1,
        'note': 'راتب',
      }, ctx());
      expect(c.transactionType, TransactionType.income);
      expect(c.categoryId, 'cat_salary');
      expect(c.occurredAtUtc.toLocal().day, 1);
    });

    test('التحويل بين حسابين يملأ الوجهة تلقائياً عند وجود حسابين فقط', () {
      final c = service().mapItem({
        'type': 'transfer',
        'amount': 100000,
        'era': 'unspecified',
        'account_id': 'acc_cash',
        'note': 'نقل للمحفظة',
      }, ctx());
      expect(c.toAccountId, 'acc_wallet');
      expect(c.categoryId, isNull);
      expect(c.canBeCommitted, isTrue);
    });

    test('الديون والعملات الأجنبية لا تُحفظ كمصروف', () {
      final debt = service().mapItem({
        'type': 'debt',
        'amount': 50000,
        'era': 'unspecified',
        'note': 'دين',
      }, ctx());
      expect(debt.intent, TransactionIntent.debtUnsupported);
      expect(debt.canBeCommitted, isFalse);
      final euro = service().mapItem({
        'type': 'expense',
        'amount': 20,
        'era': 'unspecified',
        'currency': 'EUR',
        'note': 'شي',
      }, ctx());
      expect(euro.ambiguities, contains(AmbiguityReason.unsupportedCurrency));
      expect(euro.canBeCommitted, isFalse);
    });

    test('مبلغ صفري يحتاج مراجعة', () {
      final c = service().mapItem({
        'type': 'expense',
        'amount': 0,
        'era': 'unspecified',
        'category_id': 'cat_food',
        'note': 'أكل',
      }, ctx());
      expect(c.ambiguities, contains(AmbiguityReason.missingAmount));
      expect(c.reviewStatus, CandidateReviewStatus.needsReview);
    });
  });

  test('الدولار يرتبط بحساب دولار وأخدت تُفهم كدخل', () async {
    final context = VoiceAnalysisContext(
      captureId: 'currencies',
      nowLocal: now,
      accounts: [
        ...accounts,
        FinancialAccount(
          id: 'usd',
          name: 'دولار',
          currencyCode: 'USD',
          createdAtUtc: now.toUtc(),
        ),
      ],
      categories: categories,
      defaultAccountId: 'acc_cash',
    );
    final result = await service().analyzeText(
      'أخدت راتبي 500 دولار وبعدين صرفت 10 سرفيس',
      context,
    );
    final salary = result.candidates.first;
    expect(salary.transactionType, TransactionType.income);
    expect(salary.enteredCurrencyEra, CurrencyEra.usd);
    expect(salary.amountNewSypQirsh, 50000);
    expect(salary.accountId, 'usd');
    expect(salary.canBeCommitted, isTrue);
    final transport = result.candidates.last;
    expect(transport.categoryId, 'cat_transport');
    expect(transport.transactionType, TransactionType.expense);
    expect(transport.enteredCurrencyEra, CurrencyEra.newEra);
    expect(transport.accountId, 'acc_cash');
  });

  group('كلمات الإيقاف', () {
    test('تحذف من نهاية النص فقط', () {
      expect(
        VoiceAnalysisService.stripStopWords('دفعت تكسي عشرين ألف خلص'),
        'دفعت تكسي عشرين ألف',
      );
      expect(
        VoiceAnalysisService.stripStopWords('اشتريت خبز، stop'),
        'اشتريت خبز',
      );
      expect(
        VoiceAnalysisService.stripStopWords('خلصت الجرة بس هيك'),
        'خلصت الجرة',
      );
      expect(VoiceAnalysisService.endsWithStopWord('دفعت فاتورة وقف'), isTrue);
      expect(VoiceAnalysisService.endsWithStopWord('تخلص المصاري'), isFalse);
    });
  });

  group('analyzeText بدون مفتاح ← المحلل المحلي', () {
    test('جملتان بلا حقبة تُفهمان بالجديدة', () async {
      final result = await service().analyzeText(
        'دفعت تكسي 20000 وبعدين اشتريت خبز ب 5000 خلص',
        ctx(),
      );
      expect(result.source, AnalysisSource.local);
      expect(result.candidates, hasLength(2));
      expect(result.candidates.first.amountNewSypQirsh, 2000000);
      expect(result.transcript.contains('خلص'), isFalse);
    });

    test('المحلل المحلي يمنع حفظ حركة بليرة قديمة', () async {
      final result = await service().analyzeText(
        'دفعت ميتين ألف قديمة مواصلات',
        ctx(),
      );
      expect(result.candidates.single.canBeCommitted, isFalse);
      expect(
        result.candidates.single.ambiguities,
        contains(AmbiguityReason.unsupportedCurrency),
      );
    });
  });

  group('Gemini', () {
    test('analyzeAudio يرسل الصوت ويحوّل الرد المنظم', () async {
      late Map<String, dynamic> sent;
      final client = MockClient((request) async {
        expect(request.url.path, contains(':generateContent'));
        expect(request.headers['x-goog-api-key'], 'k');
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        final reply = {
          'transcript': 'دفعت تكسي عشرين ألف وأكلت شاورما بعشرة خلص',
          'items': [
            {
              'type': 'expense',
              'amount': 20000,
              'era': 'unspecified',
              'category_id': 'cat_transport',
              'note': 'تكسي',
            },
            {
              'type': 'expense',
              'amount': 10000,
              'era': 'unspecified',
              'category_id': 'cat_food',
              'note': 'شاورما',
            },
          ],
        };
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '```json\n${jsonEncode(reply)}\n```'},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final dir = await Directory.systemTemp.createTemp('masroofi_ai_test');
      final wav = File('${dir.path}/recording.wav')
        ..writeAsBytesSync([1, 2, 3]);
      final result = await service(
        client,
      ).analyzeAudio(wav.path, ctx(key: 'k'));
      await dir.delete(recursive: true);

      final parts = (sent['contents'] as List).first['parts'] as List;
      expect((parts.last as Map)['inline_data']['mime_type'], 'audio/wav');
      expect(result.source, AnalysisSource.ai);
      expect(result.candidates, hasLength(2));
      expect(result.candidates.every((c) => c.canBeCommitted), isTrue);
      expect(result.transcript.endsWith('خلص'), isFalse);
    });

    test('429 ← AiRateLimited و analyzeText يرجع للمحلي', () async {
      final client = MockClient(
        (_) async => http.Response('{"error":{"code":429}}', 429),
      );
      expect(
        () => GeminiClient(httpClient: client).generateJson(
          apiKey: 'k',
          model: 'gemini-3.5-flash-lite',
          systemInstruction: 's',
          parts: const [AiTextPart('x')],
          schema: VoiceAnalysisService.responseSchema,
        ),
        throwsA(isA<AiRateLimited>()),
      );
      final result = await service(
        client,
      ).analyzeText('دفعت تكسي 20000', ctx(key: 'k'));
      expect(result.source, AnalysisSource.local);
      expect(result.notice, isNotNull);
      expect(result.candidates.single.amountNewSypQirsh, 2000000);
    });

    test('المنطقة غير المدعومة تُصنف بوضوح', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"error":{"message":"User location is not supported for the API use."}}',
          400,
        ),
      );
      expect(
        () => GeminiClient(httpClient: client).generateJson(
          apiKey: 'k',
          model: 'm',
          systemInstruction: 's',
          parts: const [AiTextPart('x')],
          schema: const {},
        ),
        throwsA(isA<AiRegionUnsupported>()),
      );
    });

    test('نموذج غير موجود ← يجرب النموذج الاحتياطي', () async {
      final models = <String>[];
      final client = MockClient((request) async {
        models.add(request.url.pathSegments.last);
        if (models.length == 1) return http.Response('not found', 404);
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '{"transcript":"","items":[]}'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });
      final out = await GeminiClient(httpClient: client).generateJson(
        apiKey: 'k',
        model: 'gemini-old',
        systemInstruction: 's',
        parts: const [AiTextPart('x')],
        schema: const {},
      );
      expect(out['items'], isEmpty);
      expect(models.first, startsWith('gemini-old'));
      expect(models.last, startsWith('gemini-3.5-flash-lite'));
    });
  });

  test('التعليمات تتضمن التصنيفات والحسابات وقاعدة الحقبة', () {
    final prompt = VoiceAnalysisService.buildSystemPrompt(ctx());
    expect(prompt, contains('cat_transport'));
    expect(prompt, contains('acc_wallet'));
    expect(prompt, contains('"old" فقط'));
  });
}

extension on ExtractionCandidate {
  bool get amount2000New => amountNewSypQirsh == 2000 * 100;
}
