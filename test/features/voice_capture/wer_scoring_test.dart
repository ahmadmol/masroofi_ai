import 'package:flutter_test/flutter_test.dart';
import '../../../tool/script03_score.dart' as score;

void main() {
  test('WER keeps insertions, deletions, substitutions and accepts empty ASR', () {
    expect(score.errors(['a', 'b'], ['a', 'c']), [1, 1, 0, 0]);
    expect(score.errors(['a', 'b'], ['a']), [1, 0, 1, 0]);
    expect(score.errors(['a'], ['a', 'b']), [1, 0, 0, 1]);
    expect(score.errors(['a', 'b'], []), [2, 0, 2, 0]);
    expect(score.errors(['a'], ['a']), [0, 0, 0, 0]);
  });
  test('normalization removes punctuation and diacritics without rewriting numbers', () {
    expect(score.words('أَخدت سلفة، خمسين ألف'), ['اخدت', 'سلفه', 'خمسين', 'الف']);
    expect(score.words('٥٠ 50 خمسين').length, 3);
  });
}
