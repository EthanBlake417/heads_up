import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Sound, vibration and keeping the screen on during a round.
///
/// Behind an interface so widget tests can run the game screen without
/// platform plugins.
abstract class GameFeedback {
  set soundEnabled(bool value);
  void playSound(String asset);
  void vibrate(int milliseconds);
  void keepScreenOn(bool on);
  void dispose();
}

class DeviceGameFeedback implements GameFeedback {
  final AudioPlayer _player = AudioPlayer();
  bool _soundEnabled = true;

  @override
  set soundEnabled(bool value) => _soundEnabled = value;

  @override
  void playSound(String asset) {
    if (!_soundEnabled) return;
    _player.play(AssetSource(asset)).catchError((Object e) {
      debugPrint('playSound($asset) failed: $e'); // sound is optional
    });
  }

  @override
  void vibrate(int milliseconds) {
    Vibration.vibrate(duration: milliseconds).catchError((Object e) {
      debugPrint('vibrate failed: $e'); // some devices have no vibrator
    });
  }

  @override
  void keepScreenOn(bool on) {
    (on ? WakelockPlus.enable() : WakelockPlus.disable())
        .catchError((Object e) {
      debugPrint('wakelock failed: $e');
    });
  }

  @override
  void dispose() => _player.dispose();
}
