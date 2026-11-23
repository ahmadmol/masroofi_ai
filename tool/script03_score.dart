// Raw human microphone evidence only. Set ANDROID_SERIAL before scoring.
import 'dart:convert';
import 'dart:io';

List<String> words(String text) => text
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
    .trim()
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .toList();

// Each cell stores distance, substitutions, deletions, insertions.
List<int> errors(List<String> reference, List<String> hypothesis) {
  var previous = List.generate(hypothesis.length + 1, (i) => [i, 0, 0, i]);
  for (var i = 1; i <= reference.length; i++) {
    final current = <List<int>>[
      [i, 0, i, 0],
    ];
    for (var j = 1; j <= hypothesis.length; j++) {
      if (reference[i - 1] == hypothesis[j - 1]) {
        current.add(List.of(previous[j - 1]));
      } else {
        final sub = List<int>.of(previous[j - 1]);
        sub[0]++;
        sub[1]++;
        final del = List<int>.of(previous[j]);
        del[0]++;
        del[2]++;
        final ins = List<int>.of(current[j - 1]);
        ins[0]++;
        ins[3]++;
        var best = sub;
        for (final option in [del, ins]) {
          if (option[0] < best[0]) best = option;
        }
        current.add(best);
      }
    }
    previous = current;
  }
  return previous.last;
}

void main(List<String> args) {
  final deviceSerial = Platform.environment['ANDROID_SERIAL'];
  if (deviceSerial == null || deviceSerial.trim().isEmpty) {
    stderr.writeln('Set ANDROID_SERIAL to the physical device serial.');
    exitCode = 64;
    return;
  }
  final input = File('docs/evidence/script03/human_results.json');
  final rows = jsonDecode(input.readAsStringSync()) as List;
  final details = <Map<String, dynamic>>[];
  var n = 0, s = 0, d = 0, i = 0;
  var amounts = 0, currencies = 0, categories = 0, intents = 0;
  for (final row in rows) {
    final actual = row['actual'];
    if (actual == null) continue;
    if (actual['source'] != 'physical_android_microphone' ||
        actual['rawTranscriptUnedited'] != true ||
        actual['humanAttested'] != true ||
        actual['deviceSerial'] != deviceSerial ||
        actual['capturedAt'] == null ||
        actual['appVersion'] == null ||
        actual['captureId'] == null ||
        actual['transcript'] is! String) {
      throw FormatException(
        'Row ${row['id']}: missing human/raw/device evidence',
      );
    }
    final expected = row['expected'];
    final reference = words(row['expectedText']);
    final edits = errors(reference, words(actual['transcript']));
    n += reference.length;
    s += edits[1];
    d += edits[2];
    i += edits[3];
    if (actual['amountSpokenUnits'] == expected['amountSpokenUnits']) amounts++;
    if (actual['currency'] == expected['currency'] &&
        actual['era'] == expected['era']) {
      currencies++;
    }
    if (actual['categoryOrDebt'] == expected['categoryOrDebt']) categories++;
    if (actual['intent'] == expected['intent']) intents++;
    details.add({
      'id': row['id'],
      'N': reference.length,
      'S': edits[1],
      'D': edits[2],
      'I': edits[3],
      'wer': edits[0] / reference.length,
    });
  }
  final count = details.length;
  Map<String, dynamic> accuracy(int correct) => {
    'correct': correct,
    'evaluated': count,
    'accuracy': count == 0 ? null : correct / count,
  };
  final report = {
    'generatedAtUtc': DateTime.now().toUtc().toIso8601String(),
    'gate': 'BLOCKED_PHYSICAL_DEVICE',
    'reason':
        'Requires ten actual human trials, physical lifecycle/offline checks and explicit human sign-off.',
    'humanTrials': count,
    'requiredTrials': 10,
    'N': n,
    'S': s,
    'D': d,
    'I': i,
    'wer': n == 0 ? null : (s + d + i) / n,
    'amount': accuracy(amounts),
    'currencyAndEra': accuracy(currencies),
    'categoryOrDebt': accuracy(categories),
    'intent': accuracy(intents),
    'rows': details,
  };
  final encoded = const JsonEncoder.withIndent('  ').convert(report);
  File('docs/evidence/script03/metrics.json').writeAsStringSync('$encoded\n');
  stdout.writeln(encoded);
}
