import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';

/// A baseline database holding two stored tasks, one pending and one done,
/// shared by one companion, beside a table the app does not own.
void createStoredTaskFixture(Database db) {
  migrateDatabase(db);
  seedStoredTasks(db);
}

void seedStoredTasks(Database db) {
  db.execute(
    "INSERT INTO calendar_participants(id,name) VALUES ('person', '  Alex 👩🏽‍💻  ')",
  );
  for (final (id, title, date, cadence, done) in [
    ('pending-id', '  Example: Café 🧘  ', '2024-02-29', 'daily', 0),
    ('done-id', 'Weekly review', '2026-11-01', 'weekly', 1),
  ]) {
    db.execute(
      'INSERT INTO tasks (id, title, start_date, cadence) VALUES (?, ?, ?, ?)',
      [id, title, date, cadence],
    );
    db.execute(
      'INSERT INTO task_occurrences (id, task_id, scheduled_date, effective_date, completed) VALUES (?, ?, ?, ?, ?)',
      [id, id, date, date, done],
    );
    db.execute("INSERT INTO task_participants VALUES (?, 'person')", [id]);
  }
  db.execute('CREATE TABLE unrelated (value TEXT NOT NULL)');
  db.execute("INSERT INTO unrelated VALUES ('keep')");
}

/// Only execute/select are intercepted; every statement still uses real SQLite.
class InterceptedMigrationDatabase implements Database {
  InterceptedMigrationDatabase(this.database, this.afterStatement);
  final Database database;
  final void Function(String sql) afterStatement;

  @override
  void execute(String sql, [List<Object?> parameters = const []]) {
    database.execute(sql, parameters);
    afterStatement(sql);
  }

  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    final result = database.select(sql, parameters);
    afterStatement(sql);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
