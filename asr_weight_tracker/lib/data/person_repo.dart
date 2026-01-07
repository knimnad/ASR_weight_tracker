import '../models/person.dart';
import 'app_db.dart';

class PersonRepo {
  Future<List<Person>> getAllPersons() async {
    final db = await AppDb.instance.db;
    final rows = await db.query('persons', orderBy: 'full_name ASC');
    return rows.map(Person.fromMap).toList();
  }

  Future<int> addPerson({required String fullName, double? heightM}) async {
    final db = await AppDb.instance.db;
    return db.insert(
      'persons',
      {'full_name': fullName, 'height_m': heightM},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> updateHeight({required int personId, required double heightM}) async {
    final db = await AppDb.instance.db;
    await db.update(
      'persons',
      {'height_m': heightM},
      where: 'id = ?',
      whereArgs: [personId],
    );
  }

  Future<Person?> getPersonById(int id) async {
    final db = await AppDb.instance.db;
    final rows = await db.query('persons', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Person.fromMap(rows.first);
  }
}
