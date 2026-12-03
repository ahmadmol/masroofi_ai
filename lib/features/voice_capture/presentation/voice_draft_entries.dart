import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_bottom_sheet.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../data/voice_draft_store.dart';
import 'voice_candidate_card.dart';
import 'voice_capture_sheet.dart';
import 'voice_drafts.dart';

extension on VoiceDraftStatus {
  String get label => switch (this) {
    VoiceDraftStatus.processing => 'قيد المعالجة',
    VoiceDraftStatus.waitingForModel => 'بانتظار الاتصال أو التجهيز',
    VoiceDraftStatus.unclearTranscript => 'النص غير واضح',
    VoiceDraftStatus.readyForReview => 'جاهزة للمراجعة',
    VoiceDraftStatus.incomplete => 'غير مكتملة',
    VoiceDraftStatus.failed => 'تعذّر التحليل',
    VoiceDraftStatus.confirmed => 'مؤكدة',
  };

  BadgeTone get tone => switch (this) {
    VoiceDraftStatus.processing => BadgeTone.neutral,
    VoiceDraftStatus.waitingForModel => BadgeTone.warning,
    VoiceDraftStatus.unclearTranscript => BadgeTone.warning,
    VoiceDraftStatus.readyForReview => BadgeTone.brand,
    VoiceDraftStatus.incomplete => BadgeTone.gold,
    VoiceDraftStatus.failed => BadgeTone.expense,
    VoiceDraftStatus.confirmed => BadgeTone.income,
  };

  IconData get icon => switch (this) {
    VoiceDraftStatus.processing => Icons.graphic_eq_rounded,
    VoiceDraftStatus.waitingForModel => Icons.cloud_off_rounded,
    VoiceDraftStatus.unclearTranscript => Icons.hearing_disabled_rounded,
    VoiceDraftStatus.readyForReview => Icons.fact_check_rounded,
    VoiceDraftStatus.incomplete => Icons.edit_note_rounded,
    VoiceDraftStatus.failed => Icons.error_outline_rounded,
    VoiceDraftStatus.confirmed => Icons.check_circle_rounded,
  };

  bool get canRetry =>
      this == VoiceDraftStatus.failed ||
      this == VoiceDraftStatus.waitingForModel ||
      this == VoiceDraftStatus.unclearTranscript;
}

bool _retryable(VoiceDraft d) =>
    d.status.canRetry && !d.approved && d.candidates.isEmpty;

String _draftTime(DateTime utc) {
  final d = utc.toLocal();
  final now = DateTime.now();
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final time =
      '$hour12:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';
  final sameDay =
      d.year == now.year && d.month == now.month && d.day == now.day;
  return sameDay ? 'اليوم $time' : '${d.day}/${d.month} $time';
}

/// تسجيلات أُخفيت بطاقتها في هذه الجلسة (المعرّف + الحالة، لتعود إن تغيّرت).
class _DismissedDrafts extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void dismiss(Iterable<VoiceDraft> drafts) =>
      state = {...state, for (final d in drafts) _signature(d)};
}

String _signature(VoiceDraft d) => '${d.id}:${d.status.name}';

final _dismissedDraftsProvider =
    NotifierProvider<_DismissedDrafts, Set<String>>(_DismissedDrafts.new);

/// بطاقة مدمجة أعلى السجل للتسجيلات الصوتية المعلّقة (مثلاً سُجّلت دون اتصال)
/// مع إعادة المحاولة والمراجعة والإخفاء.
class VoiceDraftEntries extends ConsumerWidget {
  const VoiceDraftEntries({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(voiceDraftsProvider);
    final dismissed = ref.watch(_dismissedDraftsProvider);
    final theme = Theme.of(context);
    final f = context.finance;

    if (state.hasError && state.value == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.s12),
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: Row(
            children: [
              AppIconTile(icon: Icons.mic_off_rounded, color: f.warning),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Text(
                  'تعذّر قراءة التسجيلات الصوتية',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(voiceDraftsProvider),
                child: const Text('إعادة التحميل'),
              ),
            ],
          ),
        ),
      );
    }

    final drafts = state.value ?? const <VoiceDraft>[];
    final pending = drafts
        .where((d) => d.status != VoiceDraftStatus.confirmed)
        .toList();
    if (pending.isEmpty ||
        pending.every((d) => dismissed.contains(_signature(d)))) {
      return const SizedBox.shrink();
    }

    final processing = pending
        .where((d) => d.status == VoiceDraftStatus.processing)
        .length;
    final ready = pending
        .where((d) => d.status == VoiceDraftStatus.readyForReview)
        .length;
    final retryable = pending.where(_retryable).toList();
    final needsAttention = pending.length - processing - ready;
    final summary = [
      if (ready > 0) 'جاهزة: $ready',
      if (processing > 0) 'قيد المعالجة: $processing',
      if (needsAttention > 0) 'تحتاج إجراءً: $needsAttention',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s12),
      child: AppCard(
        key: const ValueKey('voice-drafts-card'),
        backgroundColor: f.surfaceWarm,
        borderColor: f.gold.withValues(alpha: 0.35),
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.s12,
          AppSpacing.s12,
          AppSpacing.s4,
          AppSpacing.s8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    AppIconTile(icon: Icons.mic_rounded, color: f.gold),
                    if (processing > 0)
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: f.gold,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تسجيلات بانتظار المراجعة (${pending.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (summary.isNotEmpty)
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: f.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إخفاء',
                  visualDensity: VisualDensity.compact,
                  color: f.textMuted,
                  onPressed: () => ref
                      .read(_dismissedDraftsProvider.notifier)
                      .dismiss(pending),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: [
                const SizedBox(width: 56),
                if (retryable.isNotEmpty) ...[
                  AppButton.text(
                    height: 40,
                    label: 'إعادة المحاولة',
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: () => _retryAll(context, ref, retryable),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                ],
                AppButton.tonal(
                  height: 40,
                  label: 'مراجعة',
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  onPressed: pending.length == processing
                      ? null
                      : () => _review(context, ref, pending),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _retryAll(BuildContext context, WidgetRef ref, List<VoiceDraft> drafts) {
    final service = ref.read(voiceDraftsProvider.notifier);
    for (final d in drafts) {
      unawaited(service.retry(d.id).catchError((Object _) {}));
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          drafts.length == 1
              ? 'جارٍ إعادة تحليل التسجيل'
              : 'جارٍ إعادة تحليل ${drafts.length} تسجيلات',
        ),
      ),
    );
  }

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    List<VoiceDraft> pending,
  ) async {
    final reviewable = pending
        .where((d) => d.status != VoiceDraftStatus.processing)
        .toList();
    if (reviewable.length == 1) {
      _openEditor(context, reviewable.single);
      return;
    }
    final picked = await AppBottomSheet.show<VoiceDraft>(
      context: context,
      title: 'التسجيلات الصوتية',
      subtitle: 'راجع كل تسجيل ثم أكّده ليُرحَّل إلى السجل',
      child: const _DraftList(),
    );
    if (picked != null && context.mounted) _openEditor(context, picked);
  }

  static void _openEditor(BuildContext context, VoiceDraft draft) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _DraftEditor(draft: draft)));
  }
}

class _DraftList extends ConsumerWidget {
  const _DraftList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final drafts = (ref.watch(voiceDraftsProvider).value ?? const [])
        .where((d) => d.status != VoiceDraftStatus.confirmed)
        .toList();
    if (drafts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
        child: Text(
          'لا تسجيلات معلّقة',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.55,
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: drafts.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s8),
        itemBuilder: (context, index) {
          final draft = drafts[index];
          final busy = draft.status == VoiceDraftStatus.processing;
          return AppCard(
            onTap: busy ? null : () => Navigator.of(context).pop(draft),
            borderRadius: AppRadius.br16,
            padding: const EdgeInsets.all(AppSpacing.s12),
            child: Row(
              children: [
                AppIconTile(
                  icon: draft.status.icon,
                  color: switch (draft.status.tone) {
                    BadgeTone.expense => f.expense,
                    BadgeTone.warning => f.warning,
                    BadgeTone.gold => f.gold,
                    BadgeTone.neutral => f.textMuted,
                    _ => theme.colorScheme.primary,
                  },
                  size: 40,
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        draft.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          AppStatusBadge(
                            label: draft.status.label,
                            tone: draft.status.tone,
                            dense: true,
                          ),
                          const SizedBox(width: AppSpacing.s6),
                          Flexible(
                            child: Text(
                              _draftTime(draft.createdAt),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_retryable(draft))
                  IconButton(
                    tooltip: 'إعادة المحاولة',
                    onPressed: () => unawaited(
                      ref
                          .read(voiceDraftsProvider.notifier)
                          .retry(draft.id)
                          .catchError((Object _) {}),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                  )
                else if (busy)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.s12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  Icon(Icons.chevron_left_rounded, color: f.textFaint),
                if (!busy && !draft.approved)
                  IconButton(
                    tooltip: 'حذف التسجيل',
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('حذف التسجيل؟'),
                          content: const Text(
                            'سيُحذف التسجيل الصوتي ومسودته نهائياً. لن تتأثر حركاتك المحفوظة.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حذف'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await ref
                            .read(voiceDraftsProvider.notifier)
                            .discard(draft.id);
                      }
                    },
                    icon: Icon(Icons.delete_outline_rounded, color: f.expense),
                  ),
              ],
            ),
          );
        },
      ),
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
    final theme = Theme.of(context);
    final f = context.finance;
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

    const gap = SizedBox(height: AppSpacing.s12);

    return Scaffold(
      appBar: AppBar(
        title: const Text('مراجعة التسجيل'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.s16),
            child: Center(
              child: AppStatusBadge(
                label: _draft.status.label,
                tone: _draft.status.tone,
                icon: _draft.status.icon,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s8,
          AppSpacing.s16,
          AppSpacing.s48,
        ),
        children: [
          FadeSlideIn(
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppIconTile(
                        icon: Icons.mic_rounded,
                        color: f.gold,
                        size: 36,
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        child: Text(
                          'ما قلته',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        _draftTime(_draft.createdAt),
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                  gap,
                  TextField(
                    controller: _title,
                    enabled: editable && !_busy,
                    decoration: const InputDecoration(
                      labelText: 'العنوان',
                      border: OutlineInputBorder(borderRadius: AppRadius.br12),
                    ),
                  ),
                  gap,
                  TextField(
                    controller: _text,
                    minLines: 2,
                    maxLines: 5,
                    enabled: editable && !_busy,
                    onChanged: (_) => setState(() => _reviewed = false),
                    decoration: const InputDecoration(
                      labelText: 'النص',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(borderRadius: AppRadius.br12),
                    ),
                  ),
                  if (editable &&
                      (textChanged ||
                          (_draft.candidates.isEmpty &&
                              _draft.text.isNotEmpty))) ...[
                    gap,
                    AppButton.outlined(
                      height: 44,
                      isFullWidth: true,
                      label: 'تحديث الحركات من النص',
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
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
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!textChanged && _draft.candidates.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s16),
            AppSectionHeader(
              title: 'الحركات المستخرجة (${_draft.candidates.length})',
              icon: Icons.receipt_long_rounded,
            ),
          ],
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
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.s12),
                    child: Row(
                      children: [
                        AppIconTile(
                          icon: candidate.committedTransactionId == null
                              ? Icons.hourglass_top_rounded
                              : Icons.check_rounded,
                          color: candidate.committedTransactionId == null
                              ? f.warning
                              : f.income,
                          size: 36,
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                candidate.note ?? candidate.rawFragment,
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                candidate.committedTransactionId == null
                                    ? 'بانتظار إعادة التأكيد'
                                    : 'حُفظت في الدفتر',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          const SizedBox(height: AppSpacing.s8),
          if (editable && !textChanged && _draft.candidates.isNotEmpty) ...[
            AppCard(
              padding: EdgeInsets.zero,
              backgroundColor: _reviewed ? f.surfaceMint : null,
              child: CheckboxListTile(
                value: _reviewed,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _reviewed = value ?? false),
                title: const Text('راجعت النص والمبالغ والعملات'),
                controlAffinity: ListTileControlAffinity.leading,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.br20,
                ),
              ),
            ),
            gap,
          ],
          if (_draft.status != VoiceDraftStatus.confirmed) ...[
            AppButton.filled(
              isFullWidth: true,
              label: 'تأكيد وترحيل إلى الدفتر',
              isLoading: _busy,
              onPressed: _busy || !confirmable
                  ? null
                  : () => _run(() async {
                      if (editable) {
                        await service.saveEdits(await _editedDraft(service));
                      }
                      await service.confirm(_draft.id);
                      if (context.mounted) Navigator.of(context).pop();
                    }),
            ),
            gap,
          ],
          if (editable) ...[
            AppButton.outlined(
              isFullWidth: true,
              label: 'حفظ المسودة',
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await service.saveEdits(await _editedDraft(service));
                      if (context.mounted) Navigator.of(context).pop();
                    }),
            ),
            gap,
          ],
          if (_draft.status.canRetry &&
              !_draft.approved &&
              _draft.candidates.isEmpty &&
              !textChanged) ...[
            AppButton.tonal(
              isFullWidth: true,
              label: 'إعادة تحليل التسجيل',
              icon: const Icon(Icons.refresh_rounded, size: 18),
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await service.retry(_draft.id);
                      if (context.mounted) Navigator.of(context).pop();
                    }),
            ),
            gap,
          ],
          if (_draft.status == VoiceDraftStatus.waitingForModel)
            AppButton.text(
              isFullWidth: true,
              label: 'تجهيز الإضافة بالصوت',
              icon: const Icon(Icons.mic_none_rounded, size: 18),
              onPressed: _busy ? null : () => showVoiceCaptureSheet(context),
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
