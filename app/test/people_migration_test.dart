import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';

void main() {
  test('long names and multi-person membership are kept without invented metadata', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(db);
    db.execute('INSERT INTO calendar_participants(id,name) VALUES (?,?)', [
      'long',
      '😀' * 120,
    ]);
    db.execute(
      "INSERT INTO calendar_participants(id,name) VALUES ('other','Alex')",
    );
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('task','Walk','2026-11-18')",
    );
    db.execute(
      "INSERT INTO task_participants VALUES ('task','long'), ('task','other')",
    );
    List<Map<String, Object?>> links() => db
        .select('SELECT * FROM task_participants ORDER BY participant_id')
        .map((r) => Map<String, Object?>.from(r))
        .toList();
    final original = links();
    expect(original, hasLength(2));
    migrateDatabase(db);
    expect(
      db
          .select(
            'SELECT name,role,revision FROM calendar_participants WHERE id=?',
            ['long'],
          )
          .single
          .values,
      ['😀' * 120, null, 0],
    );
    expect(links(), original);
    expect(db.select('SELECT * FROM person_categories'), isEmpty);
  });
  test('a conflicting people table rolls back the whole baseline', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE person_categories (unexpected TEXT)');
    db.execute("INSERT INTO person_categories VALUES ('kept')");
    expect(() => migrateDatabase(db), throwsA(isA<SqliteException>()));
    expect(db.select('PRAGMA user_version').single.values.single, 0);
    expect(db.select("SELECT name FROM sqlite_master WHERE type = 'table'"), [
      {'name': 'person_categories'},
    ]);
    expect(
      db.select('PRAGMA table_info(person_categories)').map((r) => r['name']),
      ['unexpected'],
    );
    expect(
      db
          .select('SELECT unexpected FROM person_categories')
          .single['unexpected'],
      'kept',
    );
  });
}
