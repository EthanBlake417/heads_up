import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Team mode: team names, running scores and whose turn it is. Saved on the
/// phone so a game night survives closing the app.
class TeamMatch extends ChangeNotifier {
  TeamMatch._();
  static final TeamMatch instance = TeamMatch._();

  static const minTeams = 2;
  static const maxTeams = 6;
  static const maxNameLength = 20;

  static const _enabledKey = 'team_mode';
  static const _namesKey = 'team_names';
  static const _scoresKey = 'team_scores';
  static const _currentKey = 'team_current';

  bool enabled = false;
  List<String> names = ['Team 1', 'Team 2'];
  List<int> scores = [0, 0];

  /// The team whose turn is next.
  int current = 0;

  String get currentName => names[current];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    enabled = prefs.getBool(_enabledKey) ?? false;
    final savedNames = prefs.getStringList(_namesKey);
    if (savedNames != null && savedNames.length >= minTeams) {
      names = savedNames.take(maxTeams).toList();
    }
    final savedScores = prefs.getStringList(_scoresKey) ?? const [];
    scores = List.generate(names.length,
        (i) => i < savedScores.length ? int.tryParse(savedScores[i]) ?? 0 : 0);
    current = (prefs.getInt(_currentKey) ?? 0).clamp(0, names.length - 1);
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
    await prefs.setStringList(_namesKey, names);
    await prefs.setStringList(
        _scoresKey, scores.map((s) => s.toString()).toList());
    await prefs.setInt(_currentKey, current);
  }

  Future<void> setEnabled(bool value) {
    enabled = value;
    return _save();
  }

  Future<void> rename(int team, String name) {
    final trimmed = name.trim();
    names[team] = trimmed.isEmpty ? 'Team ${team + 1}' : trimmed;
    return _save();
  }

  Future<void> addTeam() {
    if (names.length >= maxTeams) return Future.value();
    names.add('Team ${names.length + 1}');
    scores.add(0);
    return _save();
  }

  Future<void> removeTeam(int team) {
    if (names.length <= minTeams) return Future.value();
    names.removeAt(team);
    scores.removeAt(team);
    if (current > team || current >= names.length) {
      current = (current - 1).clamp(0, names.length - 1);
    }
    return _save();
  }

  /// Changes a team's score by [delta] (a round's points, or a fix).
  Future<void> adjust(int team, int delta) {
    if (team < 0 || team >= scores.length) return Future.value();
    scores[team] += delta;
    return _save();
  }

  /// Makes [team] go next.
  Future<void> setCurrent(int team) {
    if (team < 0 || team >= names.length) return Future.value();
    current = team;
    return _save();
  }

  /// Records a finished round for the current team and passes the turn on.
  /// Returns the team that played.
  int finishRound(int points) {
    final team = current;
    scores[team] += points;
    current = (current + 1) % names.length;
    _save();
    return team;
  }

  /// Zeroes the scores and starts again with the first team.
  Future<void> resetScores() {
    scores = List.filled(names.length, 0, growable: true);
    current = 0;
    return _save();
  }
}
