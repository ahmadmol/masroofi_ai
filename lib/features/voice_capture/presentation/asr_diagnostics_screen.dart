import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/audio/recording_session.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../data/asr_diagnostic_runner.dart';
import '../data/local_audio_recorder_service.dart';
import '../data/wav_diagnostics.dart';
import '../domain/arabic_financial_parser.dart';
import '../domain/asr_evaluation.dart';
import '../domain/extraction_candidate.dart';

// Acceptance references only. Never supplied to the recognizer.
const asrDiagnosticPrompts = [
  'صرفت عشرين ألف قديمة قهوة',
  'دفعت خمسين ألف جديدة بنزين',
  'اليوم اشتريت أكل بعشرة آلاف جديدة',
  'قبضت خمسين ألف جديدة من الشغل',
  'صرفت خمسة آلاف جديدة مواصلات وعشرة آلاف جديدة أكل',
  'صرفت عشرين ألف قديمة قهوة وثلاثين ألف سرفيس',
  'دفعت ألفين قديمة خبز',
  'دفعت ثلاثين ألف قديمة سرفيس',
  'دفعت ميتين ألف قديمة فواتير',
  'صرفت خمسة وعشرين ألف جديدة أكل',
  'صرفت عشرين ألف قديمة قهوة وقبضت مية ألف جديدة من الشغل',
  'دفعت عشرين ألف لا ثلاثين ألف قديمة بنزين',
  'حولت عشرة آلاف جديدة من نقدي لمحفظة',
  'صرفت نص مليون قديمة فواتير',
  'صرفت عشرين ألف قديمة قهوة وثلاثين ألف قديمة سرفيس وخمسين ألف قديمة أكل وقبضت ميتين ألف جديدة من الشغل',
  'صرفت عشرين ألف قديمة قهوة',
  'دفعت خمسين ألف جديدة بنزين',
  'اليوم اشتريت أكل بعشرة آلاف جديدة',
  'قبضت خمسين ألف جديدة من الشغل',
  'صرفت خمسة آلاف جديدة مواصلات وعشرة آلاف جديدة أكل',
  'صرفت عشرين ألف قديمة قهوة وثلاثين ألف سرفيس',
  'دفعت ألفين قديمة خبز',
  'دفعت ثلاثين ألف قديمة سرفيس',
  'دفعت ميتين ألف قديمة فواتير',
  'صرفت خمسة وعشرين ألف جديدة أكل',
  'صرفت عشرين ألف قديمة قهوة وقبضت مية ألف جديدة من الشغل',
  'دفعت عشرين ألف لا ثلاثين ألف قديمة بنزين',
  'حولت عشرة آلاف جديدة من نقدي لمحفظة',
  'صرفت نص مليون قديمة فواتير',
  'صرفت عشرين ألف قديمة قهوة وثلاثين ألف قديمة سرفيس وخمسين ألف قديمة أكل وقبضت ميتين ألف جديدة من الشغل',
];
const _expectedQirsh = [
  [20000],
  [5000000],
  [1000000],
  [5000000],
  [500000, 1000000],
  [20000, 3000000],
  [2000],
  [30000],
  [200000],
  [2500000],
  [20000, 10000000],
  [30000],
  [1000000],
  [500000],
  [20000, 30000, 50000, 20000000],
  [20000],
  [5000000],
  [1000000],
  [5000000],
  [500000, 1000000],
  [20000, 3000000],
  [2000],
  [30000],
  [200000],
  [2500000],
  [20000, 10000000],
  [30000],
  [1000000],
  [500000],
  [20000, 30000, 50000, 20000000],
];
const _expectedEras = [
  ['old'],
  ['new'],
  ['new'],
  ['new'],
  ['new', 'new'],
  ['old', null],
  ['old'],
  ['old'],
  ['old'],
  ['new'],
  ['old', 'new'],
  ['old'],
  ['new'],
  ['old'],
  ['old', 'old', 'old', 'new'],
  ['old'],
  ['new'],
  ['new'],
  ['new'],
  ['new', 'new'],
  ['old', null],
  ['old'],
  ['old'],
  ['old'],
  ['new'],
  ['old', 'new'],
  ['old'],
  ['new'],
  ['old'],
  ['old', 'old', 'old', 'new'],
];
const _expectedIntents = [
  ['expense'],
  ['expense'],
  ['expense'],
  ['income'],
  ['expense', 'expense'],
  ['expense', 'expense'],
  ['expense'],
  ['expense'],
  ['expense'],
  ['expense'],
  ['expense', 'income'],
  ['expense'],
  ['transfer'],
  ['expense'],
  ['expense', 'expense', 'expense', 'income'],
  ['expense'],
  ['expense'],
  ['expense'],
  ['income'],
  ['expense', 'expense'],
  ['expense', 'expense'],
  ['expense'],
  ['expense'],
  ['expense'],
  ['expense'],
  ['expense', 'income'],
  ['expense'],
  ['transfer'],
  ['expense'],
  ['expense', 'expense', 'expense', 'income'],
];
String _condition(int index) {
  if (index < 15) return 'كلام سوري طبيعي — مكان هادئ';
  if (index < 20) return 'كلام سريع — مكان هادئ';
  if (index < 25) return 'كلام بطيء مع توقفات طبيعية';
  return 'كلام طبيعي مع ضجيج معتدل';
}

const _categoryReferences = [
  ['طعام'],
  ['مواصلات'],
  ['طعام'],
  ['دخل'],
  ['مواصلات', 'طعام'],
  ['طعام', 'مواصلات'],
  ['طعام'],
  ['مواصلات'],
  ['فواتير'],
  ['طعام'],
  ['طعام', 'دخل'],
  ['مواصلات'],
  [null],
  ['فواتير'],
  ['طعام', 'مواصلات', 'طعام', 'دخل'],
];

/// Isolated diagnostic flow: no transaction use case/repository or save action.
class AsrDiagnosticsScreen extends ConsumerStatefulWidget {
  const AsrDiagnosticsScreen({
    super.key,
    this.initialAudio,
    this.allowProductionReplay = false,
  });
  final RecordedAudio? initialAudio;
  final bool allowProductionReplay;
  @override
  ConsumerState<AsrDiagnosticsScreen> createState() =>
      _AsrDiagnosticsScreenState();
}

class _AsrDiagnosticsScreenState extends ConsumerState<AsrDiagnosticsScreen> {
  static const _channel = MethodChannel('masroofi/audio_diagnostics');
  final _recorder = LocalAudioRecorderService();
  RecordedAudio? _audio;
  Map<String, dynamic>? _inspection, _report;
  bool _recording = false,
      _busy = false,
      _clear = false,
      _referenceConfirmed = false,
      _conditionConfirmed = false;
  String? _error;
  int _prompt = 0;
  Timer? _limit;
  final List<String> _existing = [];
  final _firstTrials = <String, Map<int, Map<String, dynamic>>>{};

  @override
  void initState() {
    super.initState();
    if (widget.initialAudio != null) _prompt = 5;
    _loadExisting().then((_) async {
      if (mounted && widget.initialAudio != null) {
        await _select(widget.initialAudio!);
      }
    });
  }

  Future<void> _loadExisting() async {
    final root = Directory(
      '${(await getApplicationSupportDirectory()).path}/voice_temp',
    );
    if (await root.exists()) {
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File && entity.path.endsWith('/recording.wav')) {
          _existing.add(entity.path);
        }
      }
    }
    _existing.sort(
      (a, b) =>
          File(b).lastModifiedSync().compareTo(File(a).lastModifiedSync()),
    );
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _limit?.cancel();
    unawaited(_channel.invokeMethod<void>('stopPlayback'));
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _channel.invokeMethod<void>('stopPlayback');
      await _recorder.cancelAndDelete();
      await _recorder.startCapture(captureId: 'diag_${const Uuid().v4()}');
      if (!mounted) return;
      setState(() {
        _recording = true;
        _audio = null;
        _report = null;
        _inspection = null;
        _clear = false;
        _referenceConfirmed = false;
      });
      _limit = Timer(const Duration(seconds: 24), _stop);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر بدء التسجيل. تحقق من إذن الميكروفون.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (!_recording || _busy) return;
    _limit?.cancel();
    setState(() => _busy = true);
    try {
      final audio = await _recorder.stop();
      await _select(audio);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر فحص WAV؛ لا توجد نتيجة تفريغ.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _select(RecordedAudio audio) async {
    final inspection = WavInspection.inspect(
      await File(audio.filePath).readAsBytes(),
    );
    if (!mounted) return;
    setState(() {
      _audio = audio;
      _inspection = inspection.metrics;
      _report = null;
      _clear = false;
      _referenceConfirmed = false;
      _error = null;
    });
  }

  Future<void> _play() async {
    try {
      await _channel.invokeMethod<void>('playOriginal', {
        'path': _audio!.filePath,
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تشغيل الأصل على الهاتف.');
    }
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _channel.invokeMethod<void>('stopPlayback');
      final selectedAudio = _audio!;
      final path = selectedAudio.filePath;
      final selectedCaptureId = selectedAudio.captureId;
      final support = await getApplicationSupportDirectory();
      final modelPath = '${support.path}/models/arabic_asr';
      final environment = await _channel.invokeMapMethod<String, dynamic>(
        'environment',
      );
      final report = await dispatchAsrDiagnosis(
        path,
        modelPath,
        selectedCaptureId,
      );
      if (!mounted) return;
      report.addAll({
        'captureId': _audio!.captureId,
        'promptId': _prompt + 1,
        'expectedText': asrDiagnosticPrompts[_prompt],
        'conditionRequested': _condition(_prompt),
        'conditionVerified': _conditionConfirmed,
        'humanListeningClear': _clear,
        'humanReferenceConfirmed': _referenceConfirmed,
        'environment': environment,
        'recorderWallDurationSeconds': _audio!.duration == Duration.zero
            ? null
            : _audio!.duration.inMilliseconds / 1000,
        'expected': {
          'amountNewSypQirsh': _expectedQirsh[_prompt],
          'eras': _expectedEras[_prompt],
          'intents': _expectedIntents[_prompt],
        },
      });
      final ledger = ref.read(ledgerReadModelProvider).value;
      final expectedCategories = _categoryReferences[_prompt % 15].map((name) {
        if (name == null) return null;
        final matches =
            ledger?.categories.values
                .where(
                  (c) =>
                      c.name.contains(name) ||
                      (name == 'دخل' && c.name.contains('راتب')),
                )
                .toList() ??
            [];
        return matches.length == 1 ? matches.single.id : '__UNANNOTATED__';
      }).toList();
      final context = ParsingContext(
        nowLocal: DateTime.now(),
        requireExplicitEraPerClause: true,
        activeAccounts: ledger?.activeAccounts.toList() ?? [],
        availableCategories: ledger?.categories.values.toList() ?? [],
        preferredCurrencyEra: CurrencyEra.unknown,
      );
      final cases = report['cases'] as Map<String, dynamic>;
      for (final entry in cases.entries) {
        final result = entry.value as Map<String, dynamic>;
        final error = result['errorCode'];
        if (error != null && error != 'EMPTY_TRANSCRIPT') continue;
        final text =
            (result['rawTranscript'] ?? result['transcript']) as String? ?? '';
        final parsed = const DeterministicArabicFinancialParser().parse(
          text,
          context,
          captureId: _audio!.captureId,
        );
        String? observedEra(ExtractionCandidate candidate) {
          if (candidate.amountNewSypQirsh == null ||
              candidate.ambiguities.contains(AmbiguityReason.ambiguousEra) ||
              candidate.enteredCurrencyEra == CurrencyEra.unknown) {
            return null;
          }
          return candidate.enteredCurrencyEra.code;
        }

        result['extraction'] = parsed.candidates
            .map(
              (c) => {
                'amountNewSypQirsh': c.amountNewSypQirsh,
                'era': observedEra(c),
                'intent': c.intent.name,
                'categoryId': c.categoryId,
                'ambiguities': c.ambiguities.map((a) => a.name).toList(),
              },
            )
            .toList();
        if (_referenceConfirmed) {
          result['wordError'] = asrWordError(
            asrDiagnosticPrompts[_prompt],
            text,
          );
          result['amountsMatch'] =
              jsonEncode(
                parsed.candidates.map((c) => c.amountNewSypQirsh).toList(),
              ) ==
              jsonEncode(_expectedQirsh[_prompt]);
          result['erasMatch'] = listEquals(
            parsed.candidates.map(observedEra).toList(),
            _expectedEras[_prompt],
          );
          result['intentsMatch'] =
              jsonEncode(
                parsed.candidates.map((c) => c.intent.name).toList(),
              ) ==
              jsonEncode(_expectedIntents[_prompt]);
          result['categoriesMatch'] =
              expectedCategories.contains('__UNANNOTATED__')
              ? null
              : listEquals(
                  parsed.candidates.map((c) => c.categoryId).toList(),
                  expectedCategories,
                );
          result['financialCriticalError'] =
              result['amountsMatch'] != true ||
              result['erasMatch'] != true ||
              result['intentsMatch'] != true;
          result['conditionVerified'] = _conditionConfirmed;
          result['airplaneMode'] = environment?['airplaneMode'];
          _firstTrials
              .putIfAbsent(entry.key, () => {})
              .putIfAbsent(_prompt, () => result);
        }
      }
      report['sessionSummaryFirstConfirmedTrialPerPrompt'] = {
        for (final entry in _firstTrials.entries)
          entry.key: summarizeAsrTrials(entry.value.values),
      };
      final dir = Directory('${support.path}/asr_diagnostics');
      await dir.create(recursive: true);
      final reportFile = File(
        '${dir.path}/${_audio!.captureId}_${DateTime.now().millisecondsSinceEpoch}.json',
      );
      await reportFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
      );
      if (mounted) setState(() => _report = report);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'تعذر إكمال المقارنة؛ لم يُنشأ تفريغ بديل أو حفظ مالي.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_recording,
    child: Scaffold(
      appBar: AppBar(title: const Text('وضع المطوّر · تشخيص الصوت المحلي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'BLOCKED_ASR_ACCURACY\nهذه الجلسة لا تحفظ أي حركة مالية. الصوت يبقى على الهاتف. تقارير النص والقياسات محفوظة في مساحة مصروفي الخاصة ولا تُطبع في Logcat.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _prompt,
            isExpanded: true,
            items: List.generate(
              asrDiagnosticPrompts.length,
              (i) => DropdownMenuItem(
                value: i,
                child: Text('التجربة ${i + 1}: ${_condition(i)}'),
              ),
            ),
            onChanged: _busy || _recording
                ? null
                : (i) => setState(() {
                    _prompt = i!;
                    _conditionConfirmed = false;
                    _referenceConfirmed = false;
                    _report = null;
                  }),
          ),
          const Text('Expected Transcript — مرجع مكتوب، ليس نتيجة ASR'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              asrDiagnosticPrompts[_prompt],
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          CheckboxListTile(
            value: _conditionConfirmed,
            onChanged: _busy || _recording
                ? null
                : (value) =>
                      setState(() => _conditionConfirmed = value ?? false),
            title: Text('أكدت ظروف التجربة: ${_condition(_prompt)}'),
          ),
          FilledButton(
            onPressed: _busy
                ? null
                : _recording
                ? _stop
                : _start,
            child: Text(
              _recording ? 'إيقاف وفحص الأصل' : 'تسجيل صوتي — حد 24 ثانية',
            ),
          ),
          if (_existing.isNotEmpty)
            ExpansionTile(
              title: const Text('فحص تسجيل سابق على الجهاز'),
              children: [
                for (var i = 0; i < _existing.length; i++)
                  ListTile(
                    title: Text(
                      'تسجيل سابق ${i + 1}${i == 0 ? ' — الأحدث' : ''}',
                    ),
                    subtitle: Text(
                      File(
                        _existing[i],
                      ).lastModifiedSync().toLocal().toString(),
                    ),
                    enabled: !_busy && !_recording,
                    onTap: () async {
                      try {
                        final file = File(_existing[i]);
                        await _select(
                          RecordedAudio(
                            captureId: file.parent.uri.pathSegments
                                .where((s) => s.isNotEmpty)
                                .last,
                            filePath: file.path,
                            duration: Duration.zero,
                            fileSizeBytes: await file.length(),
                            format: 'wav',
                          ),
                        );
                      } catch (_) {
                        if (mounted) {
                          setState(() => _error = 'تعذر قراءة التسجيل السابق.');
                        }
                      }
                    },
                  ),
              ],
            ),
          if (_audio != null && !_recording) ...[
            Text('الجلسة: ${_audio!.captureId}'),
            if (widget.allowProductionReplay)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pop(_audio),
                child: const Text('إعادة WAV نفسه عبر نافذة الإنتاج — دون حفظ'),
              ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _play,
              icon: const Icon(Icons.volume_up),
              label: const Text('سماع WAV الأصلي قبل التفريغ'),
            ),
            CheckboxListTile(
              value: _clear,
              onChanged: _busy ? null : (v) => setState(() => _clear = v!),
              title: const Text(
                'سمعت صوتي واضحاً وبداية الكلام ونهايته كاملتين',
              ),
            ),
            CheckboxListTile(
              value: _referenceConfirmed,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _referenceConfirmed = v!),
              title: const Text(
                'نطقت الجملة المعروضة حرفياً (للسماح بحساب WER)',
              ),
            ),
            if (_inspection != null)
              ExpansionTile(
                initiallyExpanded: true,
                title: const Text('قياسات WAV الأصلي'),
                children: [
                  SelectableText(
                    const JsonEncoder.withIndent('  ').convert(_inspection),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            FilledButton(
              onPressed: _busy ? null : _run,
              child: const Text('مقارنة A / B / C — محلياً بلا حفظ مالي'),
            ),
            if (!_clear)
              const Text(
                'جودة السماع لم تُؤكد؛ لا يُعتبر أي تفريغ موثوقاً تلقائياً.',
              ),
          ],
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_report != null) ...[
            const Text('نتائج مستقلة — لا يوجد اعتماد PASS تلقائي'),
            ExpansionTile(
              title: const Text('دقة الجلسة حتى الآن'),
              subtitle: const Text(
                'أول تسجيل مؤكّد لكل جملة. تطابق المبلغ والحقبة يشمل كل حركات الجملة.',
              ),
              children: [
                SelectableText(
                  const JsonEncoder.withIndent('  ').convert(
                    _report!['sessionSummaryFirstConfirmedTrialPerPrompt'],
                  ),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
            for (final entry
                in (_report!['cases'] as Map<String, dynamic>).entries)
              ExpansionTile(
                initiallyExpanded: true,
                title: Text('الحالة ${entry.key}'),
                children: [
                  const Text('Raw ASR Transcript — خرج المحرك الفعلي'),
                  SelectableText(
                    entry.value['rawTranscript'] as String? ?? 'لم ينتج تفريغ',
                  ),
                  const Text(
                    'Postprocessed Transcript — النص بعد المعالجة الموثقة',
                  ),
                  SelectableText(
                    entry.value['postprocessedTranscript'] as String? ??
                        'لم ينتج تفريغ',
                  ),
                  SelectableText(
                    const JsonEncoder.withIndent('  ').convert(entry.value),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ExpansionTile(
              title: const Text('تقرير التحقق والتقطيع كاملاً'),
              children: [
                SelectableText(
                  const JsonEncoder.withIndent('  ').convert(_report),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}
