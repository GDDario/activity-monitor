import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';

class Migration0003FocusRevision extends DatabaseMigration {
  const Migration0003FocusRevision()
    : super(3, _apply, name: '0003_focus_revision');
}

void _apply(Database db) {
  db.execute(
    'ALTER TABLE focus_session ADD COLUMN revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0)',
  );
}
