import '../models/person.dart';
import 'app_db.dart';

class PersonRepo {
  Future<List<Person>> getAll() async {
    final db = await AppDb.instance.db;
    final rows = await db.query('persons');
    final persons = rows.map((e) => Person.fromMap(e)).toList();

    // Sort by numeric ID (220039 < 220040)
    persons.sort((a, b) => _idNum(a.id).compareTo(_idNum(b.id)));
    return persons;
  }

  int _idNum(String id) => int.tryParse(id) ?? 0;

  Future<void> addPerson({required String id, required String name}) async {
    final db = await AppDb.instance.db;

    // Block duplicate ID
    final existing = await db.query(
      'persons',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw Exception('ID already exists');
    }

    await db.insert('persons', {'id': id, 'name': name});
  }

  Future<void> editPerson({
    required String oldId,
    required String newId,
    required String newName,
  }) async {
    final db = await AppDb.instance.db;

    // if ID is changed, ensure new ID is not used by another person
    if (newId != oldId) {
      final existing = await db.query(
        'persons',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [newId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw Exception('New ID already exists');
      }
    }

    // We must update PRIMARY KEY safely:
    // simplest: transaction = insert new + delete old (keeps history cascade rules consistent if you also update weights)
    await db.transaction((txn) async {
      // Update person row
      if (newId == oldId) {
        await txn.update(
          'persons',
          {'name': newName},
          where: 'id = ?',
          whereArgs: [oldId],
        );
      } else {
        // If ID changes, we must also update weight_entries.person_id to newId
        await txn.insert('persons', {'id': newId, 'name': newName});
        await txn.update(
          'weight_entries',
          {'person_id': newId},
          where: 'person_id = ?',
          whereArgs: [oldId],
        );
        await txn.delete('persons', where: 'id = ?', whereArgs: [oldId]);
      }
    });
  }
  Future<bool> existsById(String id) async {
  final db = await AppDb.instance.db;
  final rows = await db.query(
    'persons',
    columns: ['id'],
    where: 'id = ?',
    whereArgs: [id],
    limit: 1,
  );
  return rows.isNotEmpty;
}




  Future<void> deletePerson(String id) async {
    final db = await AppDb.instance.db;
    await db.delete('persons', where: 'id = ?', whereArgs: [id]);
    // weight_entries will delete due to ON DELETE CASCADE (if FK is enabled)
  }
}
