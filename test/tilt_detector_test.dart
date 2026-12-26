import 'package:flutter_test/flutter_test.dart';
import 'package:guess_it/game/tilt_detector.dart';
import 'package:guess_it/utils/game_constants.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
  final confirmMs = GameConstants.positionConfirmTime.inMilliseconds;
  final lockMs = GameConstants.wordChangeDelay.inMilliseconds;

  group('TiltDetector', () {
    late TiltDetector d;
    setUp(() => d = TiltDetector());

    test('tilt down and hold scores correct', () {
      expect(d.update(-9.5, at(0)), TiltAction.none);
      expect(d.state, TiltState.correctPosition);
      expect(d.update(-9.5, at(confirmMs ~/ 2)), TiltAction.none);
      expect(d.update(-9.5, at(confirmMs)), TiltAction.correct);
      expect(d.state, TiltState.actionTriggered);
    });

    test('tilt up and hold passes', () {
      d.update(9.5, at(0));
      expect(d.update(9.5, at(confirmMs)), TiltAction.pass);
    });

    test('a quick flick that is not held does nothing', () {
      d.update(-9.5, at(0));
      expect(d.update(-2.0, at(50)), TiltAction.none);
      expect(d.state, TiltState.neutral);
      expect(d.update(-2.0, at(confirmMs + 50)), TiltAction.none);
    });

    test('readings between trigger and reset thresholds keep the hold going',
        () {
      d.update(-9.5, at(0));
      expect(d.update(-6.0, at(confirmMs)), TiltAction.correct);
    });

    test('action fires once, then next word only after returning to neutral',
        () {
      d.update(-9.5, at(0));
      expect(d.update(-9.5, at(confirmMs)), TiltAction.correct);
      expect(d.update(-9.5, at(confirmMs + 100)), TiltAction.none);
      expect(d.update(-6.0, at(confirmMs + 200)), TiltAction.none);
      expect(d.update(0.5, at(confirmMs + 300)), TiltAction.next);
      expect(d.state, TiltState.neutral);
    });

    test('readings are ignored briefly after a word change', () {
      d.update(-9.5, at(0));
      d.update(-9.5, at(confirmMs));
      d.update(0.0, at(1000)); // next word
      expect(d.update(-9.5, at(1000 + lockMs - 1)), TiltAction.none);
      expect(d.state, TiltState.neutral);
      d.update(-9.5, at(1000 + lockMs));
      expect(d.state, TiltState.correctPosition);
    });

    test('reset locks out readings at round start', () {
      d.reset(at(0));
      d.update(-9.5, at(10));
      expect(d.state, TiltState.neutral);
    });
  });

  group('PlacementDetector', () {
    final holdMs = GameConstants.placementHoldTime.inMilliseconds;

    test('needs to be held level for the hold time', () {
      final p = PlacementDetector();
      expect(p.update(1.0, at(0)), isFalse);
      expect(p.update(1.0, at(holdMs - 1)), isFalse);
      expect(p.update(1.0, at(holdMs)), isTrue);
    });

    test('moving off level restarts the hold', () {
      final p = PlacementDetector();
      p.update(1.0, at(0));
      expect(p.update(8.0, at(holdMs ~/ 2)), isFalse);
      expect(p.update(1.0, at(holdMs)), isFalse);
      expect(p.update(1.0, at(holdMs * 2)), isTrue);
    });

    test('phone held upright never starts the countdown', () {
      final p = PlacementDetector();
      for (var ms = 0; ms <= 2000; ms += 100) {
        expect(p.update(9.8, at(ms)), isFalse);
      }
    });
  });
}
