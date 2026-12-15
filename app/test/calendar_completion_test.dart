import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/calendar_database.dart';
import 'package:app/data/services/database/migrations.dart';

void main() {
  test(
    'new entries are pending and completion status is constrained',
    () async {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks (id, title, start_date, cadence) VALUES ('old', 'Existing', '2024-01-01', 'daily')",
      );
      db.execute(
        "INSERT INTO task_occurrences (id, task_id, scheduled_date, effective_date) VALUES ('old', 'old', '2024-01-01', '2024-01-01')",
      );
      expect(
        db
            .select("SELECT completed FROM task_occurrences WHERE id = 'old'")
            .single['completed'],
        0,
      );
      db.execute("UPDATE task_occurrences SET completed = 1 WHERE id = 'old'");
      expect(
        () => db.execute(
          "UPDATE task_occurrences SET completed = 2 WHERE id = 'old'",
        ),
        throwsA(isA<SqliteException>()),
      );
      migrateDatabase(db);
      final data = await CalendarDatabase(() async => db).load();
      expect(
        data.entries.singleWhere((entry) => entry.id == 'old').isDone,
        isTrue,
      );
    },
  );
}
