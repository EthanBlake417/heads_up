import 'package:guess_it/utils/game_constants.dart';

/// What the game should do in response to an accelerometer reading.
enum TiltAction {
  /// Nothing to do.
  none,

  /// The phone was tilted down and held: the word was guessed.
  correct,

  /// The phone was tilted up and held: the word was passed.
  pass,

  /// The phone came back to neutral after a correct/pass: show the next word.
  next,
}

enum TiltState { neutral, correctPosition, passPosition, actionTriggered }

/// Turns Z-axis accelerometer readings into game actions.
///
/// Pure Dart with the clock passed in, so it can be unit-tested without
/// sensors or widgets.
class TiltDetector {
  TiltState _state = TiltState.neutral;
  DateTime? _stateEnteredAt;
  DateTime? _lockedUntil;

  TiltState get state => _state;

  /// Back to neutral, ignoring readings for [GameConstants.wordChangeDelay]
  /// so a new word can't be scored by the motion that revealed it.
  void reset(DateTime now) {
    _state = TiltState.neutral;
    _stateEnteredAt = null;
    _lockedUntil = now.add(GameConstants.wordChangeDelay);
  }

  TiltAction update(double z, DateTime now) {
    if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
      return TiltAction.none;
    }

    switch (_state) {
      case TiltState.neutral:
        if (z <= GameConstants.correctTriggerThreshold) {
          _enter(TiltState.correctPosition, now);
        } else if (z >= GameConstants.passTriggerThreshold) {
          _enter(TiltState.passPosition, now);
        }
        return TiltAction.none;

      case TiltState.correctPosition:
        if (z > GameConstants.correctResetThreshold) {
          _enter(TiltState.neutral, now);
        } else if (_heldLongEnough(now)) {
          _enter(TiltState.actionTriggered, now);
          return TiltAction.correct;
        }
        return TiltAction.none;

      case TiltState.passPosition:
        if (z < GameConstants.passResetThreshold) {
          _enter(TiltState.neutral, now);
        } else if (_heldLongEnough(now)) {
          _enter(TiltState.actionTriggered, now);
          return TiltAction.pass;
        }
        return TiltAction.none;

      case TiltState.actionTriggered:
        if (z.abs() < GameConstants.neutralThreshold) {
          reset(now);
          return TiltAction.next;
        }
        return TiltAction.none;
    }
  }

  void _enter(TiltState state, DateTime now) {
    _state = state;
    _stateEnteredAt = now;
  }

  bool _heldLongEnough(DateTime now) =>
      _stateEnteredAt != null &&
      now.difference(_stateEnteredAt!) >= GameConstants.positionConfirmTime;
}

/// Detects the phone being placed on the forehead: level (|z| small) and
/// held there for [GameConstants.placementHoldTime].
class PlacementDetector {
  DateTime? _levelSince;

  /// Returns true once the phone has been held level long enough.
  bool update(double z, DateTime now) {
    if (z.abs() >= GameConstants.placementThreshold) {
      _levelSince = null;
      return false;
    }
    _levelSince ??= now;
    return now.difference(_levelSince!) >= GameConstants.placementHoldTime;
  }
}
