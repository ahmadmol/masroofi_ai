import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/audio/transcription_engine.dart';
import 'package:masroofi_ai/core/audio/transcription_result.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_sheet.dart';
import 'voice_capture_controller_test.dart' as mocks;

class SheetLedger extends LedgerNotifier {
  @override
  Future<LedgerReadModel> build() async => LedgerReadModel(
    accounts: {
      'cash': FinancialAccount(
        id: 'cash',
        name: 'نقدي',
        type: AccountType.cash,
        createdAtUtc: DateTime.utc(2026),
        isPrimary: true,
      ),
    },
    categories: {
      'food': const Category(
        id: 'food',
        name: 'طعام ومشروبات',
        kind: CategoryKind.expense,
        iconKey: 'restaurant',
        colorToken: 'food',
      ),
    },
    transactions: {},
    templates: {},
    primaryAccountId: 'cash',
  );
}

class SheetSettings implements AppSettingsRepository {
  @override
  Future<AppSettings> loadSettings() async =>
      const AppSettings(onboardingCompleted: true);
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

class SheetRepository implements TransactionsRepository {
  int writes = 0;
  int? amount;
  String? key;
  TransactionSource? savedSource;
  @override
  Future<String> recordTransaction({
    required TransactionType type,
    required int amountNewSypQirsh,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? note,
    required DateTime occurredAtUtc,
    TransactionSource source = TransactionSource.manual,
    String? spokenOrEnteredAmount,
    CurrencyEra enteredCurrencyEra = CurrencyEra.newEra,
    String? idempotencyKey,
    void Function(LedgerReadModel ledger)? validateLedger,
  }) async {
    writes++;
    amount = amountNewSypQirsh;
    key = idempotencyKey;
    savedSource = source;
    return 'saved';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (narrow, typed) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    testWidgets('preview, review and confirm; narrow=$narrow typed=$typed', (
      tester,
    ) async {
      tester.view.physicalSize = Size(narrow ? 360 : 500, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final recorder = mocks.MockAudioRecorderService();
      final engine = mocks.MockTranscriptionEngine()
        ..status = OfflineModelStatus.ready
        ..mockResult = const TranscriptionResult(
          captureId: 'cap_test',
          transcript: 'صرفت عشرين ألف قديمة قهوة',
          rawTranscript: 'صرفت عشرين ألف قديمة قهوة',
          engineName: 'test_double_not_real_asr',
          isOnDeviceVerified: true,
        );
      final repo = SheetRepository();
      final container = ProviderContainer(
        overrides: [
          audioRecorderServiceProvider.overrideWithValue(recorder),
          speechTranscriptionEngineProvider.overrideWithValue(engine),
          transactionsRepositoryProvider.overrideWithValue(repo),
          ledgerReadModelProvider.overrideWith(SheetLedger.new),
          appSettingsRepositoryProvider.overrideWithValue(SheetSettings()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(ledgerReadModelProvider.future);
      await container.read(settingsControllerProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThemeData(
              brightness: narrow ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(narrow ? 1.6 : 1)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    showVoiceCaptureSheet(context, startWithText: typed);
                    showVoiceCaptureSheet(context, startWithText: typed);
                  },
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('فتح'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (typed) {
        expect(recorder.starts, 0);
        await tester.enterText(find.byType(TextField), 'دفعت 2500 قهوة');
        await tester.pump();
        expect(repo.writes, 0);
        await tester.tap(find.text('عرض الحركات للمراجعة'));
        await tester.pumpAndSettle();
      } else {
        expect(recorder.starts, 1);
        expect(find.text('التسجيل جارٍ'), findsOneWidget);
        expect(find.text('ابدأ التسجيل الصوتي'), findsNothing);
        await tester.tap(find.text('إنهاء'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(recorder.stops, 1);
      }
      expect(find.text('النص الخام من محرك الصوت'), findsNothing);
      expect(repo.writes, 0);
      final amountField = find.widgetWithText(
        TextFormField,
        'المبلغ بالليرة الجديدة',
      );
      await tester.ensureVisible(amountField);
      expect(
        tester.widget<TextFormField>(amountField).initialValue,
        typed ? '2500' : '200',
      );
      expect(find.byType(SegmentedButton<CurrencyEra>), findsNothing);
      if (narrow) {
        await tester.enterText(amountField, '');
        await tester.pump();
        expect(
          container
              .read(voiceCaptureControllerProvider)
              .candidates
              .single
              .canBeCommitted,
          isFalse,
        );
        await tester.enterText(amountField, '٠٫٥٠');
        await tester.pump();
      }
      if (narrow) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
      }
      final save = find.textContaining('تأكيد وحفظ');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.writes, 1);
      expect(repo.amount, typed ? 250000 : (narrow ? 50 : 20000));
      expect(
        repo.savedSource,
        typed ? TransactionSource.manual : TransactionSource.voice,
      );
      expect(repo.key, startsWith('voice:'));
      expect(find.byType(VoiceCaptureSheet), findsNothing);
      expect(find.text('تم حفظ الحركات'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
