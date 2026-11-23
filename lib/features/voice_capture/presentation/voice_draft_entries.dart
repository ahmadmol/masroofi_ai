import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_names.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../data/voice_draft_store.dart';
import 'voice_candidate_card.dart';
import 'voice_drafts.dart';

extension on VoiceDraftStatus {
  String get label => switch (this) {
    VoiceDraftStatus.processing => 'قيد المعالجة',
    VoiceDraftStatus.waitingForModel => 'بانتظار تجهيز الإضافة بالصوت',
    VoiceDraftStatus.unclearTranscript => 'النص غير واضح',
    VoiceDraftStatus.readyForReview => 'جاهزة للمراجعة',
    VoiceDraftStatus.incomplete => 'غير مكتملة',
    VoiceDraftStatus.failed => 'تعذّر التفريغ',
    VoiceDraftStatus.confirmed => 'مؤكدة',
  };

  bool get canRetry =>
      this == VoiceDraftStatus.failed ||
      this == VoiceDraftStatus.waitingForModel ||
      this == VoiceDraftStatus.unclearTranscript;
}

class VoiceDraftEntries extends ConsumerWidget {
  const VoiceDraftEntries({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(voiceDraftsProvider);
    final drafts = state.value ?? [];
    final pending = drafts.where(
      (draft) => draft.status != VoiceDraftStatus.confirmed,
    );
    final processing = pending
        .where((draft) => draft.status == VoiceDraftStatus.processing)
        .length;
    final ready = pending
        .where((draft) => draft.status == VoiceDraftStatus.readyForReview)
        .length;
    final needsAttention = pending.length - processing - ready;
    return ExpansionTile(
      title: const Text('مسودات الصوت'),
      subtitle: Text(
        state.hasError
            ? 'تعذر قراءة المسودات'
            : state.isLoading && drafts.isEmpty
            ? 'جارٍ تحميل المسودات'
            : [
                if (pending.isEmpty)
                  'لا مسودات معلّقة'
                else
                  'المسودات المعلّقة: ${pending.length}',
                if (processing > 0) 'قيد المعالجة: $processing',
                if (ready > 0) 'جاهزة للمراجعة: $ready',
                if (needsAttention > 0) 'تحتاج إجراءً: $needsAttention',
              ].join(' · '),
      ),
      leading: const Icon(Icons.mic_none_rounded),
      children: [
        if (state.hasError)
          TextButton(
            onPressed: () => ref.invalidate(voiceDraftsProvider),
            child: const Text('إعادة تحميل المسودات'),
          ),
        SizedBox(
          height: drafts.isEmpty ? 0 : 170,
          child: ListView.builder(
            itemCount: drafts.length,
            itemBuilder: (context, index) {
              final draft = drafts[index];
              return ListTile(
                title: Text(draft.title),
                subtitle: Text(draft.status.label),
                onTap: draft.status == VoiceDraftStatus.processing
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _DraftEditor(draft: draft),
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DraftEditor extends ConsumerStatefulWidget {
  const _DraftEditor({required this.draft});
  final VoiceDraft draft;
  @override
  ConsumerState<_DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends ConsumerState<_DraftEditor> {
  late VoiceDraft _draft = widget.draft;
  late final _title = TextEditingController(text: _draft.title);
  late final _text = TextEditingController(text: _draft.text);
  bool _busy = false;
  bool _reviewed = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر إكمال العملية')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.read(voiceDraftsProvider.notifier);
    final ledger = ref.watch(ledgerReadModelProvider).value;
    final editable =
        !_draft.approved && _draft.status != VoiceDraftStatus.confirmed;
    final textChanged = _text.text != _draft.text;
    final confirmable =
        !textChanged &&
        (_reviewed || _draft.approved) &&
        _draft.candidates.isNotEmpty &&
        _draft.candidates
            .where((c) => c.committedTransactionId == null)
            .every(VoiceDrafts.eligible);
    return Scaffold(
      appBar: AppBar(title: Text(_draft.status.label)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            enabled: editable && !_busy,
            decoration: const InputDecoration(labelText: 'العنوان'),
          ),
          TextField(
            controller: _text,
            minLines: 2,
            maxLines: 5,
            enabled: editable && !_busy,
            onChanged: (_) => setState(() => _reviewed = false),
            decoration: const InputDecoration(labelText: 'النص'),
          ),
          if (editable &&
              (textChanged ||
                  (_draft.candidates.isEmpty && _draft.text.isNotEmpty)))
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final updated = await _editedDraft(
                        service,
                        reparse: true,
                      );
                      if (mounted) {
                        setState(() {
                          _draft = updated;
                          _reviewed = false;
                        });
                      }
                    }),
              child: const Text('تحديث الحركات من النص'),
            ),
          if (!textChanged)
            for (final (index, candidate) in _draft.candidates.indexed)
              if (editable)
                IgnorePointer(
                  ignoring: _busy,
                  child: VoiceCandidateCard(
                    key: ValueKey(candidate.candidateId),
                    candidate: candidate,
                    index: index,
                    accounts: ledger?.activeAccounts.toList() ?? [],
                    categories: ledger?.categories.values.toList() ?? [],
                    onChanged: (updated) => setState(() {
                      final all = [..._draft.candidates];
                      all[index] = updated;
                      _draft = _draft.copyWith(candidates: all);
                      _reviewed = false;
                    }),
                    onRemove: () => setState(() {
                      _draft = _draft.copyWith(
                        candidates: _draft.candidates
                            .where(
                              (c) => c.candidateId != candidate.candidateId,
                            )
                            .toList(),
                      );
                      _reviewed = false;
                    }),
                  ),
                )
              else
                ListTile(
                  title: Text(candidate.note ?? candidate.rawFragment),
                  subtitle: Text(
                    candidate.committedTransactionId == null
                        ? 'بانتظار إعادة التأكيد'
                        : 'حُفظت في الدفتر',
                  ),
                ),
          if (editable)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await service.saveEdits(await _editedDraft(service));
                      if (context.mounted) Navigator.of(context).pop();
                    }),
              child: const Text('حفظ المسودة'),
            ),
          if (_draft.status == VoiceDraftStatus.waitingForModel)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => context.push(RouteNames.voiceCapture),
              child: const Text('تجهيز الإضافة بالصوت'),
            ),
          if (_draft.status.canRetry &&
              !_draft.approved &&
              _draft.candidates.isEmpty &&
              !textChanged)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await service.retry(_draft.id);
                      if (context.mounted) Navigator.of(context).pop();
                    }),
              child: const Text('إعادة التفريغ'),
            ),
          if (editable && !textChanged && _draft.candidates.isNotEmpty)
            CheckboxListTile(
              value: _reviewed,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _reviewed = value ?? false),
              title: const Text('راجعت النص والمبالغ والعملات'),
            ),
          if (_draft.status != VoiceDraftStatus.confirmed)
            FilledButton(
              onPressed: _busy || !confirmable
                  ? null
                  : () => _run(() async {
                      if (editable) {
                        await service.saveEdits(await _editedDraft(service));
                      }
                      await service.confirm(_draft.id);
                      if (context.mounted) Navigator.of(context).pop();
                    }),
              child: const Text('تأكيد وترحيل إلى الدفتر'),
            ),
        ],
      ),
    );
  }

  Future<VoiceDraft> _editedDraft(
    VoiceDrafts service, {
    bool reparse = false,
  }) async {
    final text = _text.text;
    final title = _title.text.trim();
    final candidates = !reparse && text == _draft.text
        ? _draft.candidates
        : await service.extract(_draft, text);
    return _draft.copyWith(
      text: text,
      title: title.isEmpty ? 'تسجيل صوتي' : title,
      candidates: candidates,
    );
  }
}
