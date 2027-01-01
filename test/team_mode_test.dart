import 'package:flutter_test/flutter_test.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:guess_it/screens/results_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final match = TeamMatch.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await match.load();
    match.names = ['Team 1', 'Team 2'];
    await match.resetScores();
  });

  test('rounds add to the team that played and pass the turn on', () async {
    expect(match.finishRound(3), 0);
    expect(match.finishRound(5), 1);
    expect(match.scores, [3, 5]);
    expect(match.current, 0);
  });

  test('scores and names survive a reload', () async {
    await match.setEnabled(true);
    await match.rename(0, 'Cats');
    await match.addTeam();
    match.finishRound(4);
    await Future<void>.delayed(Duration.zero);
    await match.load();
    expect(match.enabled, isTrue);
    expect(match.names, ['Cats', 'Team 2', 'Team 3']);
    expect(match.scores, [4, 0, 0]);
    expect(match.current, 1);
  });

  test('removing a team keeps the turn valid', () async {
    await match.addTeam();
    await match.setCurrent(2);
    await match.removeTeam(2);
    expect(match.names.length, 2);
    expect(match.current, 1);
    await match.removeTeam(0);
    expect(match.names.length, 2, reason: 'never fewer than two teams');
  });

  testWidgets('tapping a word fixes the score and the team total',
      (tester) async {
    await match.setEnabled(true);
    await tester.pumpWidget(MaterialApp(
      home: ResultsScreen(
        score: 1,
        deckName: 'Animals',
        correctWords: const ['Dog'],
        passedWords: const ['Cat'],
        usedWords: [],
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Score: 1'), findsOneWidget);
    expect(match.scores, [1, 0]);
    expect(find.text('Next: Team 2'), findsOneWidget);

    // Cat was really guessed: move it to correct.
    await tester.ensureVisible(find.byKey(const ValueKey('result_Cat')));
    await tester.tap(find.byKey(const ValueKey('result_Cat')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Score: 2'), findsOneWidget);
    expect(match.scores, [2, 0]);

    // And Dog was a wrong flip.
    await tester.ensureVisible(find.byKey(const ValueKey('result_Dog')));
    await tester.tap(find.byKey(const ValueKey('result_Dog')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Score: 1'), findsOneWidget);
    expect(match.scores, [1, 0]);
    await match.setEnabled(false);
  });
}
