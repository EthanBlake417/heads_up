import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter_sensors/flutter_sensors.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import 'results_screen.dart';
import 'package:guess_it/utils/game_constants.dart';
import 'package:guess_it/game/tilt_detector.dart';
import 'package:guess_it/utils/used_words_store.dart';

class GameScreen extends StatefulWidget {
  final String deckName;
  final List<String> usedWords;

  const GameScreen({Key? key, required this.deckName, required this.usedWords}) : super(key: key);

  @override
  _GameScreenState createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final CategoryRepository _categoryRepository = CategoryRepository();
  final TiltDetector _tiltDetector = TiltDetector();
  final PlacementDetector _placementDetector = PlacementDetector();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final Random _random = Random();

  List<String> _remainingWords = [];
  String? currentWord;
  int score = 0;
  int remainingTime = GameConstants.defaultGameDuration;

  Timer? _gameTimer;
  Timer? _countdownTimer;
  StreamSubscription? _accelerometerSubscription;

  bool isGameStarted = false;
  bool _isLoading = true;
  bool _isPlacingOnForehead = true;
  bool _isCountingDown = false;
  bool _gameEnded = false;
  bool _deckEmpty = false;

  List<Color> _backgroundColors = [Colors.blue.shade700, Colors.blue.shade300];
  String _displayText = 'Loading...';

  final Set<String> correctWords = {};
  final Set<String> passedWords = {};

  double _dragStartX = 0.0;

  bool _soundEnabled = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _init();
  }

  Future<void> _init() async {
    // Settings first, so the game length is known before the round can start.
    await _loadSettings();
    await _loadWords();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _soundEnabled = prefs.getBool('soundEnabled') ?? true;
        remainingTime = prefs.getInt('gameDuration') ?? GameConstants.defaultGameDuration;
      });
    } catch (e) {
      // Use default values if loading fails
    }
  }

  Future<void> _loadWords() async {
    try {
      final wordsList = await _categoryRepository.getWordsForCategory(widget.deckName);
      if (!mounted) return;

      final usedWordsSet = widget.usedWords.toSet();
      final filteredWords = wordsList.where((word) => !usedWordsSet.contains(word)).toList();

      if (filteredWords.isEmpty) {
        setState(() {
          _isLoading = false;
          _deckEmpty = true;
          _displayText = 'No words left in this deck.\nReset used words in Settings to play it again.';
        });
        return;
      }

      setState(() {
        _remainingWords = filteredWords;
        currentWord = _takeNextWord();
        _isLoading = false;
        _displayText = 'Place on Forehead';
      });
      _startListeningToAccelerometer();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _deckEmpty = true;
          _displayText = 'Error loading words';
        });
      }
    }
  }

  /// Removes and returns a random unplayed word, or null when the deck is used up.
  String? _takeNextWord() {
    if (_remainingWords.isEmpty) return null;
    return _remainingWords.removeAt(_random.nextInt(_remainingWords.length));
  }

  void startCountdown() {
    int count = 3;
    setState(() {
      _isCountingDown = true;
      _backgroundColors = [Colors.blue.shade700, Colors.blue.shade300];
      _displayText = count.toString();
    });
    _countdownBeat();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      count--;
      if (count > 0) {
        setState(() => _displayText = count.toString());
        _countdownBeat();
      } else if (count == 0) {
        setState(() => _displayText = 'GO!');
        _countdownBeat();
      } else {
        timer.cancel();
        _countdownTimer = null;
        _tiltDetector.reset(DateTime.now());
        setState(() {
          isGameStarted = true;
          _isCountingDown = false;
          _displayText = currentWord!;
        });
        startTimer();
      }
    });
  }

  void _countdownBeat() {
    _playSound('countdown.mp3');
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) Vibration.vibrate(duration: 100);
    });
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _gameTimer?.cancel();
    _countdownTimer?.cancel();
    _accelerometerSubscription?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  void startTimer() {
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _gameEnded) {
        timer.cancel();
        return;
      }
      setState(() => remainingTime--);
      if (remainingTime <= 0) endGame();
    });
  }

  Future<void> _startListeningToAccelerometer() async {
    final stream = await SensorManager().sensorUpdates(
      sensorId: Sensors.ACCELEROMETER,
      interval: Sensors.SENSOR_DELAY_GAME,
    );
    // The screen may have closed while the sensor was starting.
    if (!mounted || _gameEnded) return;

    _accelerometerSubscription = stream.listen((SensorEvent event) {
      if (!mounted || _gameEnded) return;
      final double zAccel = event.data[2]; // Z-axis acceleration
      final now = DateTime.now();

      if (_isPlacingOnForehead) {
        if (_placementDetector.update(zAccel, now)) {
          setState(() => _isPlacingOnForehead = false);
          startCountdown();
        }
        return;
      }

      if (_isCountingDown || !isGameStarted) return;

      switch (_tiltDetector.update(zAccel, now)) {
        case TiltAction.correct:
          onCorrect();
          break;
        case TiltAction.pass:
          onPass();
          break;
        case TiltAction.next:
          moveToNextWord();
          break;
        case TiltAction.none:
          break;
      }
    });
  }

  void onCorrect() {
    final word = currentWord;
    if (word == null || correctWords.contains(word) || passedWords.contains(word)) return;
    Vibration.vibrate(duration: 350);
    _playSound('correct.mp3');
    setState(() {
      score++;
      correctWords.add(word);
      _backgroundColors = [Colors.green.shade700, Colors.green.shade300];
      _displayText = 'CORRECT!';
    });
  }

  void onPass() {
    final word = currentWord;
    if (word == null || correctWords.contains(word) || passedWords.contains(word)) return;
    Vibration.vibrate(duration: 350);
    setState(() {
      passedWords.add(word);
      _backgroundColors = [Colors.orange.shade700, Colors.orange.shade300];
      _displayText = 'PASS';
    });
  }

  void moveToNextWord() {
    final next = _takeNextWord();
    if (next == null) {
      // Deck used up: end the round instead of showing a placeholder word.
      currentWord = null;
      endGame(message: 'Out of Words!');
      return;
    }
    setState(() {
      _backgroundColors = [Colors.blue.shade700, Colors.blue.shade300];
      currentWord = next;
      _displayText = next;
    });
  }

  void endGame({String message = "Time's Up!"}) {
    if (_gameEnded) return; // timer, swipe and empty deck can all get here
    _gameEnded = true;

    _gameTimer?.cancel();
    _countdownTimer?.cancel();
    _accelerometerSubscription?.cancel();
    _playSound('times_up.mp3');

    // The word on screen when the round ended counts as passed if it was never resolved.
    final word = currentWord;
    if (word != null && !correctWords.contains(word)) passedWords.add(word);

    setState(() {
      _displayText = message;
      _backgroundColors = [Colors.red.shade700, Colors.red.shade300];
    });
    Vibration.vibrate(duration: 1500);

    widget.usedWords.addAll(correctWords);
    widget.usedWords.addAll(passedWords);
    UsedWordsStore.save(widget.usedWords);

    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ResultsScreen(
            score: score,
            deckName: widget.deckName,
            correctWords: correctWords.toList(),
            passedWords: passedWords.toList(),
            usedWords: widget.usedWords,
          ),
        ),
      );
    });
  }

  Future<void> _playSound(String soundFile) async {
    if (!_soundEnabled) return;
    try {
      await _audioPlayer.play(AssetSource(soundFile));
    } catch (e) {
      // Sound is optional; ignore playback errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragStart: (details) {
        if (isGameStarted) _dragStartX = details.globalPosition.dx;
      },
      onHorizontalDragEnd: (details) {
        if (isGameStarted && !_gameEnded) {
          double dragDistance = (details.globalPosition.dx - _dragStartX).abs();
          double screenWidth = MediaQuery.of(context).size.width;

          if (dragDistance > screenWidth * 0.3) {
            endGame();
          }
        }
      },
      child: Scaffold(
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: _isLoading
                  ? [Colors.grey.shade700, Colors.grey.shade300]
                  : _isPlacingOnForehead && !_deckEmpty
                      ? [Colors.purple.shade700, Colors.purple.shade300]
                      : _backgroundColors,
            ),
          ),
          child: SafeArea(
            child: Center(
              child: _isLoading
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 16),
                        Text(
                          'Loading words...',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    )
                  : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isGameStarted)
                        Text(
                          'Time: $remainingTime',
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      if (isGameStarted)
                        const SizedBox(height: 8),
                      if (_deckEmpty || _isPlacingOnForehead || _isCountingDown || isGameStarted)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                            child: AutoSizeText(
                              _displayText,
                              style: const TextStyle(
                                fontSize: 100,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              minFontSize: 12,
                            ),
                          ),
                        ),
                      if (_deckEmpty)
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Back to Decks'),
                        ),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }
}