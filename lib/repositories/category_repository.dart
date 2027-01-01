import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:guess_it/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';
import 'package:guess_it/utils/error_reporter.dart';

class CategoryRepository {
  static final CategoryRepository _instance = CategoryRepository._internal(
      FirebaseService(), DatabaseHelper(), AdminModeManager());
  factory CategoryRepository() => _instance;
  CategoryRepository._internal(
      this._firebaseService, this._databaseHelper, this._adminManager);

  @visibleForTesting
  CategoryRepository.forTesting({
    required FirebaseService firebaseService,
    required DatabaseHelper databaseHelper,
    AdminModeManager? adminManager,
  })  : _firebaseService = firebaseService,
        _databaseHelper = databaseHelper,
        _adminManager = adminManager ?? AdminModeManager();

  final FirebaseService _firebaseService;
  final DatabaseHelper _databaseHelper;
  final AdminModeManager _adminManager;
  final _uuid = Uuid();

  /// Bumped whenever decks on the device change in the background (sync,
  /// first-run defaults), so screens can reload.
  final ValueNotifier<int> dataVersion = ValueNotifier(0);

  void _notifyDataChanged() => dataVersion.value++;

  Future<List<CategoryModel>> getDecks() => _databaseHelper.getCategories();

  Future<bool> shouldSyncData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSync = prefs.getInt('lastSyncTimestamp') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;

      if (now - lastSync > 86400000) {
        return true;
      }

      final localVersion = await _databaseHelper.getLastUpdatedTimestamp();
      final remoteVersion = await _firebaseService.getLatestVersion();

      return remoteVersion > localVersion;
    } catch (e) {
      debugPrint('CategoryRepository.shouldSyncData error: $e');
      return false;
    }
  }

  Future<bool> syncData() async {
    try {
      final hasInternet = await _firebaseService.hasInternetConnection();
      if (!hasInternet) {
        return false;
      }

      final allFirebaseCategories = await _firebaseService.getCategories();
      if (allFirebaseCategories.isEmpty) {
        await _updateLastSyncTimestamp();
        return true;
      }

      final firebaseIds = allFirebaseCategories.map((c) => c.id).toSet();
      var changed = false;

      // Synced decks that were removed from Firebase. Custom decks never are.
      final localCategories = await _databaseHelper.getCategories();
      final orphanIds = localCategories
          .where((c) => !c.isCustom && !firebaseIds.contains(c.id))
          .map((c) => c.id)
          .toList();

      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(DatabaseHelper.customDeckMigrationKey) ?? false) {
        // First sync after upgrading: these may be decks the player made.
        await _databaseHelper.markCustom(orphanIds);
        await prefs.remove(DatabaseHelper.customDeckMigrationKey);
      } else {
        for (final id in orphanIds) {
          await _databaseHelper.deleteCategory(id);
        }
      }
      if (orphanIds.isNotEmpty) changed = true;

      // Incrementally sync only categories updated since last sync
      final localVersion = await _databaseHelper.getLastUpdatedTimestamp();
      final updatedCategories = allFirebaseCategories
          .where((c) => c.lastUpdated > localVersion)
          .toList();

      if (updatedCategories.isNotEmpty) {
        // One read per changed deck, all at once.
        final wordLists = await Future.wait(
          updatedCategories
              .map((c) => _firebaseService.getWordsForCategory(c.id)),
        );
        for (int i = 0; i < updatedCategories.length; i++) {
          await _databaseHelper.replaceDeck(updatedCategories[i], wordLists[i]);
        }
        changed = true;
      }

      await _updateLastSyncTimestamp();
      if (changed) _notifyDataChanged();
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'CategoryRepository.syncData');
      return false;
    }
  }

  Future<bool> hasInitialData() async {
    final categories = await _databaseHelper.getCategories();
    return categories.isNotEmpty;
  }

  Future<void> loadInitialData() async {
    await _loadDefaultCategories();
    _notifyDataChanged();
  }

  Future<void> _loadDefaultCategories() async {
    final List<CategoryModel> defaultCategories = [
      CategoryModel(
        id: _uuid.v4(),
        name: 'Animals',
        icon: 'pets',
        lastUpdated: DateTime.now().millisecondsSinceEpoch,
      ),
      CategoryModel(
        id: _uuid.v4(),
        name: 'Movies',
        icon: 'movie',
        lastUpdated: DateTime.now().millisecondsSinceEpoch,
      ),
    ];

    await _databaseHelper.insertCategories(defaultCategories);

    for (var category in defaultCategories) {
      List<WordModel> defaultWords = [];

      if (category.name == 'Animals') {
        final List<String> animalWords = [
          'Elephant',
          'Lion',
          'Giraffe',
          'Penguin',
          'Kangaroo',
          'Dolphin',
          'Koala',
          'Tiger',
          'Panda',
          'Cheetah',
        ];

        defaultWords = animalWords
            .map((word) => WordModel(
                  id: _uuid.v4(),
                  categoryId: category.id,
                  word: word,
                ))
            .toList();
      }

      if (defaultWords.isNotEmpty) {
        await _databaseHelper.insertWords(defaultWords);
      }
    }
  }

  Future<void> _updateLastSyncTimestamp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        'lastSyncTimestamp', DateTime.now().millisecondsSinceEpoch);
  }

  Future<List<String>> getWordsForCategory(String categoryName) async {
    try {
      if (categoryName == 'All Categories') {
        return await _databaseHelper.getAllWords();
      }

      final category = await _databaseHelper.getCategoryByName(categoryName);
      if (category == null) return [];

      final words = await _databaseHelper.getWordsByCategory(category.id);
      return words.map((w) => w.word).toList();
    } catch (e) {
      debugPrint('CategoryRepository.getWordsForCategory error: $e');
      return [];
    }
  }

  Future<void> removeWordsFromCategory(
      String categoryName, List<String> wordsToRemove) async {
    final category = await _databaseHelper.getCategoryByName(categoryName);
    if (category == null) {
      throw Exception('Category not found: $categoryName');
    }

    final remove = wordsToRemove.toSet();
    final currentWords = await _databaseHelper.getWordsByCategory(category.id);
    await _databaseHelper.replaceDeck(category,
        currentWords.where((word) => !remove.contains(word.word)).toList());

    if (await _adminManager.isAdminModeEnabled()) {
      await _firebaseService.removeWordsFromFirebase(
          category.id, wordsToRemove);
    }
  }

  /// Saves a deck on the device. In admin mode it is uploaded to Firebase too.
  /// A deck that didn't reach Firebase is marked custom so sync won't delete it.
  /// Pass [alreadyUploaded] when the caller has just saved it to Firebase.
  Future<void> saveCustomDeck(
    CategoryModel category,
    List<WordModel> words, {
    bool alreadyUploaded = false,
  }) async {
    var inFirebase = alreadyUploaded;
    if (!inFirebase && await _adminManager.isAdminModeEnabled()) {
      inFirebase =
          await _firebaseService.saveCategoryToFirebase(category, words);
    }

    await _databaseHelper.replaceDeck(
        category.copyWith(isCustom: !inFirebase), words);
  }

  Future<bool> deleteLocalOnly(String categoryId) async {
    try {
      return await _databaseHelper.deleteCategory(categoryId) > 0;
    } catch (e) {
      debugPrint('CategoryRepository.deleteLocalOnly error: $e');
      return false;
    }
  }

  /// Downloads one online deck onto the device (one read).
  Future<bool> downloadDeck(String categoryId) async {
    try {
      final deck = await _firebaseService.getDeck(categoryId);
      if (deck == null || deck.words.isEmpty) return false;
      await _databaseHelper.replaceDeck(deck.category, deck.words);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'CategoryRepository.downloadDeck');
      return false;
    }
  }
}
