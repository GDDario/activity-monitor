import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';
import 'package:app/data/services/database/migrations/text_constraints.dart';

class Migration0005OpenOverdue extends DatabaseMigration {
  const Migration0005OpenOverdue()
    : super(5, _apply, name: '0005_open_overdue');
}

void _apply(Database db) {
  db.execute(
    'CREATE TEMP TABLE saved_indicators AS '
    'SELECT rowid AS saved_rowid, * FROM indicators ORDER BY rowid',
  );
  db.execute('DROP TABLE indicators');
  db.execute('''CREATE TABLE indicators (
      id TEXT PRIMARY KEY NOT NULL,
      panel_id TEXT NOT NULL REFERENCES indicator_panels(id) ON DELETE CASCADE,
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0),
      measure TEXT NOT NULL CHECK (measure IN (
        'completedTasks', 'completionRate', 'trackedTime', 'sessions',
        'activeDays', 'field', 'goalsReached', 'goal', 'openTasks', 'overdueTasks'
      )),
      source_kind TEXT NOT NULL CHECK (source_kind IN ('everything', 'type', 'task', 'goal', 'tag')),
      source_id TEXT,
      field_type_id TEXT,
      field_id TEXT,
      view TEXT NOT NULL CHECK (view IN ('number', 'overTime', 'ranking', 'progress', 'list')),
      period TEXT CHECK (period IS NULL OR period IN ('day', 'week', 'month', 'quarter', 'year')),
      wide INTEGER NOT NULL CHECK (wide IN (0, 1)),
      name TEXT CHECK (name IS NULL OR (${boundedTextCheck('name', 60)})),
      UNIQUE (panel_id, position),
      CHECK ((source_kind = 'everything') = (source_id IS NULL)),
      CHECK ((measure = 'field') = (field_type_id IS NOT NULL)),
      CHECK ((measure = 'field') = (field_id IS NOT NULL)),
      CHECK ((measure = 'goal') = (source_kind = 'goal')),
      CHECK (source_kind != 'tag' OR measure NOT IN ('field', 'goal', 'goalsReached'))
    )''');
  final columns = db
      .select('PRAGMA table_info(indicators)')
      .map((row) => row['name'])
      .join(',');
  db.execute(
    'INSERT INTO indicators(rowid,$columns) '
    'SELECT saved_rowid,$columns FROM saved_indicators ORDER BY saved_rowid',
  );
  final oldCount = db
      .select('SELECT count(*) AS n FROM saved_indicators')
      .single['n'];
  final newCount = db
      .select('SELECT count(*) AS n FROM indicators')
      .single['n'];
  if (oldCount != newCount) throw StateError('Lost rows rebuilding indicators');
  db.execute('DROP TABLE saved_indicators');
}
