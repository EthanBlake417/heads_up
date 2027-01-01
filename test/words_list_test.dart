import 'package:flutter_test/flutter_test.dart';
import 'package:guess_it/services/firebase_service.dart';

void main() {
  test('a deck document words list becomes word models', () {
    final words =
        FirebaseService.wordsFromList('deck1', ['Cow', '', 42, ' ', 'Pig']);
    expect(words.map((w) => w.word), ['Cow', 'Pig']);
    expect(words.map((w) => w.id), ['deck1_w0', 'deck1_w1']);
    expect(words.every((w) => w.categoryId == 'deck1'), isTrue);
  });
}
