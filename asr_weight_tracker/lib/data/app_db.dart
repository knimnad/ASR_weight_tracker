import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();

  Database? _db;

  Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;

    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'asr_weight_tracker.db');

    final database = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) async {
        // IMPORTANT: enable foreign keys
        await db.execute('PRAGMA foreign_keys = ON;');
      },
      onCreate: (db, version) async {
        // Persons
        await db.execute('''
          CREATE TABLE persons (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            full_name TEXT NOT NULL UNIQUE,
            height_m REAL
          );
        ''');

        // Measurements (1 per person per date) => overwrite using UNIQUE + ON CONFLICT REPLACE
        await db.execute('''
          CREATE TABLE measurements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            person_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            weight_kg REAL NOT NULL,
            bmi REAL,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY (person_id) REFERENCES persons(id) ON DELETE CASCADE,
            UNIQUE (person_id, date) ON CONFLICT REPLACE
          );
        ''');

        // Seed some example persons (replace with your real DB names)
        final seedNames = <String>[
          'Arachchi K.A.K.N.K',
          'Kumara T.K',
          'Withana H.I',
        ];

        for (final n in seedNames) {
          await db.insert('persons', {'full_name': n});
        }
      },
    );

    _db = database;
    return database;
  }
}
