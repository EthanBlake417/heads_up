import 'dart:async';
import 'dart:math';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:guess_it/game/game_feedback.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:guess_it/game/tilt_detector.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/screens/results_screen.dart';
import 'package:guess_it/utils/game_constants.dart';
import 'package:guess_it/utils/used_words_store.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Loads the words for a deck.
typedef WordLoader = Future<List<String>> Function(String deckName);

/// Z-axis accelerometer readings (m/s², including gravity).
typedef TiltStreamFactory = Stream<double> Function();

class GameScreen extends StatefulWidget {
  final String deckName;
  final List<String> usedWords;

  /// Overridable for tests; the defaults use the real database and sensor.
  final WordLoader? loadWords;
  final TiltStreamFactory? tiltStream;
  final GameFeedback? feedback;
  final Clock? clock;

  const GameScreen({
    super.key,
    required this.deckName,
    required this.usedWords,
    this.loadWords,
    this.tiltStream,
    this.feedback,
    this.clock,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  /// With no sensor reading within this time, switch to tap controls.
  static const Duration _sensorTimeout = Duration(seconds: 2);

  /// In tap mode, how long CORRECT/PASS shows before the next word.
  static const Duration _tapResultDelay = Duration(milliseconds: 600);

  final TiltDetector _tiltDetector = TiltDetector();
  final PlacementDetector _placementDetector = PlacementDetector();
  final Random _random = Random();
  late final GameFeedback _feedback = widget.feedback ?? DeviceGameFeedback();
  late final Clock _clock = widget.clock ?? const Clock();

  /// Pops the word in (elastic scale) whenever it changes.
  late final AnimationController _popController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));

  /// A quick white flash over the screen on correct/pass.
  late final AnimationController _flashController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 350));

  List<String> _remainingWords = [];
  String? currentWord;
  int score = 0;
  int remainingTime = GameConstants.defaultGameDuration;

  Timer? _gameTimer;
  Timer? _countdownTimer;
  Timer? _sensorWatchdog;
  StreamSubscription<double>? _tiltSubscription;

  bool isGameStarted = false;
  bool _isLoading = true;
  bool _isPlacingOnForehead = true;
  bool _isCountingDown = false;
  bool _gameEnded = false;
  bool _deckEmpty = false;

  /// True when the phone has no usable accelerometer: taps replace tilting.
  bool _tapMode = false;
  bool _awaitingNextWord = false;

  List<Color> _backgroundColors = [AppColors.shade700, AppColors.shade300];
  String _displayText = 'Loading...';

  final Set<String> correctWords = {};
  final Set<String> passedWords = {};

  double _dragStartX = 0.0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _feedback.keepScreenOn(true);
    _flashController.value = 1; // fully faded
    _popController.value = 1;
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
      _feedback.soundEnabled = prefs.getBool('soundEnabled') ?? true;
      setState(() {
        remainingTime =
            prefs.getInt('gameDuration') ?? GameConstants.defaultGameDuration;
      });
    } catch (e) {
      // Use default values if loading fails
    }
  }

  Future<void> _loadWords() async {
    try {
      final loader =
          widget.loadWords ?? CategoryRepository().getWordsForCategory;
      final wordsList = await loader(widget.deckName);
      if (!mounted) return;

      final usedWordsSet = widget.usedWords.toSet();
      final filteredWords =
          wordsList.where((word) => !usedWordsSet.contains(word)).toList();

      if (filteredWords.isEmpty) {
        setState(() {
          _isLoading = false;
          _deckEmpty = true;
          _displayText =
              'No words left in this deck.\nReset used words in Settings to play it again.';
        });
        return;
      }

      setState(() {
        _remainingWords = filteredWords;
        currentWord = _takeNextWord();
        _isLoading = false;
        _displayText = 'Place on Forehead';
      });
      _startListeningToTilt();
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

  void _showText(String text, {List<Color>? colors}) {
    setState(() {
      _displayText = text;
      if (colors != null) _backgroundColors = colors;
    });
    _popController.forward(from: 0);
  }

  void startCountdown() {
    int count = 3;
    setState(() {
      _isPlacingOnForehead = false;
      _isCountingDown = true;
    });
    _showText('$count', colors: [AppColors.shade700, AppColors.shade300]);
    _countdownBeat();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      count--;
      if (count > 0) {
        _showText('$count');
        _countdownBeat();
      } else if (count == 0) {
        _showText('GO!');
        _countdownBeat();
      } else {
        timer.cancel();
        _countdownTimer = null;
        _tiltDetector.reset(_clock.now());
        setState(() {
          isGameStarted = true;
          _isCountingDown = false;
        });
        _showText(currentWord!);
        startTimer();
      }
    });
  }

  void _countdownBeat() {
    _feedback.playSound('countdown.mp3');
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _feedback.vibrate(100);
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
    _sensorWatchdog?.cancel();
    _tiltSubscription?.cancel();
    _popController.dispose();
    _flashController.dispose();
    _feedback.keepScreenOn(false);
    _feedback.dispose();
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

  void _startListeningToTilt() {
    if (!mounted || _gameEnded) return;

    final stream = widget.tiltStream?.call() ??
        accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
            .map((event) => event.z);

    // A phone without an accelerometer either errors or never sends a reading.
    _sensorWatchdog = Timer(_sensorTimeout, _switchToTapMode);
    _tiltSubscription = stream.listen(
      _onTilt,
      onError: (Object e) => _switchToTapMode(),
      cancelOnError: true,
    );
  }

  void _onTilt(double z) {
    _sensorWatchdog?.cancel();
    if (!mounted || _gameEnded || _tapMode) return;
    final now = _clock.now();

    if (_isPlacingOnForehead) {
      if (_placementDetector.update(z, now)) startCountdown();
      return;
    }

    if (_isCountingDown || !isGameStarted) return;

    switch (_tiltDetector.update(z, now)) {
      case TiltAction.correct:
        onCorrect();
      case TiltAction.pass:
        onPass();
      case TiltAction.next:
        moveToNextWord();
      case TiltAction.none:
        break;
    }
  }

  void _switchToTapMode() {
    if (!mounted || _tapMode || _gameEnded) return;
    _sensorWatchdog?.cancel();
    _tiltSubscription?.cancel();
    setState(() => _tapMode = true);
    if (_isPlacingOnForehead) _showText('Tap to Start');
  }

  void _onTap(TapUpDetails details) {
    if (!_tapMode || _gameEnded) return;

    if (_isPlacingOnForehead) {
      startCountdown();
      return;
    }
    if (!isGameStarted || _awaitingNextWord) return;

    final width = MediaQuery.sizeOf(context).width;
    if (details.globalPosition.dx >= width / 2) {
      onCorrect();
    } else {
      onPass();
    }
    _awaitingNextWord = true;
    Future.delayed(_tapResultDelay, () {
      _awaitingNextWord = false;
      if (mounted && !_gameEnded) moveToNextWord();
    });
  }

  void onCorrect() {
    final word = currentWord;
    if (word == null ||
        correctWords.contains(word) ||
        passedWords.contains(word)) {
      return;
    }
    _feedback.vibrate(350);
    _feedback.playSound('correct.mp3');
    score++;
    correctWords.add(word);
    _showText('CORRECT!',
        colors: [Colors.green.shade700, Colors.green.shade300]);
    _flashController.forward(from: 0);
  }

  void onPass() {
    final word = currentWord;
    if (word == null ||
        correctWords.contains(word) ||
        passedWords.contains(word)) {
      return;
    }
    _feedback.vibrate(350);
    passedWords.add(word);
    _showText('PASS', colors: [Colors.orange.shade700, Colors.orange.shade300]);
    _flashController.forward(from: 0);
  }

  void moveToNextWord() {
    final next = _takeNextWord();
    if (next == null) {
      // Deck used up: end the round instead of showing a placeholder word.
      currentWord = null;
      endGame(message: 'Out of Words!');
      return;
    }
    currentWord = next;
    _showText(next, colors: [AppColors.shade700, AppColors.shade300]);
  }

  void endGame({String message = "Time's Up!"}) {
    if (_gameEnded) return; // timer, swipe and empty deck can all get here
    _gameEnded = true;

    _gameTimer?.cancel();
    _countdownTimer?.cancel();
    _sensorWatchdog?.cancel();
    _tiltSubscription?.cancel();
    _feedback.playSound('times_up.mp3');

    // The word on screen when the round ended counts as passed if it was never resolved.
    final word = currentWord;
    if (word != null && !correctWords.contains(word)) passedWords.add(word);

    _showText(message, colors: [Colors.red.shade700, Colors.red.shade300]);
    _feedback.vibrate(1500);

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

  Widget _buildWordText() {
    return AnimatedBuilder(
      animation: _popController,
      builder: (context, child) {
        final t = Curves.elasticOut.transform(_popController.value);
        return Transform.scale(scale: 0.7 + 0.3 * t, child: child);
      },
      child: AutoSizeText(
        _displayText,
        style: const TextStyle(
          fontSize: 100,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          shadows: [
            Shadow(blurRadius: 8, color: Colors.black26, offset: Offset(0, 3))
          ],
        ),
        textAlign: TextAlign.center,
        maxLines: 3,
        minFontSize: 12,
      ),
    );
  }

  Widget _buildTapHints() {
    const style = TextStyle(
        fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white70);
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('◀ Tap here: PASS', style: style),
          Text('Tap here: CORRECT ▶', style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _onTap,
      onHorizontalDragStart: (details) {
        if (isGameStarted) _dragStartX = details.globalPosition.dx;
      },
      onHorizontalDragEnd: (details) {
        if (isGameStarted && !_gameEnded) {
          final dragDistance = (details.globalPosition.dx - _dragStartX).abs();
          if (dragDistance > MediaQuery.sizeOf(context).width * 0.3) endGame();
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedContainer(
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
                      ? const Column(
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
                            if (isGameStarted) const SizedBox(height: 8),
                            if (_isPlacingOnForehead &&
                                !_deckEmpty &&
                                TeamMatch.instance.enabled)
                              Text(
                                "${TeamMatch.instance.currentName}'s turn",
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20.0, vertical: 8.0),
                                child: _buildWordText(),
                              ),
                            ),
                            if (_tapMode && _isPlacingOnForehead)
                              const Text(
                                'No motion sensor found. Tap the right side for correct, the left side to pass.',
                                style: TextStyle(
                                    fontSize: 16, color: Colors.white70),
                                textAlign: TextAlign.center,
                              ),
                            if (_tapMode && isGameStarted && !_gameEnded)
                              _buildTapHints(),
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
            // Flash overlay for correct/pass.
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _flashController,
                builder: (context, _) => ColoredBox(
                  color: Colors.white
                      .withValues(alpha: (1 - _flashController.value) * 0.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
