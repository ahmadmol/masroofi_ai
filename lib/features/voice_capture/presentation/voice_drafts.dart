import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/audio/recording_session.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/storage/app_directories.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../data/voice_draft_store.dart';
import '../data/local_audio_recorder_service.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../data/gemini_client.dart';
import '../data/voice_analysis_service.dart';
import '../domain/confirm_voice_candidates_use_case.dart';
import '../domain/extraction_candidate.dart';
import 'voice_providers.dart';

final voiceDraftDirectoryProvider = Provider<Future<Directory>>(
  (_) => getApplicationSupportDirectory(),
);

final voiceDraftsProvider =
    AsyncNotifierProvider<VoiceDrafts, List<VoiceDraft>>(
      VoiceDrafts.new,
      retry: (_, _) => null,
    );

class VoiceDrafts extends AsyncNotifier<List<VoiceDraft>> {
  static const uuid = Uuid();
  final _busy = <String>{};
  late Directory _support;
  late VoiceDraftStore _store;
  Future<void> _writes = Future.value();
  Future<void> _inference = Future.value();

  @override
  Future<List<VoiceDraft>> build() async {
    _support = await ref.read(voiceDraftDirectoryProvider);
    _store = VoiceDraftStore(AppDirectories.voiceDraftsDirectory(_support));
    final drafts = await _store.readAll();
    final recordings = AppDirectories.voiceTempDirectory(_support);
    final existingIds = drafts.map((draft) => draft.id).toSet();
    if (await recordings.exists()) {
      await for (final directory in recordings.list(followLinks: false)) {
        final id = p.basename(directory.path);
        if (directory is! Directory ||
            !RegExp(r'^quick_[a-f0-9-]+$').hasMatch(id) ||
            existingIds.contains(id)) {
          continue;
        }
        final wav = File(p.join(directory.path, 'recording.wav'));
        if (!await wav.exists()) continue;
        final recovered = VoiceDraft(
          id: id,
          createdAt: (await wav.lastModified()).toUtc(),
          status: VoiceDraftStatus.processing,
        );
        await _store.write(recovered);
        drafts.add(recovered);
      }
      drafts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    // Resume only after the notifier has published its initial list.
    unawaited(
      future
          .then((_) async {
            for (final draft in drafts.where(
              (draft) => draft.status == VoiceDraftStatus.processing,
            )) {
              if (!ref.mounted) return;
              await retry(draft.id);
            }
          })
          .catchError((Object _) {}),
    );
    return drafts;
  }

  Future<void> _save(VoiceDraft draft) {
    final operation = _writes.then((_) async {
      await _store.write(draft);
      if (!ref.mounted) return;
      final updated = [
        draft,
        ...?state.value?.where((item) => item.id != draft.id),
      ];
      updated.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = AsyncData(updated);
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> enqueue(RecordedAudio audio) async {
    await future;
    if (state.requireValue.any((d) => d.id == audio.captureId) ||
        !_busy.add(audio.captureId)) {
      return;
    }
    try {
      final draft = VoiceDraft(
        id: audio.captureId,
        createdAt: DateTime.now().toUtc(),
        status: VoiceDraftStatus.processing,
      );
      await _save(draft);
      unawaited(
        _queue(
          draft,
          audio,
        ).whenComplete(() => _busy.remove(draft.id)).catchError((Object _) {}),
      );
    } catch (_) {
      _busy.remove(audio.captureId);
      rethrow;
    }
  }

  /// Keep the original recording for an explicit retry from the log.
  Future<void> saveForLater(
    RecordedAudio audio, {
    required bool needsModel,
    bool unclearTranscript = false,
    String text = '',
    String raw = '',
  }) async {
    await future;
    if (state.requireValue.any((d) => d.id == audio.captureId) ||
        !_busy.add(audio.captureId)) {
      return;
    }
    try {
      final expected = p.join(
        _support.path,
        'voice_temp',
        audio.captureId,
        'recording.wav',
      );
      if (!p.equals(expected, audio.filePath) ||
          !await File(expected).exists()) {
        throw StateError('Draft audio unavailable');
      }
      await _save(
        VoiceDraft(
          id: audio.captureId,
          createdAt: DateTime.now().toUtc(),
          raw: raw,
          text: text,
          status: text.isNotEmpty
              ? VoiceDraftStatus.incomplete
              : needsModel
              ? VoiceDraftStatus.waitingForModel
              : unclearTranscript
              ? VoiceDraftStatus.unclearTranscript
              : VoiceDraftStatus.failed,
        ),
      );
    } finally {
      _busy.remove(audio.captureId);
    }
  }

  Future<void> retry(String id) async {
    if (!_busy.add(id)) return;
    try {
      final draft = state.requireValue.firstWhere((d) => d.id == id);
      if (draft.approved ||
          draft.candidates.isNotEmpty ||
          (draft.status != VoiceDraftStatus.failed &&
              draft.status != VoiceDraftStatus.waitingForModel &&
              draft.status != VoiceDraftStatus.unclearTranscript &&
              draft.status != VoiceDraftStatus.processing)) {
        return;
      }
      await _save(draft.copyWith(status: VoiceDraftStatus.processing));
      final file = File('${_support.path}/voice_temp/$id/recording.wav');
      await _queue(
        draft,
        RecordedAudio(
          captureId: id,
          filePath: file.path,
          duration: Duration.zero,
          fileSizeBytes: await file.exists() ? await file.length() : 0,
          format: 'wav',
        ),
      );
    } finally {
      _busy.remove(id);
    }
  }

  Future<void> _queue(VoiceDraft draft, RecordedAudio audio) {
    final job = _inference.then((_) => _process(draft, audio));
    _inference = job.catchError((Object _) {});
    return job;
  }

  Future<void> _process(VoiceDraft draft, RecordedAudio audio) async {
    try {
      if (!ref.mounted) return;
      final ctx = await buildVoiceContext(
        ref,
        captureId: draft.id,
        nowLocal: draft.createdAt.toLocal(),
      );
      final VoiceAnalysisResult result;
      try {
        result = await ref
            .read(voiceAnalysisServiceProvider)
            .analyzeAudio(audio.filePath, ctx);
      } on AiFailure catch (e) {
        await _save(
          draft.copyWith(
            status: e is AiNetworkFailure || e is AiMissingKey
                ? VoiceDraftStatus.waitingForModel
                : VoiceDraftStatus.failed,
          ),
        );
        return;
      }
      final transcribed = draft.copyWith(
        raw: result.transcript,
        text: result.transcript,
        status: VoiceDraftStatus.incomplete,
      );
      final candidates = result.candidates;
      if (candidates.isEmpty) {
        await _save(
          transcribed.copyWith(status: VoiceDraftStatus.unclearTranscript),
        );
        return;
      }
      final status = reviewStatus(candidates);
      await _save(
        transcribed.copyWith(
          candidates: status == VoiceDraftStatus.unclearTranscript
              ? []
              : candidates,
          status: status,
          title: status == VoiceDraftStatus.unclearTranscript
              ? draft.title
              : candidates.first.rawFragment,
        ),
      );
    } catch (_) {
      await _save(draft.copyWith(status: VoiceDraftStatus.failed));
    }
  }

  Future<List<ExtractionCandidate>> extract(
    VoiceDraft draft,
    String text,
  ) async {
    final ctx = await buildVoiceContext(
      ref,
      captureId: draft.id,
      nowLocal: draft.createdAt.toLocal(),
    );
    final parsed = await ref
        .read(voiceAnalysisServiceProvider)
        .analyzeText(text, ctx);
    final previous = [...draft.candidates];
    return [
      for (final candidate in parsed.candidates)
        candidate.copyWith(candidateId: _takeIdentity(previous, candidate)),
    ];
  }

  String _takeIdentity(
    List<ExtractionCandidate> previous,
    ExtractionCandidate candidate,
  ) {
    final index = previous.indexWhere(
      (old) =>
          old.rawFragment == candidate.rawFragment &&
          old.intent == candidate.intent,
    );
    return index < 0 ? uuid.v4() : previous.removeAt(index).candidateId;
  }

  static bool eligible(ExtractionCandidate c) =>
      c.canBeCommitted &&
      c.enteredCurrencyEra != CurrencyEra.unknown &&
      c.amountNewSypQirsh! <= MoneyAmount.maxSafeQirsh;

  static VoiceDraftStatus reviewStatus(List<ExtractionCandidate> candidates) {
    if (candidates.every(
      (candidate) => candidate.lacksRecognizableFinancialContent,
    )) {
      return VoiceDraftStatus.unclearTranscript;
    }
    return candidates.every(eligible)
        ? VoiceDraftStatus.readyForReview
        : VoiceDraftStatus.incomplete;
  }

  Future<void> saveEdits(VoiceDraft draft) async {
    if (!_busy.add(draft.id)) return;
    try {
      final current = state.requireValue.firstWhere((d) => d.id == draft.id);
      if (current.approved || current.status == VoiceDraftStatus.processing) {
        return;
      }
      final status = draft.text.trim().isEmpty && draft.candidates.isEmpty
          ? current.status
          : reviewStatus(draft.candidates);
      await _save(draft.copyWith(status: status));
    } finally {
      _busy.remove(draft.id);
    }
  }

  /// حذف مسودة غير معتمدة وتسجيلها الصوتي بطلب صريح من المستخدم.
  Future<void> discard(String id) async {
    if (!_busy.add(id)) return;
    try {
      final draft = state.requireValue.where((d) => d.id == id).firstOrNull;
      if (draft == null || draft.approved) return;
      final operation = _writes.then((_) async {
        await _store.delete(id);
        if (!ref.mounted) return;
        state = AsyncData([
          ...?state.value?.where((d) => d.id != id),
        ]);
      });
      _writes = operation.catchError((Object _) {});
      await operation;
      try {
        final root = AppDirectories.voiceTempDirectory(_support);
        await LocalAudioRecorderService.deleteRecording(
          _support,
          p.join(root.path, id, 'recording.wav'),
        );
      } catch (_) {}
    } finally {
      _busy.remove(id);
    }
  }

  /// Called exclusively by the explicit confirmation button.
  Future<void> confirm(String id) async {
    if (!_busy.add(id)) return;
    try {
      var draft = state.requireValue.firstWhere((d) => d.id == id);
      if (draft.status == VoiceDraftStatus.confirmed ||
          draft.candidates.isEmpty) {
        return;
      }
      final pending = draft.candidates
          .where((c) => c.committedTransactionId == null)
          .toList();
      if (!pending.every(eligible)) throw StateError('Incomplete voice draft');
      if (!draft.approved) {
        final ledger = await ref.read(ledgerReadModelProvider.future);
        final activeIds = ledger.activeAccounts.map((a) => a.id).toSet();
        for (final c in pending) {
          final kind = ledger.categories[c.categoryId]?.kind;
          final valid =
              activeIds.contains(c.accountId) &&
              switch (c.transactionType!) {
                TransactionType.expense => kind == CategoryKind.expense,
                TransactionType.income => kind == CategoryKind.income,
                TransactionType.transfer => activeIds.contains(c.toAccountId),
              };
          if (!valid) throw StateError('Invalid draft account or category');
        }
        draft = draft.copyWith(
          approved: true,
          candidates: [
            for (final c in draft.candidates)
              c.copyWith(
                note: draft.title == 'تسجيل صوتي'
                    ? c.note
                    : [draft.title, c.note]
                          .whereType<String>()
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
              ),
          ],
        );
        await _save(draft);
      }
      final useCase = ConfirmVoiceCandidatesUseCase(
        transactionsRepository: ref.read(transactionsRepositoryProvider),
      );
      final result = await useCase.execute(
        captureId: id,
        approvedCandidates: draft.candidates
            .where((c) => c.committedTransactionId == null)
            .toList(),
      );
      final receipts = {
        for (final c in result.committedCandidates) c.candidateId: c,
      };
      await _save(
        draft.copyWith(
          status: result.failedCandidates.isEmpty
              ? VoiceDraftStatus.confirmed
              : VoiceDraftStatus.failed,
          candidates: [
            for (final c in draft.candidates) receipts[c.candidateId] ?? c,
          ],
        ),
      );
      if (result.failedCandidates.isEmpty && ref.mounted) {
        try {
          final settings = await ref.read(settingsControllerProvider.future);
          if (settings.autoDeleteAudioAfterConfirmation) {
            final root = AppDirectories.voiceTempDirectory(_support);
            await LocalAudioRecorderService.deleteRecording(
              _support,
              p.join(root.path, draft.id, 'recording.wav'),
            );
          }
        } catch (_) {
          // Confirmation is already durable. An eligible WAV can be cleaned later.
        }
      }
    } finally {
      _busy.remove(id);
    }
  }
}
