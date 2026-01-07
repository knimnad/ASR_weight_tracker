import 'app_db.dart';

class MeasurementRepo {
  /// Saves today's weight. If same person already has an entry for the same date,
  /// it will OVERWRITE because of UNIQUE(person_id, date) ON CONFLICT REPLACE.
  Future<void> saveDailyWeight({
    required int personId,
    required String date, // YYYY-MM-DD
    required double weightKg,
    double? bmi,
  }) async {
    final db = await AppDb.instance.db;
    await db.insert(
      'measurements',
      {
        'person_id': personId,
        'date': date,
        'weight_kg': weightKg,
        'bmi': bmi,
      },
      // extra safety (unique constraint already handles replace)
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get weights for analytics later
  Future<List<Map<String, Object?>>> getWeights({
    required int personId,
    required String fromDate, // YYYY-MM-DD
    required String toDate,   // YYYY-MM-DD
  }) async {
    final db = await AppDb.instance.db;
    return db.query(
      'measurements',
      where: 'person_id = ? AND date BETWEEN ? AND ?',
      whereArgs: [personId, fromDate, toDate],
      orderBy: 'date ASC',
    );
  }

  /// For testing UI: show today's saved values with person name
  Future<List<Map<String, Object?>>> getTodayWithNames(String date) async {
    final db = await AppDb.instance.db;
    return db.rawQuery('''
      SELECT m.id, m.date, m.weight_kg, m.bmi, p.full_name
      FROM measurements m
      JOIN persons p ON p.id = m.person_id
      WHERE m.date = ?
      ORDER BY p.full_name ASC
    ''', [date]);
  }
}
