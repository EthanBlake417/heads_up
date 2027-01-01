import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:guess_it/screens/game_screen.dart';
import 'package:guess_it/screens/word_removal_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ResultsScreen extends StatefulWidget {
  final int score;
  final String deckName;
  final List<String> correctWords;
  final List<String> passedWords;
  final List<String> usedWords;

  const ResultsScreen({
    super.key,
    required this.score,
    required this.deckName,
    required this.correctWords,
    required this.passedWords,
    required this.usedWords,
  });

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  bool _removeWordsEnabled = false;
  final TeamMatch _match = TeamMatch.instance;

  /// Editable copies: a tap moves a word between the lists, to fix a wrong
  /// flip during the round.
  late final List<String> _correct = List.of(widget.correctWords);
  late final List<String> _passed = List.of(widget.passedWords);

  /// In team mode, the team that just played (its score already includes
  /// this round). Null in solo play.
  int? _team;

  int get _score => _correct.length;

  void _toggle(String word) {
    setState(() {
      if (_correct.remove(word)) {
        _passed.add(word);
        if (_team != null) _match.adjust(_team!, -1);
      } else if (_passed.remove(word)) {
        _correct.add(word);
        if (_team != null) _match.adjust(_team!, 1);
      }
    });
  }
  final ConfettiController _confetti =
      ConfettiController(duration: const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    _loadSettings();
    if (_match.enabled) _team = _match.finishRound(_score);
    // Celebrate any round with at least one correct guess.
    if (widget.score > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _confetti.play();
      });
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _removeWordsEnabled = prefs.getBool('removeWordsEnabled') ?? false;
      });
    } catch (e) {
      debugPrint('ResultsScreen._loadSettings error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: _buildContent(context)),
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confetti,
              blastDirection: pi / 2, // downwards
              blastDirectionality: BlastDirectionality.explosive,
              emissionFrequency: 0.06,
              numberOfParticles: 20,
              maxBlastForce: 25,
              minBlastForce: 8,
              gravity: 0.25,
              shouldLoop: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.shade700, AppColors.shade300],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Game Over!',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                        blurRadius: 10.0,
                        color: Colors.black26,
                        offset: Offset(5.0, 5.0),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (_team != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '${_match.names[_team!]}\'s round',
                      style: const TextStyle(
                        fontSize: 28,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                Text(
                  'Deck: ${widget.deckName}',
                  style: const TextStyle(
                    fontSize: 24,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 40),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        spreadRadius: 5,
                        blurRadius: 7,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  // Counts up from 0 to the final score.
                  child: TweenAnimationBuilder<int>(
                    tween: IntTween(begin: 0, end: _score),
                    duration: Duration(
                        milliseconds: 300 + 60 * min(_score, 20)),
                    curve: Curves.easeOut,
                    builder: (context, value, _) => Text(
                      'Score: $value',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: AppColors.shade700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (_correct.isNotEmpty || _passed.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Wrong flip? Tap a word to move it.',
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                _buildWordList('Correct Words', _correct, Colors.green),
                const SizedBox(height: 20),
                _buildWordList('Passed Words', _passed, Colors.orange),
                if (_team != null) ...[
                  const SizedBox(height: 32),
                  _buildScoreboard(),
                ],
                const SizedBox(height: 40),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        Navigator.popUntil(context, (route) => route.isFirst);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 30, vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      child: Text(
                        'Pick New Deck',
                        style: TextStyle(
                          fontSize: 18,
                          color: AppColors.shade700,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(width: 20),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => GameScreen(
                                deckName: widget.deckName,
                                usedWords: widget.usedWords),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 30, vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      child: Text(
                        _team != null
                            ? 'Next: ${_match.currentName}'
                            : 'Play Same Deck',
                        style: TextStyle(
                          fontSize: 18,
                          color: AppColors.shade700,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_removeWordsEnabled &&
                    _correct.isNotEmpty &&
                    _passed.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ElevatedButton.icon(
                      icon: Icon(Icons.delete_outline),
                      label: Text('Remove Words from Deck'),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => WordRemovalScreen(
                              deckName: widget.deckName,
                              correctWords: _correct,
                              passedWords: _passed,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.shade700,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWordList(String title, List<String> words, Color color) {
    if (words.isEmpty) {
      return Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: 300,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'None',
              style: TextStyle(fontSize: 18, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: 300,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              for (final word in words)
                InkWell(
                  key: ValueKey('result_$word'),
                  onTap: () => _toggle(word),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const SizedBox(width: 28),
                        Expanded(
                          child: Text(
                            word,
                            style: TextStyle(fontSize: 18, color: color),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        Icon(Icons.swap_vert,
                            size: 20, color: Colors.grey.shade500),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScoreboard() {
    return ListenableBuilder(
      listenable: _match,
      builder: (context, _) => Container(
        width: 300,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              'Scoreboard',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppColors.shade700,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _match.names.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _match.names[i],
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight:
                              i == _team ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                    Text(
                      '${_match.scores[i]}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Next up: ${_match.currentName}',
              style: TextStyle(fontSize: 16, color: AppColors.shade700),
            ),
          ],
        ),
      ),
    );
  }
}
