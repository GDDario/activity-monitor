import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';
import 'package:app/data/services/database/migrations/migration_0001_baseline.dart';
import 'package:app/data/services/database/migrations/migration_0002_indicator_panels.dart';
import 'package:app/data/services/database/migrations/migration_0003_focus_revision.dart';
import 'package:app/data/services/database/migrations/migration_0004_goal_kinds.dart';
import 'package:app/data/services/database/migrations/migration_0005_open_overdue.dart';

export 'package:app/data/services/database/database_migration.dart';

void migrateDatabase(Database db, {List<DatabaseMigration>? migrations}) {
  final steps =
      migrations ??
      const <DatabaseMigration>[
        Migration0001Baseline(),
        Migration0002IndicatorPanels(),
        Migration0003FocusRevision(),
        Migration0004GoalKinds(),
        Migration0005OpenOverdue(),
      ];
  for (var i = 0; i < steps.length; i++) {
    if (steps[i].version != i + 1) {
      throw StateError(
        'Database migrations must be consecutive and start at 1',
      );
    }
  }
  db.execute('PRAGMA foreign_keys = ON');
  db.execute('BEGIN IMMEDIATE');
  try {
    final current =
        db.select('PRAGMA user_version').single.values.single as int;
    if (current > steps.length) {
      throw StateError('Unsupported database version');
    }
    final hasHistory = db
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'migrations'",
        )
        .isNotEmpty;
    if (!hasHistory && current > 0) {
      throw StateError('Database migration history is missing');
    }
    if (!hasHistory) {
      db.execute(
        'CREATE TABLE migrations (id INTEGER PRIMARY KEY AUTOINCREMENT, migration TEXT NOT NULL UNIQUE, batch INTEGER NOT NULL CHECK(batch > 0))',
      );
    }
    final history = db.select('SELECT migration FROM migrations ORDER BY id');
    if (history.length != current) {
      throw StateError('Database migration history does not match version');
    }
    for (var i = 0; i < current; i++) {
      if (history[i]['migration'] != steps[i].migrationName) {
        throw StateError('Database migration history does not match version');
      }
    }
    final batch =
        (db
                .select(
                  'SELECT COALESCE(MAX(batch), 0) AS last_batch FROM migrations',
                )
                .single['last_batch']
            as int) +
        1;
    for (final step in steps.skip(current)) {
      step.apply(db);
      db.execute('INSERT INTO migrations (migration, batch) VALUES (?, ?)', [
        step.migrationName,
        batch,
      ]);
      db.execute('PRAGMA user_version = ${step.version}');
    }
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
