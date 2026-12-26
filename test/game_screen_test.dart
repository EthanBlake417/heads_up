import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guess_it/game/game_feedback.dart';
import 'package:guess_it/screens/game_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records feedback instead of touching audio/vibration/wakelock plugins.
class FakeFeedback implements GameFeedback {
  final List<String> sounds = [];
  final List<int> vibrations = [];
  bool? screenOn;
  bool disposed = false;

  @override
  set soundEnabled(bool value) {}

  @override
  void playSound(String asset) => sounds.add(asset);

  @override
  void vibrate(int milliseconds) => vibrations.add(milliseconds);

  @override
  void keepScreenOn(bool on) => screenOn = on;

  @override
  void dispose() => disposed = true;
}

const deck = ['Apple', 'Banana', 'Cherry'];

void main() {
  late FakeFeedback feedback;
  late StreamController<double> tilt;

  setUp(() {
    SharedPreferences.setMockInitialValues({'gameDuration': 5});
    feedback = FakeFeedback();
    tilt = StreamController<double>.broadcast();
  });

  tearDown(() => tilt.close());

  Future<void> pumpGame(
    WidgetTester tester, {
    List<String> words = deck,
    List<String>? usedWords,
    Stream<double> Function()? tiltStream,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: GameScreen(
        deckName: 'Fruit',
        usedWords: usedWords ?? [],
        loadWords: (_) async => List.of(words),
        tiltStream: tiltStream ?? () => tilt.stream,
        feedback: feedback,
        clock: tester.binding.clock,
      ),
    ));
    await tester.pump(); // settings + words load
    await tester.pump();
  }

  Future<void> sendTilt(WidgetTester tester, double z,
      [Duration after = const Duration(milliseconds: 50)]) async {
    tilt.add(z);
    await tester.pump(after);
  }

  /// Phone level on the forehead, then the 3-2-1-GO countdown.
  Future<void> startRound(WidgetTester tester) async {
    await sendTilt(tester, 0.5, const Duration(milliseconds: 600));
    await sendTilt(tester, 0.5); // held long enough: countdown starts
    expect(find.text('3'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    // Tilts are ignored briefly after a word appears.
    await tester.pump(const Duration(milliseconds: 300));
  }

  String wordOnScreen() =>
      deck.firstWhere((w) => find.text(w).evaluate().isNotEmpty,
          orElse: () => '<none>');

  /// Removes the game screen so its timers are cancelled.
  Future<void> closeGame(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('placing the phone starts a countdown, then shows a word',
      (tester) async {
    await pumpGame(tester);
    expect(find.text('Place on Forehead'), findsOneWidget);

    await startRound(tester);

    expect(find.text('Time: 5'), findsOneWidget);
    expect(deck, contains(wordOnScreen()));
    await closeGame(tester);
  });

  testWidgets('phone held upright does not start the countdown',
      (tester) async {
    await pumpGame(tester);
    for (var i = 0; i < 10; i++) {
      await sendTilt(tester, 9.8, const Duration(milliseconds: 200));
    }
    expect(find.text('Place on Forehead'), findsOneWidget);
    await closeGame(tester);
  });

  testWidgets('tilting down scores, returning to level shows the next word',
      (tester) async {
    await pumpGame(tester);
    await startRound(tester);
    final first = wordOnScreen();

    await sendTilt(tester, -9.5, const Duration(milliseconds: 200));
    await sendTilt(tester, -9.5);
    expect(find.text('CORRECT!'), findsOneWidget);
    expect(feedback.sounds, contains('correct.mp3'));

    await sendTilt(tester, 0.0, const Duration(milliseconds: 400));
    final second = wordOnScreen();
    expect(deck, contains(second));
    expect(second, isNot(first));
    await closeGame(tester);
  });

  testWidgets('tilting up passes', (tester) async {
    await pumpGame(tester);
    await startRound(tester);

    await sendTilt(tester, 9.5, const Duration(milliseconds: 200));
    await sendTilt(tester, 9.5);
    expect(find.text('PASS'), findsOneWidget);
    await closeGame(tester);
  });

  testWidgets('round ends at 0 and shows results with the score',
      (tester) async {
    await pumpGame(tester);
    await startRound(tester);
    await sendTilt(tester, -9.5, const Duration(milliseconds: 200));
    await sendTilt(tester, -9.5);
    await sendTilt(tester, 0.0);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text("Time's Up!"), findsOneWidget);

    await tester.pump(const Duration(seconds: 1)); // navigate to results
    await tester.pump(const Duration(seconds: 3)); // score count-up, confetti
    expect(find.text('Game Over!'), findsOneWidget);
    expect(find.text('Score: 1'), findsOneWidget);
    await closeGame(tester);
  });

  testWidgets('running out of words ends the round early', (tester) async {
    await pumpGame(tester, words: ['Apple']);
    await startRound(tester);
    expect(find.text('Apple'), findsOneWidget);

    await sendTilt(tester, -9.5, const Duration(milliseconds: 200));
    await sendTilt(tester, -9.5);
    await sendTilt(tester, 0.0);

    expect(find.text('Out of Words!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Score: 1'), findsOneWidget);
    await closeGame(tester);
  });

  testWidgets('a deck with every word already played shows a way back',
      (tester) async {
    await pumpGame(tester, usedWords: List.of(deck));
    expect(find.textContaining('No words left'), findsOneWidget);
    expect(find.text('Back to Decks'), findsOneWidget);
    await closeGame(tester);
  });

  testWidgets('keeps the screen on during the round and releases it after',
      (tester) async {
    await pumpGame(tester);
    expect(feedback.screenOn, isTrue);
    await closeGame(tester);
    expect(feedback.screenOn, isFalse);
    expect(feedback.disposed, isTrue);
  });

  group('tap mode', () {
    testWidgets('switches to taps when the sensor sends nothing',
        (tester) async {
      await pumpGame(tester,
          tiltStream: () => const Stream<double>.empty().asBroadcastStream());
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Tap to Start'), findsOneWidget);
      await closeGame(tester);
    });

    testWidgets('switches to taps when the sensor reports an error',
        (tester) async {
      await pumpGame(tester,
          tiltStream: () => Stream<double>.error(Exception('no sensor')));
      await tester.pump();
      expect(find.text('Tap to Start'), findsOneWidget);
      await closeGame(tester);
    });

    testWidgets('right side scores, left side passes', (tester) async {
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpGame(tester,
          tiltStream: () => Stream<double>.error(Exception('no sensor')));
      await tester.pump();

      await tester.tapAt(const Offset(800, 400)); // start
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Tap here: CORRECT ▶'), findsOneWidget);

      await tester.tapAt(const Offset(1400, 400));
      await tester.pump();
      expect(find.text('CORRECT!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 700)); // next word
      expect(deck, contains(wordOnScreen()));

      await tester.tapAt(const Offset(200, 400));
      await tester.pump();
      expect(find.text('PASS'), findsOneWidget);
      await closeGame(tester);
    });
  });
}
