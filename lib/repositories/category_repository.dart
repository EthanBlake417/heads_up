import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:guess_it/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:guess_it/utils/icon_mapping.dart';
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

  IconData getIconForCategory(String iconName) {
    return IconMapping.getIconFromKey(iconName);
  }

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
        final wordLists = await Future.wait(
          updatedCategories
              .map((c) => _firebaseService.getWordsForCategory(c.id)),
        );

        for (int i = 0; i < updatedCategories.length; i++) {
          await _databaseHelper.insertCategory(updatedCategories[i]);
          await _databaseHelper.clearWordsForCategory(updatedCategories[i].id);
          await _databaseHelper.insertWords(wordLists[i]);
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

  Future<bool> forceSync() async {
    try {
      final hasInternet = await _firebaseService.hasInternetConnection();
      if (!hasInternet) {
        return false;
      }

      final categories = await _firebaseService.getCategories();

      if (categories.isEmpty) {
        return false;
      }

      // Replace synced decks with Firebase's copy; keep the player's own decks.
      await _databaseHelper.clearSyncedData();
      await _databaseHelper.insertCategories(categories);

      // Fetch all words in parallel
      final wordLists = await Future.wait(
        categories.map((c) => _firebaseService.getWordsForCategory(c.id)),
      );

      for (final words in wordLists) {
        await _databaseHelper.insertWords(words);
      }

      await _updateLastSyncTimestamp();
      _notifyDataChanged();
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'CategoryRepository.forceSync');
      return false;
    }
  }

  Future<CategoryModel?> getCategoryByName(String name) async {
    try {
      final category = await _databaseHelper.getCategoryByName(name);
      if (category != null) {
        return category;
      }

      final hasInternet = await _firebaseService.hasInternetConnection();
      if (hasInternet) {
        final categories = await _firebaseService.getCategories();
        for (var c in categories) {
          if (c.name == name) {
            return c;
          }
        }
      }

      return null;
    } catch (e) {
      debugPrint('CategoryRepository.getCategoryByName error: $e');
      return null;
    }
  }

  Future<void> removeWordsFromCategory(
      String categoryName, List<String> wordsToRemove) async {
    final category = await _databaseHelper.getCategoryByName(categoryName);
    if (category == null) {
      throw Exception('Category not found: $categoryName');
    }

    final currentWords = await _databaseHelper.getWordsByCategory(category.id);
    final wordsToKeep = currentWords
        .where((word) => !wordsToRemove.contains(word.word))
        .toList();

    await _databaseHelper.clearWordsForCategory(category.id);
    if (wordsToKeep.isNotEmpty) {
      await _databaseHelper.insertWords(wordsToKeep);
    }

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

    await _databaseHelper
        .insertCategory(category.copyWith(isCustom: !inFirebase));
    await _databaseHelper.clearWordsForCategory(category.id);
    await _databaseHelper.insertWords(words);
  }

  Future<List<Map<String, dynamic>>> getAllCategoriesWithWords() async {
    final categories = await _databaseHelper.getCategories();
    final wordLists = await Future.wait(
      categories.map((c) => _databaseHelper.getWordsByCategory(c.id)),
    );
    return List.generate(
        categories.length,
        (i) => {
              'category': categories[i].toMap(),
              'words': wordLists[i].map((w) => w.toMap()).toList(),
            });
  }

  Future<void> restoreFromBackup(List<dynamic> backupData) async {
    await _databaseHelper.clearAllData();

    for (final item in backupData) {
      final category =
          CategoryModel.fromMap(item['category'] as Map<String, dynamic>);
      await _databaseHelper.insertCategory(category);

      final words = (item['words'] as List<dynamic>)
          .map((w) => WordModel.fromMap(w as Map<String, dynamic>))
          .toList();
      await _databaseHelper.insertWords(words);
    }

    if (await _adminManager.isAdminModeEnabled()) {
      await syncDataToFirebase();
    }
  }

  Future<bool> syncDataToFirebase() async {
    try {
      if (!await _firebaseService.hasInternetConnection()) {
        return false;
      }

      if (!await _adminManager.isAdminModeEnabled()) {
        return false;
      }

      final localData = await getAllCategoriesWithWords();

      for (final item in localData) {
        final category =
            CategoryModel.fromMap(item['category'] as Map<String, dynamic>);
        final wordsList = (item['words'] as List<dynamic>)
            .map((w) => WordModel.fromMap(w as Map<String, dynamic>))
            .toList();
        await _firebaseService.saveCategoryToFirebase(category, wordsList);
      }

      return true;
    } catch (e) {
      debugPrint('CategoryRepository.syncDataToFirebase error: $e');
      return false;
    }
  }

  Future<bool> deleteLocalOnly(String categoryId) async {
    try {
      await _databaseHelper.clearWordsForCategory(categoryId);
      final result = await _databaseHelper.deleteCategory(categoryId);
      return result > 0;
    } catch (e) {
      debugPrint('CategoryRepository.deleteLocalOnly error: $e');
      return false;
    }
  }

  Future<bool> deleteDeck(dynamic deckId) async {
    final String categoryId = deckId is Map ? deckId['id'] : deckId;

    try {
      await _databaseHelper.clearWordsForCategory(categoryId);
      final result = await _databaseHelper.deleteCategory(categoryId);

      if (await _adminManager.isAdminModeEnabled()) {
        await _firebaseService.deleteCategoryFromFirebase(categoryId);
      }

      return result > 0;
    } catch (e) {
      debugPrint('CategoryRepository.deleteDeck error: $e');
      return false;
    }
  }

  Future<CategoryModel?> getCategoryById(String categoryId) async {
    try {
      final db = await _databaseHelper.database;
      final List<Map<String, dynamic>> maps = await db.query(
        'categories',
        where: 'id = ?',
        whereArgs: [categoryId],
      );

      if (maps.isNotEmpty) {
        return CategoryModel.fromMap(maps.first);
      }
      return null;
    } catch (e) {
      debugPrint('CategoryRepository.getCategoryById error: $e');
      return null;
    }
  }

  Future<bool> downloadDeck(String categoryId) async {
    try {
      final hasInternet = await _firebaseService.hasInternetConnection();
      if (!hasInternet) {
        return false;
      }

      final category = await _firebaseService.getCategoryById(categoryId);
      if (category == null) {
        return false;
      }

      final words = await _firebaseService.getWordsForCategory(categoryId);

      final db = await _databaseHelper.database;

      try {
        await db.transaction((txn) async {
          final existingCat = await txn.query(
            'categories',
            where: 'id = ?',
            whereArgs: [categoryId],
          );

          if (existingCat.isNotEmpty) {
            await txn.update(
              'categories',
              {
                'name': category.name,
                'icon': category.icon,
                'lastUpdated': category.lastUpdated,
              },
              where: 'id = ?',
              whereArgs: [categoryId],
            );
            await txn.delete(
              'words',
              where: 'categoryId = ?',
              whereArgs: [categoryId],
            );
          } else {
            await txn.insert(
              'categories',
              {
                'id': category.id,
                'name': category.name,
                'icon': category.icon,
                'lastUpdated': category.lastUpdated,
              },
            );
          }

          for (final word in words) {
            await txn.insert(
              'words',
              {
                'id': word.id,
                'categoryId': word.categoryId,
                'word': word.word,
              },
            );
          }
        });

        final savedCategory =
            await _databaseHelper.getCategoryByName(category.name);
        if (savedCategory == null) {
          return false;
        }

        final savedWords =
            await _databaseHelper.getWordsByCategory(category.id);
        return savedWords.isNotEmpty;
      } catch (e) {
        debugPrint('CategoryRepository.downloadDeck transaction error: $e');
        return false;
      }
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'CategoryRepository.downloadDeck');
      return false;
    }
  }

  Future<bool> syncSelectedDecks(
      List<String> deckNames, bool isHardSync) async {
    try {
      final hasInternet = await _firebaseService.hasInternetConnection();
      if (!hasInternet) {
        return false;
      }

      for (final deckName in deckNames) {
        final category = await _databaseHelper.getCategoryByName(deckName);

        if (category == null) {
          // New deck — fetch all remote categories once and find matching one
          final categories = await _firebaseService.getCategories();
          CategoryModel? remoteCategory;
          for (var c in categories) {
            if (c.name == deckName) {
              remoteCategory = c;
              break;
            }
          }

          if (remoteCategory != null) {
            final words =
                await _firebaseService.getWordsForCategory(remoteCategory.id);
            await _databaseHelper.insertCategory(remoteCategory);
            await _databaseHelper.insertWords(words);
          }
        } else if (isHardSync) {
          final remoteCategory =
              await _firebaseService.getCategoryById(category.id);
          if (remoteCategory != null) {
            await _databaseHelper.clearWordsForCategory(category.id);
            final words =
                await _firebaseService.getWordsForCategory(category.id);
            await _databaseHelper.insertCategory(remoteCategory);
            await _databaseHelper.insertWords(words);
          }
        } else {
          // Soft sync — only add words that don't exist locally
          final localWords =
              await _databaseHelper.getWordsByCategory(category.id);
          final localWordStrings = localWords.map((w) => w.word).toSet();
          final remoteWords =
              await _firebaseService.getWordsForCategory(category.id);
          final newWords = remoteWords
              .where((w) => !localWordStrings.contains(w.word))
              .toList();
          if (newWords.isNotEmpty) {
            await _databaseHelper.insertWords(newWords);
          }
        }
      }

      await _updateLastSyncTimestamp();
      return true;
    } catch (e) {
      debugPrint('CategoryRepository.syncSelectedDecks error: $e');
      return false;
    }
  }
}
