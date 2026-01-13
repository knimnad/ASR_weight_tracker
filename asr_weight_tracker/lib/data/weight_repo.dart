import 'package:sqflite/sqflite.dart';
import '../models/weight_entry.dart';
import '../utils/date_utils.dart';
import 'app_db.dart';
import 'person_repo.dart';

class WeightRepo {
  final _personRepo = PersonRepo();

  /// Saves today's weight for an existing person.
  /// - If personId does NOT exist -> throws Exception("ID not found: ...") and does NOT save.
  /// - If weight already exists for today -> overwrites it (replace).
  Future<void> upsertDailyWeight({
  required String personId,
  required double weight,
  DateTime? date,
  }) async {
    final db = await AppDb.instance.db;

    // 1) Validate weight range
    if (weight <= 0 || weight > 200) {
      throw Exception('Invalid weight: $weight (must be 0 - 200)');
    }

    // 2) Ensure person exists (DO NOT auto-create)
    final exists = await _personRepo.existsById(personId);
    if (!exists) {
      throw Exception('ID not found: $personId');
    }

    // 3) Overwrite logic for same day
    final d = ymd(date ?? DateTime.now());
    final nowIso = DateTime.now().toIso8601String();

    await db.insert(
      'weight_entries',
      {
        'person_id': personId,
        'date': d,
        'weight': weight,
        'created_at': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace, // overwrite if same (person_id, date)
    );
  }

  Future<double?> latestWeight(String personId) async {
    final db = await AppDb.instance.db;
    final rows = await db.query(
      'weight_entries',
      columns: ['weight'],
      where: 'person_id = ?',
      whereArgs: [personId],
      orderBy: 'date DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (rows.first['weight'] as num).toDouble();
  }

  Future<List<WeightEntry>> historyLastDays({
    required String personId,
    required int days,
  }) async {
    final db = await AppDb.instance.db;
    final now = DateTime.now();
    final d = ymd(now.subtract(Duration(days: days)));
    final to = ymd(now);

    final rows = await db.query(
      'weight_entries',
      where: 'person_id = ? AND date BETWEEN ? AND ?',
      whereArgs: [personId, d, to],
      orderBy: 'date ASC',
    );
    return rows.map(WeightEntry.fromMap).toList();
  }
}
