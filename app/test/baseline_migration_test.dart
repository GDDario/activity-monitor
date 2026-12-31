import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/migrations/migration_0001_baseline.dart';

import 'helpers/schema_listing.dart';

const _version9History = [
  '0001_create_calendar_tables',
  '0002_seed_calendar_examples',
  '0003_add_calendar_completion',
  '0004_create_task_tables',
  '0005_add_people_metadata',
  '0006_create_local_profile',
  '0007_create_notification_settings',
  '0008_add_task_tracking',
  '0009_create_focus_session',
];

Map<String, String> _version9Schema() =>
    parseSchemaListing(File('test/fixtures/schema_v9.sql').readAsStringSync());

Future<String> _databasePath() async {
  final directory = await Directory('../.scratches').createTemp('baseline-');
  addTearDown(() => directory.delete(recursive: true));
  return '${directory.path}/activity_monitor.db';
}

/// The version-9 schema with only the differences documented in the plan of
/// feature 9: no duration timer, the new focus session shape, session time
/// segments, the two by-start indexes, and goal storage.
Map<String, String> _expectedBaselineSchema() {
  final schema = _version9Schema();
  expect(schema.remove('table task_tracking_timer'), isNotNull);
  expect(schema, contains('table focus_session'));
  schema['table focus_session'] =
      'CREATE TABLE focus_session(\n'
      '  singleton INTEGER PRIMARY KEY CHECK(singleton=1),\n'
      '  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,\n'
      '  occurrence_id TEXT REFERENCES task_occurrences(id) ON DELETE CASCADE,\n'
      '  log_id TEXT NOT NULL,\n'
      "  phase TEXT NOT NULL CHECK(phase IN('focus', 'shortBreak', 'longBreak')),\n"
      '  interval_number INTEGER NOT NULL CHECK(interval_number BETWEEN 1 AND 4),\n'
      '  remaining_ms INTEGER NOT NULL CHECK(remaining_ms>=0),\n'
      '  ends_at_ms INTEGER,\n'
      '  running_since_ms INTEGER\n'
      ')';
  schema.addAll({
    'table task_activity_segments':
        'CREATE TABLE task_activity_segments(\n'
        '  log_id TEXT NOT NULL REFERENCES task_activity_logs(id) ON DELETE CASCADE,\n'
        '  position INTEGER NOT NULL CHECK(position >= 0),\n'
        '  started_at_utc TEXT NOT NULL,\n'
        '  ended_at_utc TEXT NOT NULL CHECK(ended_at_utc > started_at_utc),\n'
        '  PRIMARY KEY(log_id, position)\n'
        ')',
    'index task_activity_segments_by_start':
        'CREATE INDEX task_activity_segments_by_start '
        'ON task_activity_segments(started_at_utc)',
    'index task_activity_logs_by_start':
        'CREATE INDEX task_activity_logs_by_start '
        'ON task_activity_logs(recorded_at, id)',
  });
  schema.addAll(_goalSchema());
  return schema;
}

const _whitespace =
    'char(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,8198,'
    '8199,8200,8201,8202,8232,8233,8239,8287,12288,65279)';

String _date(String name) =>
    'instr($name, char(0)) = 0 AND length($name) = 10 AND $name '
    "GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' "
    "AND substr($name, 6, 2) BETWEEN '01' AND '12' "
    "AND substr($name, 9, 2) BETWEEN '01' AND '31'";

/// The goal storage declared by the plan, spelled out independently of the
/// migration and normalized like any other database.
Map<String, String> _goalSchema() {
  final db = sqlite3.openInMemory();
  try {
    db.execute('''
      CREATE TABLE goals (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL CHECK (instr(title, char(0)) = 0
          AND length(title) <= 200 AND length(trim(title, $_whitespace)) > 0),
        description TEXT CHECK (description IS NULL OR
          (instr(description, char(0)) = 0 AND length(description) <= 10000)),
        measure TEXT NOT NULL CHECK (measure IN ('time', 'sessions', 'activeDays', 'occurrences', 'metric')),
        unit TEXT CHECK (unit IS NULL OR
          (instr(unit, char(0)) = 0 AND length(unit) <= 32)),
        cadence TEXT NOT NULL CHECK (cadence IN ('week', 'month', 'quarter', 'year', 'fixed')),
        start_date TEXT NOT NULL CHECK (${_date('start_date')}),
        end_date TEXT CHECK (end_date IS NULL OR (${_date('end_date')})),
        state TEXT NOT NULL CHECK (state IN ('active', 'paused', 'archived')),
        archived_on TEXT CHECK (archived_on IS NULL OR (${_date('archived_on')})),
        revision INTEGER NOT NULL DEFAULT 0 CHECK (typeof(revision) = 'integer' AND revision >= 0),
        created_at_utc TEXT NOT NULL,
        CHECK ((measure = 'metric') = (unit IS NOT NULL)),
        CHECK (end_date IS NULL OR (cadence = 'fixed' AND end_date > start_date))
      )''');
    db.execute('''
      CREATE TABLE goal_tasks (
        goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        metric_id TEXT CHECK (metric_id IS NULL OR length(trim(metric_id, $_whitespace)) > 0),
        PRIMARY KEY (goal_id, task_id)
      )''');
    db.execute(
      'CREATE INDEX goal_tasks_by_task ON goal_tasks(task_id, goal_id)',
    );
    db.execute('''
      CREATE TABLE goal_targets (
        goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
        effective_from TEXT NOT NULL CHECK (${_date('effective_from')}),
        target REAL NOT NULL CHECK (typeof(target) = 'real' AND target > 0 AND target < 9e999),
        PRIMARY KEY (goal_id, effective_from)
      )''');
    db.execute('''
      CREATE TABLE goal_breaks (
        id TEXT PRIMARY KEY NOT NULL,
        goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
        kind TEXT NOT NULL CHECK (kind IN ('break', 'pause')),
        from_date TEXT NOT NULL CHECK (${_date('from_date')}),
        until_date TEXT CHECK (until_date IS NULL OR (${_date('until_date')})),
        CHECK (until_date IS NULL OR until_date >= from_date),
        CHECK (kind = 'pause' OR until_date IS NOT NULL)
      )''');
    db.execute(
      'CREATE UNIQUE INDEX goal_breaks_open_pause ON goal_breaks(goal_id) '
      "WHERE kind = 'pause' AND until_date IS NULL",
    );
    return schemaObjects(db);
  } finally {
    db.close();
  }
}

/// A database as the removed migrations 0001-0009 left it, rebuilt from the
/// schema captured before they were consolidated.
void _createVersion9Database(String path) {
  final db = sqlite3.open(path);
  final schema = _version9Schema();
  // SQLite creates sqlite_sequence itself; indexes need their tables first.
  for (final kind in ['table ', 'index ']) {
    for (final object in schema.entries) {
      if (object.key.startsWith(kind) &&
          object.key != 'table sqlite_sequence') {
        db.execute(object.value);
      }
    }
  }
  for (final name in _version9History) {
    db.execute('INSERT INTO migrations (migration, batch) VALUES (?, 1)', [
      name,
    ]);
  }
  db.execute('PRAGMA user_version = 9');
  db.close();
}

void main() {
  test('a fresh database has the baseline schema and one history row', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);

    migrateDatabase(db, migrations: const [Migration0001Baseline()]);

    expect(schemaObjects(db), _expectedBaselineSchema());
    expect(db.select('PRAGMA user_version').single.values.single, 1);
    expect(db.select('SELECT migration, batch FROM migrations'), [
      {'migration': '0001_baseline', 'batch': 1},
    ]);
  });

  test('a new installation starts twice with no example records', () async {
    final path = await _databasePath();

    initializeDatabaseAtPath(path);
    initializeDatabaseAtPath(path);

    final db = sqlite3.open(path);
    addTearDown(db.close);
    for (final table in [
      'tasks',
      'task_occurrences',
      'task_participants',
      'calendar_participants',
    ]) {
      expect(db.select('SELECT * FROM $table'), isEmpty, reason: table);
    }
    expect(db.select('SELECT * FROM migrations'), hasLength(2));
    // Required rows are not examples: they stay as an upgrade left them.
    expect(db.select('SELECT slot, enabled FROM notification_settings'), [
      {'slot': 1, 'enabled': 0},
    ]);
    final types = db.select('SELECT builtin, notice FROM task_types');
    expect(types, isNotEmpty);
    expect(types.every((t) => t['builtin'] == 1 && t['notice'] == 0), isTrue);
  });

  test('a version-9 database is unsupported and left byte-identical', () async {
    final path = await _databasePath();
    _createVersion9Database(path);
    final before = File(path).readAsBytesSync();

    expect(
      () => initializeDatabaseAtPath(path),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'Unsupported database version',
        ),
      ),
    );

    expect(File(path).readAsBytesSync(), before);
    expect(File(path).parent.listSync(), hasLength(1));
  });

  test('a version-1 database without migration history is rejected and left '
      'byte-identical', () async {
    final path = await _databasePath();
    final db = sqlite3.open(path);
    db.execute('CREATE TABLE existing (value TEXT)');
    db.execute("INSERT INTO existing VALUES ('kept')");
    db.execute('PRAGMA user_version = 1');
    db.close();
    final before = File(path).readAsBytesSync();

    expect(
      () => initializeDatabaseAtPath(path),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'Database migration history is missing',
        ),
      ),
    );

    expect(File(path).readAsBytesSync(), before);
    expect(File(path).parent.listSync(), hasLength(1));
  });
}
