import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';

class DatabaseHelper {
  static const int schemaVersion = 2;

  /// Set when an install older than v2 is upgraded. Before v2 the app didn't
  /// record which decks were made on the device, so the first sync afterwards
  /// keeps any deck missing from Firebase (marking it custom) instead of
  /// deleting it. See CategoryRepository.syncData.
  static const String customDeckMigrationKey = 'customDeckMigrationPending';

  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  /// For tests: wrap an already-open database (e.g. an in-memory FFI one).
  DatabaseHelper.withDatabase(Database db) : _database = db;

  Database? _database;

  Future<Database> get database async {
    return _database ??= await _initDatabase();
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'guess_it.db');
    return await openDatabase(
      path,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories(
        id TEXT PRIMARY KEY,
        name TEXT,
        icon TEXT,
        lastUpdated INTEGER,
        isCustom INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE words(
        id TEXT PRIMARY KEY,
        categoryId TEXT,
        word TEXT,
        FOREIGN KEY (categoryId) REFERENCES categories (id)
      )
    ''');
    await db.execute('CREATE INDEX idx_words_category ON words(categoryId)');
  }

  static Future<void> upgradeSchema(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // v2: remember which decks were made on this device so sync leaves them alone.
      await db.execute('ALTER TABLE categories ADD COLUMN isCustom INTEGER NOT NULL DEFAULT 0');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_words_category ON words(categoryId)');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(customDeckMigrationKey, true);
    }
  }

  // Category operations
  Future<void> insertCategory(CategoryModel category) async {
    final db = await database;
    await db.insert(
      'categories',
      category.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> insertCategories(List<CategoryModel> categories) async {
    final db = await database;
    final batch = db.batch();
    
    for (var category in categories) {
      batch.insert(
        'categories',
        category.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    
    await batch.commit(noResult: true);
  }

  Future<List<CategoryModel>> getCategories() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query('categories');
    
    return List.generate(maps.length, (i) {
      return CategoryModel.fromMap(maps[i]);
    });
  }

  Future<CategoryModel?> getCategoryByName(String name) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'categories',
      where: 'name = ?',
      whereArgs: [name],
    );
    
    if (maps.isNotEmpty) {
      return CategoryModel.fromMap(maps.first);
    }
    return null;
  }

  Future<int> getLastUpdatedTimestamp() async {
    final db = await database;
    final result = await db.rawQuery(
      // Custom decks are stamped with local time, so they'd make sync skip
      // Firebase updates older than them.
      'SELECT MAX(lastUpdated) as lastUpdated FROM categories WHERE isCustom = 0'
    );
    
    return result.first['lastUpdated'] as int? ?? 0;
  }

  // Word operations
  Future<void> insertWord(WordModel word) async {
    final db = await database;
    await db.insert(
      'words',
      word.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> insertWords(List<WordModel> words) async {
    final db = await database;
    final batch = db.batch();
    
    for (var word in words) {
      batch.insert(
        'words',
        word.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    
    await batch.commit(noResult: true);
  }

  Future<void> clearWordsForCategory(String categoryId) async {
    final db = await database;
    await db.delete(
      'words',
      where: 'categoryId = ?',
      whereArgs: [categoryId],
    );
  }

  Future<List<WordModel>> getWordsByCategory(String categoryId) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'words',
      where: 'categoryId = ?',
      whereArgs: [categoryId],
    );
    
    return List.generate(maps.length, (i) {
      return WordModel.fromMap(maps[i]);
    });
  }

  Future<List<String>> getWordStringsByCategory(String categoryName) async {
    final category = await getCategoryByName(categoryName);
    if (category == null) return [];

    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'words',
      columns: ['word'],
      where: 'categoryId = ?',
      whereArgs: [category.id],
    );
    return List.generate(maps.length, (i) => maps[i]['word'] as String);
  }

  Future<List<String>> getAllWords() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'words',
      columns: ['word'],
    );
    
    return List.generate(maps.length, (i) => maps[i]['word'] as String);
  }

  // Utility methods

  /// Deletes every deck that came from Firebase, keeping the player's custom decks.
  Future<void> clearSyncedData() async {
    final db = await database;
    await db.delete(
      'words',
      where: 'categoryId IN (SELECT id FROM categories WHERE isCustom = 0)',
    );
    await db.delete('categories', where: 'isCustom = 0');
  }

  Future<void> markCustom(List<String> categoryIds) async {
    if (categoryIds.isEmpty) return;
    final db = await database;
    final placeholders = List.filled(categoryIds.length, '?').join(',');
    await db.update(
      'categories',
      {'isCustom': 1},
      where: 'id IN ($placeholders)',
      whereArgs: categoryIds,
    );
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('words');
    await db.delete('categories');
  }

  Future<int> deleteCategory(String categoryId) async {
    final db = await database;
    await db.delete('words', where: 'categoryId = ?', whereArgs: [categoryId]);
    return db.delete('categories', where: 'id = ?', whereArgs: [categoryId]);
  }
}