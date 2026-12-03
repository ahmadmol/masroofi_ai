import 'dart:convert';
import 'dart:io';

import '../../../core/money/currency_era.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/extraction_candidate.dart';

enum VoiceDraftStatus {
  processing,
  waitingForModel,
  unclearTranscript,
  readyForReview,
  incomplete,
  failed,
  confirmed,
}

class VoiceDraft {
  const VoiceDraft({
    required this.id,
    required this.createdAt,
    required this.status,
    this.title = 'تسجيل صوتي',
    this.raw = '',
    this.text = '',
    this.candidates = const [],
    this.approved = false,
  });

  final String id;
  final DateTime createdAt;
  final VoiceDraftStatus status;
  final String title;
  final String raw;
  final String text;
  final List<ExtractionCandidate> candidates;
  // Durable explicit approval, so a partial write can only retry the same payload.
  final bool approved;

  VoiceDraft copyWith({
    VoiceDraftStatus? status,
    String? title,
    String? raw,
    String? text,
    List<ExtractionCandidate>? candidates,
    bool? approved,
  }) => VoiceDraft(
    id: id,
    createdAt: createdAt,
    status: status ?? this.status,
    title: title ?? this.title,
    raw: raw ?? this.raw,
    text: text ?? this.text,
    candidates: candidates ?? this.candidates,
    approved: approved ?? this.approved,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'date': createdAt.toIso8601String(),
    'status': status.name,
    'title': title,
    'raw': raw,
    'text': text,
    'approved': approved,
    'candidates': candidates
        .map(
          (c) => {
            'id': c.candidateId,
            'raw': c.rawFragment,
            'normalized': c.normalizedText,
            'intent': c.intent.name,
            'type': c.transactionType?.name,
            'amount': c.amountNewSypQirsh,
            'spoken': c.rawAmountText,
            'era': c.enteredCurrencyEra.code,
            'rule': c.conversionRuleVersion,
            'account': c.accountId,
            'destination': c.toAccountId,
            'category': c.categoryId,
            'date': c.occurredAtUtc.toIso8601String(),
            'note': c.note,
            if (c.contactName != null) 'contact': c.contactName,
            'review': c.reviewStatus.name,
            'receipt': c.committedTransactionId,
            'ambiguities': c.ambiguities.map((a) => a.name).toList(),
          },
        )
        .toList(),
  };

  factory VoiceDraft.fromJson(Map<String, dynamic> json) => VoiceDraft(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['date'] as String),
    status: VoiceDraftStatus.values.byName(json['status'] as String),
    title: json['title'] as String,
    raw: json['raw'] as String,
    text: json['text'] as String,
    approved: json['approved'] == true,
    candidates: [
      for (final c in (json['candidates'] as List).cast<Map<String, dynamic>>())
        ExtractionCandidate(
          candidateId: c['id'] as String,
          captureId: json['id'] as String,
          rawFragment: c['raw'] as String,
          normalizedText: c['normalized'] as String,
          intent: TransactionIntent.values.byName(c['intent'] as String),
          transactionType: c['type'] == null
              ? null
              : TransactionType.values.byName(c['type'] as String),
          amountNewSypQirsh: c['amount'] as int?,
          rawAmountText: c['spoken'] as String?,
          enteredCurrencyEra: CurrencyEra.fromCode(c['era'] as String?),
          conversionRuleVersion: c['rule'] as String,
          accountId: c['account'] as String?,
          toAccountId: c['destination'] as String?,
          categoryId: c['category'] as String?,
          occurredAtUtc: DateTime.parse(c['date'] as String),
          note: c['note'] as String?,
          contactName: c['contact'] as String?,
          committedTransactionId: c['receipt'] as String?,
          reviewStatus: CandidateReviewStatus.values.byName(
            c['review'] as String,
          ),
          ambiguities: (c['ambiguities'] as List)
              .cast<String>()
              .map(AmbiguityReason.values.byName)
              .toList(),
        ),
    ],
  );
}

/// One atomic snapshot per capture, outside the financial event store.
class VoiceDraftStore {
  VoiceDraftStore(this.directory);
  final Directory directory;

  Future<List<VoiceDraft>> readAll() async {
    await directory.create(recursive: true);
    final drafts = <VoiceDraft>[];
    await for (final file in directory.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      drafts.add(
        VoiceDraft.fromJson(
          jsonDecode(await file.readAsString()) as Map<String, dynamic>,
        ),
      );
    }
    return drafts..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> write(VoiceDraft draft) async {
    if (!RegExp(r'^(quick|cap)_[a-f0-9-]+$').hasMatch(draft.id)) {
      throw ArgumentError('Invalid voice draft id');
    }
    await directory.create(recursive: true);
    final path = '${directory.path}/${draft.id}.json';
    final temporary = File('$path.tmp');
    await temporary.writeAsString(jsonEncode(draft.toJson()), flush: true);
    await temporary.rename(path);
  }

  /// حذف مسودة (ملف JSON فقط؛ الصوت يُحذف عبر خدمة التسجيل الآمنة).
  Future<void> delete(String id) async {
    if (!RegExp(r'^(quick|cap)_[a-f0-9-]+$').hasMatch(id)) {
      throw ArgumentError('Invalid voice draft id');
    }
    final file = File('${directory.path}/$id.json');
    if (await file.exists()) await file.delete();
  }
}
