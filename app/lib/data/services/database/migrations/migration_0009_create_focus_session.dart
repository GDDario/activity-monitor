import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';

class Migration0009CreateFocusSession extends DatabaseMigration {
  const Migration0009CreateFocusSession()
    : super(9, _apply, name: '0009_create_focus_session');
  static void _apply(Database db) {
    db.execute('''CREATE TABLE focus_session (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1),
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      occurrence_id TEXT NOT NULL REFERENCES task_occurrences(id) ON DELETE CASCADE,
      phase TEXT NOT NULL CHECK(phase IN ('focus','shortBreak','longBreak')),
      interval_number INTEGER NOT NULL CHECK(interval_number BETWEEN 1 AND 4),
      remaining_ms INTEGER NOT NULL CHECK(remaining_ms>=0),
      ends_at_ms INTEGER
    )''');
  }
}
