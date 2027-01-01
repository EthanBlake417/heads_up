import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';
import 'package:guess_it/utils/word_filter.dart';

class FirebaseService {
  static final FirebaseService _instance = FirebaseService._internal();
  factory FirebaseService() => _instance;
  FirebaseService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AdminModeManager _adminManager = AdminModeManager();

  Future<bool> hasInternetConnection() async {
    try {
      // connectivity_plus 6+ returns every active connection type.
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (e) {
      debugPrint('FirebaseService.hasInternetConnection error: $e');
      return false;
    }
  }

  /// `metadata/version` holds `timestamp` (bumped on every admin change) and
  /// `decks`, a map of deck id to {name, icon, lastUpdated}. One read of it
  /// tells a phone what changed, so an up-to-date phone's check costs a single
  /// read. Cached briefly because a launch asks for it twice (check, then sync).
  DocumentSnapshot<Map<String, dynamic>>? _versionDoc;
  DateTime _versionDocAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<Map<String, dynamic>?> _readVersionDoc() async {
    if (_versionDoc == null ||
        DateTime.now().difference(_versionDocAt) > const Duration(seconds: 30)) {
      _versionDoc =
          await _firestore.collection('metadata').doc('version').get();
      _versionDocAt = DateTime.now();
    }
    return _versionDoc!.data();
  }

  /// The deck list from `metadata/version`, or null if it isn't there.
  /// Only trusted once `decksComplete` is set (by
  /// tool/migrate_words_to_arrays.py): a partial list would make phones
  /// delete the decks missing from it.
  Future<List<CategoryModel>?> _getDeckIndex() async {
    final data = await _readVersionDoc();
    final decks = data?['decks'];
    if (data?['decksComplete'] != true || decks is! Map) return null;
    return [
      for (final e in decks.entries)
        if (e.value is Map)
          CategoryModel.fromFirestore(
              Map<String, dynamic>.from(e.value as Map), e.key as String),
    ];
  }

  /// One deck and its words.
  Future<({CategoryModel category, List<WordModel> words})?> getDeck(
      String categoryId) async {
    try {
      if (!await hasInternetConnection()) return null;
      final doc =
          await _firestore.collection('categories').doc(categoryId).get();
      final data = doc.data();
      if (data == null) return null;
      final category = CategoryModel.fromFirestore(data, doc.id);
      final list = data['words'];
      final words = list is List
          ? wordsFromList(categoryId, list)
          : await _getWordsFromSubcollection(categoryId);
      return (category: category, words: words);
    } catch (e) {
      debugPrint('FirebaseService.getDeck error: $e');
      return null;
    }
  }

  /// Every online deck (names, icons, dates; no words).
  Future<List<CategoryModel>> getCategories() async {
    try {
      if (!await hasInternetConnection()) return [];
      final index = await _getDeckIndex();
      if (index != null) return index;

      // No deck list yet: read every deck document.
      final snapshot = await _firestore.collection('categories').get();
      return snapshot.docs
          .map((doc) => CategoryModel.fromFirestore(doc.data(), doc.id))
          .toList();
    } catch (e) {
      debugPrint('FirebaseService.getCategories error: $e');
      return [];
    }
  }

  Future<List<WordModel>> getWordsForCategory(String categoryId) async =>
      (await getDeck(categoryId))?.words ?? [];

  /// Decks saved before word lists existed keep one document per word.
  Future<List<WordModel>> _getWordsFromSubcollection(String categoryId) async {
    final snapshot = await _firestore
        .collection('categories')
        .doc(categoryId)
        .collection('words')
        .get();
    return snapshot.docs
        .map((doc) => WordModel.fromFirestore(doc.data(), doc.id, categoryId))
        .toList();
  }

  /// Turns a deck document's words list into models with stable ids.
  static List<WordModel> wordsFromList(String categoryId, List<dynamic> list) {
    final words = <WordModel>[];
    for (final w in list) {
      if (w is String && w.trim().isNotEmpty) {
        words.add(WordModel(
            id: '${categoryId}_w${words.length}',
            categoryId: categoryId,
            word: w));
      }
    }
    return words;
  }

  /// When the online decks last changed (0 if unknown).
  Future<int> getLatestVersion() async {
    try {
      if (!await hasInternetConnection()) return 0;
      return ((await _readVersionDoc())?['timestamp'] as int?) ?? 0;
    } catch (e) {
      debugPrint('FirebaseService.getLatestVersion error: $e');
      return 0;
    }
  }

  /// Saves a deck online (admin only). Writes the words list on the deck
  /// document, the deck list entry, and the old one-document-per-word
  /// subcollection that app versions up to 1.1.4 read.
  Future<bool> saveCategoryToFirebase(
      CategoryModel category, List<WordModel> words) async {
    try {
      if (!await hasInternetConnection()) return false;
      if (!await _adminManager.isAdminModeEnabled()) return false;

      final now = DateTime.now().millisecondsSinceEpoch;
      final deckRef = _firestore.collection('categories').doc(category.id);
      await deckRef.set({
        'name': category.name,
        'icon': category.icon,
        'lastUpdated': now,
        'custom': true,
        'words': words.map((w) => w.word).toList(),
      });

      await _replaceSubcollection(category.id, words.map((w) => w.word));
      await _indexDeck(category.id,
          name: category.name, icon: category.icon, lastUpdated: now);
      return true;
    } catch (e) {
      debugPrint('FirebaseService.saveCategoryToFirebase error: $e');
      return false;
    }
  }

  /// Deletes a deck online (admin only).
  Future<bool> deleteCategoryFromFirebase(String categoryId) async {
    try {
      if (!await hasInternetConnection()) return false;
      if (!await _adminManager.isAdminModeEnabled()) return false;

      await _replaceSubcollection(categoryId, const []);
      await _firestore.collection('categories').doc(categoryId).delete();
      await _writeIndex({
        FieldPath(['decks', categoryId]): FieldValue.delete(),
      });
      return true;
    } catch (e) {
      debugPrint('FirebaseService.deleteCategoryFromFirebase error: $e');
      return false;
    }
  }

  /// Removes words from every online deck that the word filter flags.
  Future<Map<String, int>> pruneInappropriateWords() async {
    var checked = 0, removed = 0;
    if (!await hasInternetConnection() ||
        !await _adminManager.isAdminModeEnabled()) {
      return {'checked': 0, 'removed': 0};
    }
    for (final category in await getCategories()) {
      final words = await getWordsForCategory(category.id);
      checked += words.length;
      final keep = [
        for (final w in words)
          if (!WordFilter.isInappropriate(w.word)) w.word
      ];
      if (keep.length == words.length) continue;
      await _setWords(category.id, keep);
      removed += words.length - keep.length;
    }
    return {'checked': checked, 'removed': removed};
  }

  /// Removes specific words from an online deck (admin only).
  Future<bool> removeWordsFromFirebase(
      String categoryId, List<String> wordsToRemove) async {
    try {
      if (!await hasInternetConnection()) return false;
      if (!await _adminManager.isAdminModeEnabled()) return false;
      final remove = wordsToRemove.toSet();
      final words = await getWordsForCategory(categoryId);
      await _setWords(categoryId,
          [for (final w in words) if (!remove.contains(w.word)) w.word]);
      return true;
    } catch (e) {
      debugPrint('FirebaseService.removeWordsFromFirebase error: $e');
      return false;
    }
  }

  /// Replaces an online deck's words, keeping its name and icon.
  Future<void> _setWords(String categoryId, List<String> words) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _firestore
        .collection('categories')
        .doc(categoryId)
        .update({'words': words, 'lastUpdated': now});
    await _replaceSubcollection(categoryId, words);
    await _writeIndex({FieldPath(['decks', categoryId, 'lastUpdated']): now});
  }

  /// Rewrites the old per-word subcollection to match [words].
  Future<void> _replaceSubcollection(
      String categoryId, Iterable<String> words) async {
    final collection =
        _firestore.collection('categories').doc(categoryId).collection('words');
    final existing = await collection.get();
    final ops = <void Function(WriteBatch)>[
      for (final doc in existing.docs) (b) => b.delete(doc.reference),
      for (final w in words) (b) => b.set(collection.doc(), {'word': w}),
    ];
    // A batch holds at most 500 writes.
    for (var i = 0; i < ops.length; i += 500) {
      final batch = _firestore.batch();
      for (final op in ops.skip(i).take(500)) {
        op(batch);
      }
      await batch.commit();
    }
  }

  Future<void> _indexDeck(String id,
          {required String name,
          required String icon,
          required int lastUpdated}) =>
      _writeIndex({
        FieldPath(['decks', id]): {
          'name': name,
          'icon': icon,
          'lastUpdated': lastUpdated,
        },
      });

  /// Updates the deck list and bumps `timestamp`, so phones sync on their
  /// next launch instead of waiting for the daily check.
  Future<void> _writeIndex(Map<FieldPath, Object?> changes) async {
    final ref = _firestore.collection('metadata').doc('version');
    final data = <Object, Object?>{
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      ...changes,
    };
    try {
      await ref.update(data);
    } on FirebaseException catch (e) {
      if (e.code != 'not-found') rethrow;
      await ref.set({'timestamp': data['timestamp']});
      await ref.update(data);
    }
    _versionDoc = null; // re-read next time
  }
}
