List<String> asrWords(String text) => text
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .toList();

Map<String, dynamic> asrWordError(String reference, String hypothesis) {
  final ref = asrWords(reference), hyp = asrWords(hypothesis);
  var prev = List.generate(hyp.length + 1, (j) => [j, 0, 0, j]);
  for (var i = 1; i <= ref.length; i++) {
    final row = <List<int>>[
      [i, 0, i, 0],
    ];
    for (var j = 1; j <= hyp.length; j++) {
      if (ref[i - 1] == hyp[j - 1]) {
        row.add(List.of(prev[j - 1]));
        continue;
      }
      final sub = List<int>.of(prev[j - 1]);
      sub[0]++;
      sub[1]++;
      final del = List<int>.of(prev[j]);
      del[0]++;
      del[2]++;
      final ins = List<int>.of(row[j - 1]);
      ins[0]++;
      ins[3]++;
      var best = sub;
      for (final candidate in [del, ins]) {
        if (candidate[0] < best[0]) best = candidate;
      }
      row.add(best);
    }
    prev = row;
  }
  return {
    'N': ref.length,
    'S': prev.last[1],
    'D': prev.last[2],
    'I': prev.last[3],
    'wer': ref.isEmpty ? null : prev.last[0] / ref.length,
  };
}

/// Each input represents one distinct, human-confirmed prompt in the session.
Map<String, Object?> summarizeAsrTrials(Iterable<Map<String, dynamic>> trials) {
  var count = 0, words = 0, edits = 0, amounts = 0, eras = 0;
  var intents = 0, categories = 0, categoryTrials = 0, critical = 0;
  var offline = 0, conditions = 0;
  final durations = <int>[];
  for (final trial in trials) {
    final error = trial['wordError'] as Map<String, dynamic>;
    words += error['N'] as int;
    edits += (error['S'] as int) + (error['D'] as int) + (error['I'] as int);
    if (trial['amountsMatch'] == true) amounts++;
    if (trial['erasMatch'] == true) eras++;
    if (trial['intentsMatch'] == true) intents++;
    if (trial['categoriesMatch'] is bool) {
      categoryTrials++;
      if (trial['categoriesMatch'] == true) categories++;
    }
    if (trial['financialCriticalError'] == true) critical++;
    if (trial['airplaneMode'] == true) offline++;
    if (trial['conditionVerified'] == true) conditions++;
    if (trial['inferenceMs'] is int) durations.add(trial['inferenceMs'] as int);
    count++;
  }
  return {
    'promptsEvaluated': count,
    'referenceWords': words,
    'wordEdits': edits,
    'corpusWer': words == 0 ? null : edits / words,
    'exactAmountMatchRate': count == 0 ? null : amounts / count,
    'exactEraMatchRate': count == 0 ? null : eras / count,
    'exactIntentMatchRate': count == 0 ? null : intents / count,
    'categoryTrialsAnnotated': categoryTrials,
    'exactCategoryMatchRate': categoryTrials == 0
        ? null
        : categories / categoryTrials,
    'sentencesWithCriticalFinancialErrors': critical,
    'airplaneModeTrials': offline,
    'humanConditionConfirmedTrials': conditions,
    'meanInferenceMs': durations.isEmpty
        ? null
        : durations.reduce((a, b) => a + b) / durations.length,
    'maxInferenceMs': durations.isEmpty
        ? null
        : durations.reduce((a, b) => a > b ? a : b),
  };
}
