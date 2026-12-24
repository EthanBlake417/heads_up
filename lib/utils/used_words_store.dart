import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saves the words already played so they aren't repeated after the app restarts.
class UsedWordsStore {
  static const String _key = 'usedWords';

  static Future<List<String>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_key) ?? [];
    } catch (e) {
      debugPrint('UsedWordsStore.load error: $e');
      return [];
    }
  }

  static Future<void> save(List<String> words) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, words.toSet().toList());
    } catch (e) {
      debugPrint('UsedWordsStore.save error: $e');
    }
  }

  static Future<void> clear() => save(const []);
}
