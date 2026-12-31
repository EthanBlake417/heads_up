import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// A deck a player sent in to be added to the online decks.
class DeckSubmission {
  final String id;
  final String name;
  final String icon;
  final List<String> words;
  final DateTime? submittedAt;

  const DeckSubmission({
    required this.id,
    required this.name,
    required this.icon,
    required this.words,
    this.submittedAt,
  });

  factory DeckSubmission.fromFirestore(String id, Map<String, dynamic> data) {
    final ts = data['submittedAt'];
    return DeckSubmission(
      id: id,
      name: data['name'] as String? ?? '',
      icon: data['icon'] as String? ?? 'category',
      words: (data['words'] as List<dynamic>? ?? []).whereType<String>().toList(),
      submittedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

/// Players send decks to `submissions` in Firestore. Anyone can add one
/// (firestore.rules checks its shape); only the admin can read, approve
/// or reject them.
class SubmissionService {
  static const minWords = 5;
  static const maxWords = 500;
  static const maxNameLength = 40;
  static const _submittedKey = 'submitted_deck_ids';

  final FirebaseFirestore _firestore;
  final FirebaseService _firebaseService;

  SubmissionService({FirebaseFirestore? firestore, FirebaseService? firebase})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _firebaseService = firebase ?? FirebaseService();

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('submissions');

  /// Whether this device already sent the deck with [deckId].
  static Future<bool> wasSubmitted(String deckId) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_submittedKey) ?? []).contains(deckId);
  }

  /// Sends a deck for review. Returns null on success, or a message to show.
  Future<String?> submit({
    required String deckId,
    required String name,
    required String icon,
    required List<String> words,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > maxNameLength) {
      return 'Deck names can be up to $maxNameLength characters.';
    }
    if (words.length < minWords) {
      return 'A deck needs at least $minWords words to be shared.';
    }
    if (!await _firebaseService.hasInternetConnection()) {
      return 'No internet connection.';
    }
    try {
      await _collection.add({
        'name': cleanName,
        'icon': icon,
        'words': words.take(maxWords).toList(),
        'submittedAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 20));
      final prefs = await SharedPreferences.getInstance();
      final sent = prefs.getStringList(_submittedKey) ?? [];
      await prefs.setStringList(_submittedKey, [...sent, deckId]);
      return null;
    } catch (e) {
      debugPrint('SubmissionService.submit error: $e');
      return 'Couldn\'t send the deck. Please try again later.';
    }
  }

  /// Admin only: decks waiting for review, oldest first.
  Future<List<DeckSubmission>> pending() async {
    final snapshot = await _collection.orderBy('submittedAt').get();
    return snapshot.docs
        .map((d) => DeckSubmission.fromFirestore(d.id, d.data()))
        .toList();
  }

  /// Admin only: how many decks are waiting. 0 if that can't be read.
  Future<int> pendingCount() async {
    try {
      final result = await _collection.count().get();
      return result.count ?? 0;
    } catch (e) {
      debugPrint('SubmissionService.pendingCount error: $e');
      return 0;
    }
  }

  /// Admin only: publishes the deck to the online decks and removes the
  /// submission. Returns false if the upload failed.
  Future<bool> approve(DeckSubmission submission,
      {required String name,
      required String icon,
      required List<String> words}) async {
    final id = const Uuid().v4();
    final category = CategoryModel(
      id: id,
      name: name.trim(),
      icon: icon,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
    );
    final wordModels = [
      for (final w in words)
        WordModel(id: const Uuid().v4(), categoryId: id, word: w),
    ];
    final ok =
        await _firebaseService.saveCategoryToFirebase(category, wordModels);
    if (ok) await reject(submission.id);
    return ok;
  }

  /// Admin only: deletes the submission.
  Future<void> reject(String submissionId) =>
      _collection.doc(submissionId).delete();
}
