import 'package:flutter_test/flutter_test.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/services/database_helper.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Stands in for Firestore: holds decks in memory.
class FakeFirebaseService implements FirebaseService {
  bool online = true;
  final Map<String, CategoryModel> categories = {};
  final Map<String, List<WordModel>> words = {};
  final List<String> uploaded = [];

  void addDeck(String id, String name, List<String> deckWords,
      {int lastUpdated = 1000}) {
    categories[id] = CategoryModel(
        id: id, name: name, icon: 'category', lastUpdated: lastUpdated);
    words[id] = [
      for (var i = 0; i < deckWords.length; i++)
        WordModel(id: '$id-w$i', categoryId: id, word: deckWords[i]),
    ];
  }

  @override
  Future<bool> hasInternetConnection() async => online;

  @override
  Future<List<CategoryModel>> getCategories() async =>
      categories.values.toList();

  @override
  Future<({CategoryModel category, List<WordModel> words})?> getDeck(
          String categoryId) async =>
      categories[categoryId] == null
          ? null
          : (
              category: categories[categoryId]!,
              words: List.of(words[categoryId] ?? const <WordModel>[])
            );

  @override
  Future<List<WordModel>> getWordsForCategory(String categoryId) async =>
      List.of(words[categoryId] ?? const []);

  @override
  Future<int> getLatestVersion() async => categories.values
      .fold<int>(0, (max, c) => c.lastUpdated > max ? c.lastUpdated : max);

  @override
  Future<bool> saveCategoryToFirebase(
      CategoryModel category, List<WordModel> deckWords) async {
    uploaded.add(category.id);
    categories[category.id] = category;
    words[category.id] = deckWords;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeFirebaseService: ${invocation.memberName}');
}

class FakeAdminModeManager extends AdminModeManager {
  FakeAdminModeManager() : super.forTesting();
  bool isAdmin = false;

  @override
  Future<bool> isAdminModeEnabled() async => isAdmin;
}

void main() {
  sqfliteFfiInit();

  late Database db;
  late DatabaseHelper dbHelper;
  late FakeFirebaseService firebase;
  late FakeAdminModeManager admin;
  late CategoryRepository repo;

  Future<Database> openFreshDb() => databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: DatabaseHelper.schemaVersion,
          onCreate: DatabaseHelper.createSchema,
          onUpgrade: DatabaseHelper.upgradeSchema,
        ),
      );

  CategoryModel customDeck(String id, String name, {int lastUpdated = 5000}) =>
      CategoryModel(
          id: id,
          name: name,
          icon: 'star',
          lastUpdated: lastUpdated,
          isCustom: true);

  List<WordModel> wordsFor(String categoryId, List<String> list) => [
        for (var i = 0; i < list.length; i++)
          WordModel(
              id: '$categoryId-local$i', categoryId: categoryId, word: list[i]),
      ];

  Future<List<String>> deckNames() async =>
      (await dbHelper.getCategories()).map((c) => c.name).toList()..sort();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openFreshDb();
    dbHelper = DatabaseHelper.withDatabase(db);
    firebase = FakeFirebaseService();
    admin = FakeAdminModeManager();
    repo = CategoryRepository.forTesting(
        firebaseService: firebase,
        databaseHelper: dbHelper,
        adminManager: admin);
  });

  tearDown(() => db.close());

  group('syncData', () {
    test('downloads decks onto an empty device', () async {
      firebase.addDeck('animals', 'Animals', ['Lion', 'Tiger']);
      firebase.addDeck('movies', 'Movies', ['Jaws']);

      expect(await repo.syncData(), isTrue);
      expect(await deckNames(), ['Animals', 'Movies']);
      expect(await repo.getWordsForCategory('Animals'),
          unorderedEquals(['Lion', 'Tiger']));
    });

    test('keeps a custom deck that is not in Firebase', () async {
      firebase.addDeck('animals', 'Animals', ['Lion']);
      await repo.saveCustomDeck(
          customDeck('mine', 'Family Jokes'), wordsFor('mine', ['Uncle Bob']));

      expect(await repo.syncData(), isTrue);

      expect(await deckNames(), ['Animals', 'Family Jokes']);
      expect(await repo.getWordsForCategory('Family Jokes'), ['Uncle Bob']);
    });

    test('still removes a synced deck that was deleted from Firebase',
        () async {
      firebase.addDeck('animals', 'Animals', ['Lion']);
      firebase.addDeck('old', 'Old Deck', ['Gone']);
      await repo.syncData();
      firebase.categories.remove('old');

      await repo.syncData();

      expect(await deckNames(), ['Animals']);
      expect(await dbHelper.getWordsByCategory('old'), isEmpty);
    });

    test('a newer custom deck does not hide Firebase updates', () async {
      firebase.addDeck('animals', 'Animals', ['Lion'], lastUpdated: 1000);
      await repo.syncData();

      // Player makes a deck "now" (timestamp 5000)...
      await repo.saveCustomDeck(customDeck('mine', 'Mine', lastUpdated: 5000),
          wordsFor('mine', ['X']));
      // ...then the admin updates Animals at 2000, still earlier than the custom deck.
      firebase.addDeck('animals', 'Animals', ['Lion', 'Zebra'],
          lastUpdated: 2000);

      await repo.syncData();

      expect(await repo.getWordsForCategory('Animals'),
          unorderedEquals(['Lion', 'Zebra']));
    });

    test('offline sync changes nothing and reports failure', () async {
      await repo.saveCustomDeck(
          customDeck('mine', 'Mine'), wordsFor('mine', ['X']));
      firebase.online = false;

      expect(await repo.syncData(), isFalse);
      expect(await deckNames(), ['Mine']);
    });

    test('notifies listeners only when decks change', () async {
      firebase.addDeck('animals', 'Animals', ['Lion']);
      var notifications = 0;
      repo.dataVersion.addListener(() => notifications++);

      await repo.syncData();
      expect(notifications, 1);

      await repo.syncData(); // nothing new
      expect(notifications, 1);
    });
  });

  group('downloadDeck', () {
    test('saves the deck and its words, replacing an older copy', () async {
      firebase.addDeck('animals', 'Animals', ['Lion', 'Tiger']);
      expect(await repo.downloadDeck('animals'), isTrue);
      expect(await repo.getWordsForCategory('Animals'), ['Lion', 'Tiger']);

      firebase.addDeck('animals', 'Animals', ['Bear']);
      expect(await repo.downloadDeck('animals'), isTrue);
      expect(await repo.getWordsForCategory('Animals'), ['Bear']);
      expect(await repo.downloadDeck('missing'), isFalse);
    });
  });

  group('saveCustomDeck', () {
    test('marks the deck custom when not uploaded', () async {
      await repo.saveCustomDeck(
          customDeck('mine', 'Mine').copyWith(isCustom: false),
          wordsFor('mine', ['X']));
      final saved = await dbHelper.getCategoryByName('Mine');
      expect(saved!.isCustom, isTrue);
      expect(firebase.uploaded, isEmpty);
    });

    test('in admin mode uploads and stores it as a synced deck', () async {
      admin.isAdmin = true;
      await repo.saveCustomDeck(
          customDeck('mine', 'Mine'), wordsFor('mine', ['X']));
      expect(firebase.uploaded, ['mine']);
      expect((await dbHelper.getCategoryByName('Mine'))!.isCustom, isFalse);
    });

    test('alreadyUploaded skips the second upload', () async {
      admin.isAdmin = true;
      await repo.saveCustomDeck(
          customDeck('mine', 'Mine'), wordsFor('mine', ['X']),
          alreadyUploaded: true);
      expect(firebase.uploaded, isEmpty);
      expect((await dbHelper.getCategoryByName('Mine'))!.isCustom, isFalse);
    });
  });

  group('upgrading from database v1', () {
    late String path;

    setUp(() async {
      await db.close();
      path =
          '${(await databaseFactoryFfi.getDatabasesPath())}/upgrade_test_${DateTime.now().microsecondsSinceEpoch}.db';
      // An install from before isCustom existed, with a player-made deck.
      final v1 = await databaseFactoryFfi.openDatabase(path,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) async {
              await db.execute(
                  'CREATE TABLE categories(id TEXT PRIMARY KEY, name TEXT, icon TEXT, lastUpdated INTEGER)');
              await db.execute(
                  'CREATE TABLE words(id TEXT PRIMARY KEY, categoryId TEXT, word TEXT)');
            },
          ));
      await v1.insert('categories', {
        'id': 'animals',
        'name': 'Animals',
        'icon': 'pets',
        'lastUpdated': 1000
      });
      await v1.insert('categories', {
        'id': 'mine',
        'name': 'Old Custom',
        'icon': 'star',
        'lastUpdated': 900
      });
      await v1.insert(
          'words', {'id': 'm1', 'categoryId': 'mine', 'word': 'Inside Joke'});
      await v1.close();

      db = await databaseFactoryFfi.openDatabase(path,
          options: OpenDatabaseOptions(
            version: DatabaseHelper.schemaVersion,
            onCreate: DatabaseHelper.createSchema,
            onUpgrade: DatabaseHelper.upgradeSchema,
          ));
      dbHelper = DatabaseHelper.withDatabase(db);
      repo = CategoryRepository.forTesting(
          firebaseService: firebase,
          databaseHelper: dbHelper,
          adminManager: admin);
    });

    tearDown(() async {
      await db.close();
      await databaseFactoryFfi.deleteDatabase(path);
    });

    test('first sync after upgrade keeps decks missing from Firebase as custom',
        () async {
      firebase.addDeck('animals', 'Animals', ['Lion']);

      await repo.syncData();

      final mine = await dbHelper.getCategoryByName('Old Custom');
      expect(mine, isNotNull);
      expect(mine!.isCustom, isTrue);
      expect(await repo.getWordsForCategory('Old Custom'), ['Inside Joke']);
      expect((await dbHelper.getCategoryByName('Animals'))!.isCustom, isFalse);

      // The rescue happens once; later syncs behave normally and keep custom decks.
      await repo.syncData();
      expect(await deckNames(), ['Animals', 'Old Custom']);
    });
  });
}
