import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    try {
      final dbPath = await getDatabasesPath();
      final path = p.join(dbPath, 'asr_weight_tracker.db');

      final database = await openDatabase(
        path,
        version: 3, // bumped due to schema changes (idx+name)
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) async {
          await _createAll(db);
          await _seed(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          // DEV upgrade: drop & recreate (safe for now)
          await db.execute('DROP TABLE IF EXISTS weight_entries;');
          await db.execute('DROP TABLE IF EXISTS persons;');
          await _createAll(db);
          await _seed(db);
        },
      );

      _db = database;
      return database;
    } catch (e) {
      debugPrint('❌ Database error: $e');
      rethrow;
    }

  }

  Future<void> _createAll(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS persons (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL
      );

    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS weight_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        person_id TEXT NOT NULL,
        date TEXT NOT NULL,
        weight REAL NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY(person_id) REFERENCES persons(id) ON DELETE CASCADE,
        UNIQUE(person_id, date) ON CONFLICT REPLACE
      );
    ''');
  }

    Future<void> _seed(Database db) async {
    // Optional seed for testing
    final seed = <Map<String, Object?>>[
      {'id': '220039', 'name': 'Person 1'},
      {'id': '220030', 'name': 'Person 2'},
      {'id': '220031', 'name': 'Person 3'},
    ];

    for (final row in seed) {
      await db.insert('persons', row, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
}
