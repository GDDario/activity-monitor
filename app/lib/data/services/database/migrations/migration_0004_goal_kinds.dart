import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';
import 'package:app/data/services/database/migrations/text_constraints.dart';

class Migration0004GoalKinds extends DatabaseMigration {
  const Migration0004GoalKinds() : super(4, _apply, name: '0004_goal_kinds');
}

String _date(String name) =>
    "instr($name, char(0)) = 0 AND length($name) = 10 AND $name GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' "
    "AND substr($name, 6, 2) BETWEEN '01' AND '12' AND substr($name, 9, 2) BETWEEN '01' AND '31'";

void _apply(Database db) {
  // Dropping goals cascades to its children; foreign keys stay on in this transaction.
  const tables = ['goals', 'goal_tasks', 'goal_targets', 'goal_breaks'];
  for (final table in tables) {
    db.execute(
      'CREATE TEMP TABLE saved_$table AS SELECT rowid AS saved_rowid, * FROM $table ORDER BY rowid',
    );
  }
  for (final table in tables.reversed) {
    db.execute('DROP TABLE $table');
  }
  db.execute('''CREATE TABLE goals (
      id TEXT PRIMARY KEY NOT NULL,
      title TEXT NOT NULL CHECK (${boundedTextCheck('title', 200)}),
      description TEXT CHECK (description IS NULL OR (${boundedTextCheck('description', 10000, blank: true)})),
      measure TEXT NOT NULL CHECK (measure IN ('time', 'sessions', 'activeDays', 'occurrences', 'metric', 'completionRate', 'level', 'finishedTasks')),
      unit TEXT CHECK (unit IS NULL OR (${boundedTextCheck('unit', 32, blank: true)})),
      cadence TEXT NOT NULL CHECK (cadence IN ('week', 'month', 'quarter', 'year', 'fixed')),
      start_date TEXT NOT NULL CHECK (${_date('start_date')}),
      end_date TEXT CHECK (end_date IS NULL OR (${_date('end_date')})),
      state TEXT NOT NULL CHECK (state IN ('active', 'paused', 'archived')),
      archived_on TEXT CHECK (archived_on IS NULL OR (${_date('archived_on')})),
      revision INTEGER NOT NULL DEFAULT 0 CHECK (typeof(revision) = 'integer' AND revision >= 0),
      created_at_utc TEXT NOT NULL,
      direction TEXT NOT NULL DEFAULT 'atLeast' CHECK (direction IN ('atLeast', 'atMost')),
      reading TEXT CHECK (reading IN ('latest', 'best')),
      source_type_id TEXT,
      source_field_id TEXT,
      CHECK ((measure IN ('metric', 'level')) = (unit IS NOT NULL)),
      CHECK ((measure = 'level') = (reading IS NOT NULL)),
      CHECK (measure NOT IN ('completionRate', 'finishedTasks') OR direction = 'atLeast'),
      CHECK (source_type_id IS NULL OR (length(trim(source_type_id, $sqlWhitespace)) > 0 AND measure != 'level')),
      CHECK ((source_type_id IS NOT NULL AND measure = 'metric') = (source_field_id IS NOT NULL)),
      CHECK (source_field_id IS NULL OR length(trim(source_field_id, $sqlWhitespace)) > 0),
      CHECK (end_date IS NULL OR (cadence = 'fixed' AND end_date > start_date))
    )''');
  // Whether a metric is required depends on the goal's measure, which only
  // the domain model can check.
  db.execute('''CREATE TABLE goal_tasks (
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      metric_id TEXT CHECK (metric_id IS NULL OR length(trim(metric_id, $sqlWhitespace)) > 0),
      PRIMARY KEY (goal_id, task_id)
    )''');
  db.execute('CREATE INDEX goal_tasks_by_task ON goal_tasks(task_id, goal_id)');
  // Time targets are stored in seconds.
  db.execute('''CREATE TABLE goal_targets (
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      effective_from TEXT NOT NULL CHECK (${_date('effective_from')}),
      target REAL NOT NULL CHECK (typeof(target) = 'real' AND target > 0 AND target < 9e999),
      PRIMARY KEY (goal_id, effective_from)
    )''');
  db.execute('''CREATE TABLE goal_breaks (
      id TEXT PRIMARY KEY NOT NULL,
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      kind TEXT NOT NULL CHECK (kind IN ('break', 'pause')),
      from_date TEXT NOT NULL CHECK (${_date('from_date')}),
      until_date TEXT CHECK (until_date IS NULL OR (${_date('until_date')})),
      CHECK (until_date IS NULL OR until_date >= from_date),
      CHECK (kind = 'pause' OR until_date IS NOT NULL)
    )''');
  db.execute(
    "CREATE UNIQUE INDEX goal_breaks_open_pause ON goal_breaks(goal_id) WHERE kind = 'pause' AND until_date IS NULL",
  );
  db.execute(
    '''INSERT INTO goals(rowid,id,title,description,measure,unit,cadence,start_date,end_date,state,archived_on,revision,created_at_utc)
      SELECT saved_rowid,id,title,description,measure,unit,cadence,start_date,end_date,state,archived_on,revision,created_at_utc FROM saved_goals ORDER BY saved_rowid''',
  );
  for (final table in tables.skip(1)) {
    final columns = db
        .select('PRAGMA table_info($table)')
        .map((row) => row['name'])
        .join(',');
    db.execute(
      'INSERT INTO $table(rowid,$columns) SELECT saved_rowid,$columns FROM saved_$table ORDER BY saved_rowid',
    );
  }
  for (final table in tables) {
    final oldCount = db
        .select('SELECT count(*) AS n FROM saved_$table')
        .single['n'];
    final newCount = db.select('SELECT count(*) AS n FROM $table').single['n'];
    if (oldCount != newCount) throw StateError('Lost rows rebuilding $table');
    db.execute('DROP TABLE saved_$table');
  }
}
