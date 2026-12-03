import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/audio_recorder_service.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/local_audio_recorder_service.dart';
import '../data/voice_analysis_service.dart';
import '../domain/arabic_financial_parser.dart';

/// خدمة تسجيل الصوت (WAV 16kHz أحادي) — قابلة للاستبدال في QA والاختبارات.
final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final service = LocalAudioRecorderService();
  ref.onDispose(service.dispose);
  return service;
});

/// المحلل المحلي القطعي (توافق مع الشاشات الحالية).
final arabicFinancialParserProvider = Provider<ArabicFinancialParser>(
  (ref) => ref.watch(localFinancialParserProvider),
);

/// يبني سياق التحليل من الدفتر والإعدادات الحالية.
Future<VoiceAnalysisContext> buildVoiceContext(
  Ref ref, {
  required String captureId,
  DateTime? nowLocal,
}) async {
  final ledger = await ref.read(ledgerReadModelProvider.future);
  final settings = await ref.read(settingsControllerProvider.future);
  const keyFromBuild = String.fromEnvironment('GEMINI_API_KEY');
  final userKey = settings.geminiApiKey?.trim() ?? '';
  return VoiceAnalysisContext(
    captureId: captureId,
    nowLocal: nowLocal ?? DateTime.now(),
    accounts: ledger.activeAccounts,
    categories: ledger.categories.values.where((c) => !c.archived).toList(),
    defaultAccountId: ledger.primaryAccount?.id,
    apiKey: userKey.isNotEmpty ? userKey : keyFromBuild,
    model: settings.aiModel,
  );
}
