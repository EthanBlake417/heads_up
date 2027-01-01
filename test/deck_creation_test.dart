import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/screens/deck_creator_screen.dart';
import 'package:guess_it/services/ai_word_generator.dart';
import 'package:guess_it/utils/icon_mapping.dart';

void main() {
  group('IconMapping', () {
    test('every icon used by the online decks has its own icon', () {
      const used = ['airplanes', 'animals', 'award', 'basketball', 'bible', 'board_games', 'boombox', 'brands', 'celebrities', 'chess', 'classical', 'compact_disc', 'countries', 'cowboy', 'crown', 'disney', 'fashion', 'food', 'fruit', 'guitar', 'gymnastics', 'headphones', 'history', 'impressions', 'landmarks', 'literature', 'microphone', 'mixed', 'movies', 'music', 'mystery', 'mythology', 'nature', 'objects', 'office', 'professions', 'programming', 'quotes', 'radio', 'ring', 'science', 'scroll', 'sheet_music', 'slang', 'sound_effects', 'sports', 'superheroes', 'technology', 'theater', 'tv_shows', 'video_games', 'vinyl', 'weightlifting', 'wizard'];
      for (final key in used) {
        expect(IconMapping.isKnownKey(key), isTrue, reason: key);
        expect(IconMapping.getIconFromKey(key), isNot(Icons.category),
            reason: key);
      }
    });

    test('old icon names still work', () {
      expect(IconMapping.getIconFromKey('pets'),
          IconMapping.getIconFromKey('animals'));
      expect(IconMapping.getIconFromKey('sports_soccer'),
          IconMapping.getIconFromKey('soccer'));
      expect(IconMapping.getIconFromKey('nonsense'), Icons.category);
    });

    test('no two icon names share an icon', () {
      final icons = IconMapping.availableIcons.values.toList();
      expect(icons.toSet().length, icons.length);
    });
  });

  group('cleanWords', () {
    test('drops duplicates, list markers and blank entries, keeps numbers', () {
      final words = AiWordGenerator.cleanWords(
          ['1. Lion', '- Tiger', 'lion', '  ', 'x', '1984', '7 Up']);
      expect(words, ['Lion', 'Tiger', '1984', '7 Up']);
    });

    test('skips words to avoid and flagged words', () {
      final words =
          AiWordGenerator.cleanWords(['Lion', 'Bear', 'sexy'], avoid: ['bear']);
      expect(words, ['Lion']);
    });
  });

  test('parseWordList splits by lines, then commas', () {
    expect(parseWordList('A\nB C\n\nD'), ['A', 'B C', 'D']);
    expect(parseWordList('A, B,C'), ['A', 'B', 'C']);
    expect(parseWordList('Just one phrase'), ['Just one phrase']);
  });

  test('the AI prompt includes the topic and details', () {
    final prompt = AiWordGenerator.buildPrompt(
        topic: 'Pixar Movies', details: 'For kids', count: 30);
    expect(prompt, contains('Pixar Movies'));
    expect(prompt, contains('For kids'));
    expect(prompt, contains('30'));
  });

  testWidgets('pasting words leads to the review step', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DeckCreatorScreen()));
    await tester.enterText(
        find.widgetWithText(TextField, 'Deck name'), 'Farm Animals');
    final useWords = find.text('Use these words');
    await tester.scrollUntilVisible(useWords, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(
        find.widgetWithText(TextField, 'One per line, or separated by commas'),
        'Cow, Pig, Horse, pig');
    await tester.tap(useWords);
    await tester.pumpAndSettle();

    expect(find.text('Review words'), findsOneWidget);
    expect(find.text('Cow'), findsOneWidget);
    expect(find.text('Save deck (3 words)'), findsOneWidget);
  });

  testWidgets('words can be deleted and the change undone', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DeckCreatorScreen()));
    await tester.enterText(
        find.widgetWithText(TextField, 'Deck name'), 'Farm Animals');
    final useWords = find.text('Use these words');
    await tester.scrollUntilVisible(useWords, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(
        find.widgetWithText(TextField, 'One per line, or separated by commas'),
        'Cow, Pig, Horse');
    await tester.tap(useWords);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('delete_Pig')));
    await tester.pumpAndSettle();
    expect(find.text('Pig'), findsNothing);
    expect(find.text('Save deck (2 words)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('undo_button')));
    await tester.pumpAndSettle();
    expect(find.text('Pig'), findsOneWidget);
    expect(find.text('Save deck (3 words)'), findsOneWidget);

    // Swiping a word away deletes it too.
    await tester.drag(find.text('Horse'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Horse'), findsNothing);
    expect(find.text('Save deck (2 words)'), findsOneWidget);
  });

  testWidgets('a deck needs a name before words can be added', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DeckCreatorScreen()));
    final useWords = find.text('Use these words');
    await tester.scrollUntilVisible(useWords, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(useWords);
    await tester.pump();
    expect(find.text('Give your deck a name first.'), findsOneWidget);
  });
}
