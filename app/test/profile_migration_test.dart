import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';

import 'helpers/task_migration_fixture.dart';

void main() {
  test(
    'reopening preserves tasks and companions without inventing a profile',
    () {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      createStoredTaskFixture(db);
      db.execute(
        "INSERT INTO person_categories SELECT id,'work' FROM calendar_participants",
      );
      Map<String, List<Map<String, Object?>>> rows() => {
        for (final table in [
          'tasks',
          'task_occurrences',
          'calendar_participants',
          'task_participants',
          'person_categories',
        ])
          table: db
              .select('SELECT * FROM $table')
              .map((r) => Map<String, Object?>.from(r))
              .toList(),
      };
      final before = rows();
      expect(before.values, everyElement(isNotEmpty));
      expect(before['tasks']!.map((r) => r['tracking_setup']), ['{}', '{}']);
      migrateDatabase(db);
      expect(db.select('PRAGMA user_version').single.values.single, 1);
      expect(db.select('SELECT * FROM local_profile'), isEmpty);
      expect(rows(), before);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test(
    'a conflicting profile table rolls back schema, version and history',
    () {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      db.execute('CREATE TABLE local_profile (existing TEXT)');
      db.execute("INSERT INTO local_profile VALUES ('kept')");
      expect(() => migrateDatabase(db), throwsA(isA<SqliteException>()));
      expect(db.select('PRAGMA user_version').single.values.single, 0);
      expect(db.select("SELECT name FROM sqlite_master WHERE type = 'table'"), [
        {'name': 'local_profile'},
      ]);
      expect(
        db.select('PRAGMA table_info(local_profile)').map((r) => r['name']),
        ['existing'],
      );
      expect(
        db.select('SELECT existing FROM local_profile').single['existing'],
        'kept',
      );
    },
  );
}
