import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/migrations/migration_0001_baseline.dart';
import 'package:app/data/services/database/migrations/migration_0002_indicator_panels.dart';
import 'package:app/data/services/database/migrations/migration_0003_focus_revision.dart';
import 'package:app/data/services/database/migrations/migration_0004_goal_kinds.dart';

import '../helpers/schema_listing.dart';
import '../helpers/task_migration_fixture.dart';

int _version(Database db) =>
    db.select('PRAGMA user_version').single.values.single as int;

Map<String, List<Map<String, Object?>>> _rows(
  Database db,
  Iterable<String> tables,
) => {
  for (final table in tables)
    table: [
      for (final row in db.select('SELECT * FROM "$table" ORDER BY rowid'))
        Map<String, Object?>.from(row),
    ],
};

String _baselinePath() {
  final root = Directory('../.scratches')..createSync(recursive: true);
  final dir = root.createTempSync('indicator-upgrade-');
  addTearDown(() => dir.deleteSync(recursive: true));
  final path = '${dir.path}/activity_monitor.db';
  final db = sqlite3.open(path);
  try {
    migrateDatabase(db, migrations: const [Migration0001Baseline()]);
    seedStoredTasks(db);
    db.execute('''
      INSERT INTO person_categories VALUES ('person','work');
      INSERT INTO task_weekdays VALUES ('done-id',7);
      INSERT INTO task_subtasks(id,task_id,title,position)
          VALUES ('step','done-id','Review notes',0);
      INSERT INTO task_occurrence_subtasks VALUES ('done-id','done-id','step',1);
      INSERT INTO tags VALUES ('tag','Review','review');
      INSERT INTO task_tags VALUES ('done-id','tag');
      INSERT INTO task_schedule_history
          (task_id,effective_from,effective_until,start_date,cadence,
           recurrence_enabled,weekday_mask)
          VALUES ('done-id','2026-10-01','2026-11-01','2026-10-01','weekly',1,64);
      INSERT INTO local_profile VALUES (1,'profile','Alex','dark','ptBr',X'0102',3);
      UPDATE notification_settings SET enabled = 1;
      INSERT INTO notification_ids VALUES (7,'pending-id');
      INSERT INTO task_activity_logs VALUES
          ('log','done-id','done-id','2026-11-01T11:00:00Z',2,'{}');
      INSERT INTO task_activity_segments VALUES
          ('log',0,'2026-11-01T11:00:00Z','2026-11-01T11:20:00Z');
      INSERT INTO focus_session
          (singleton,task_id,occurrence_id,log_id,phase,interval_number,remaining_ms)
          VALUES (1,'pending-id','pending-id','focus-log','focus',1,1000);
      INSERT INTO goals
          (id,title,measure,cadence,start_date,state,created_at_utc)
          VALUES ('goal','Review time','time','week','2026-11-01','active',
                  '2026-11-01T11:00:00Z');
      INSERT INTO goal_tasks VALUES ('goal','done-id',NULL);
      INSERT INTO goal_targets VALUES ('goal','2026-11-01',1200);
      INSERT INTO goal_breaks VALUES ('break','goal','break','2026-11-02','2026-11-02');
    ''');
  } finally {
    db.close();
  }
  return path;
}

Map<String, List<Map<String, Object?>>> _baselineRows(Database db) => _rows(
  db,
  db
      .select("SELECT name FROM sqlite_master WHERE type = 'table'")
      .map((row) => row['name'] as String),
);

void _insertPanel(Database db, [Map<String, Object?> overrides = const {}]) {
  final row = {
    'id': 'panel',
    'name': 'Panel',
    'period': 'week',
    'position': 0,
    'revision': 0,
    'created_at_utc': '2026-11-01T11:00:00Z',
    ...overrides,
  };
  _insert(db, 'indicator_panels', row);
}

void _insertIndicator(
  Database db, [
  Map<String, Object?> overrides = const {},
]) {
  final row = {
    'id': 'indicator',
    'panel_id': 'panel',
    'position': 0,
    'measure': 'trackedTime',
    'source_kind': 'everything',
    'view': 'number',
    'wide': 0,
    ...overrides,
  };
  _insert(db, 'indicators', row);
}

void _insert(Database db, String table, Map<String, Object?> row) {
  final placeholders = List.filled(row.length, '?').join(',');
  db.execute(
    'INSERT INTO $table (${row.keys.join(',')}) VALUES ($placeholders)',
    row.values.toList(),
  );
}

final _constraintViolation = throwsA(
  isA<SqliteException>().having((e) => e.resultCode, 'result code', 19),
);

void main() {
  test('upgrade preserves indicator rows and retries after rollback', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(
      db,
      migrations: const [
        Migration0001Baseline(),
        Migration0002IndicatorPanels(),
        Migration0003FocusRevision(),
        Migration0004GoalKinds(),
      ],
    );
    _insertPanel(db);
    final combinations = <(String, String)>[
      for (final measure in [
        'completedTasks',
        'trackedTime',
        'sessions',
        'field',
      ])
        for (final view in ['number', 'overTime', 'ranking']) (measure, view),
      for (final view in ['number', 'progress']) ('completionRate', view),
      ('activeDays', 'number'),
      for (final view in ['number', 'progress', 'list']) ('goalsReached', view),
      for (final view in ['number', 'progress']) ('goal', view),
    ];
    for (final (i, (measure, view)) in combinations.indexed) {
      _insertIndicator(db, {
        'id': 'i$i',
        'position': i,
        'measure': measure,
        'view': view,
        'wide': ['overTime', 'ranking', 'list'].contains(view) ? 1 : 0,
        if (measure == 'field') ...{
          'source_kind': 'type',
          'source_id': 'type',
          'field_type_id': 'type',
          'field_id': 'field',
        },
        if (measure == 'goal') ...{'source_kind': 'goal', 'source_id': 'goal'},
      });
    }
    final before = _rows(db, ['indicator_panels', 'indicators']);
    final oldSchema = schemaListing(db);
    final intercepted = InterceptedMigrationDatabase(db, (sql) {
      if (sql == 'PRAGMA user_version = 5') throw StateError('Interrupted');
    });
    expect(() => migrateDatabase(intercepted), throwsStateError);
    expect(_version(db), 4);
    expect(_rows(db, before.keys), before);
    expect(schemaListing(db), oldSchema);
    migrateDatabase(db);
    expect(_version(db), 5);
    expect(_rows(db, before.keys), before);
    expect(
      () => _insertIndicator(db, {'id': 'taken', 'position': 0}),
      _constraintViolation,
    );
    _insertIndicator(db, {
      'id': 'open',
      'position': combinations.length,
      'measure': 'openTasks',
    });
    _insertIndicator(db, {
      'id': 'late',
      'position': combinations.length + 1,
      'measure': 'overdueTasks',
      'source_kind': 'tag',
      'source_id': 'tag',
    });
    final tagMeasures = [
      'completedTasks',
      'completionRate',
      'trackedTime',
      'sessions',
      'activeDays',
      'openTasks',
    ];
    for (final (index, measure) in tagMeasures.indexed) {
      _insertIndicator(db, {
        'id': 'tag-$measure',
        'position': combinations.length + 2 + index,
        'measure': measure,
        'source_kind': 'tag',
        'source_id': 'tag',
      });
    }
    expect(
      () => _insertIndicator(db, {
        'id': 'invalid',
        'position': combinations.length + 2 + tagMeasures.length,
        'measure': 'goalsReached',
        'source_kind': 'tag',
        'source_id': 'tag',
      }),
      _constraintViolation,
    );
    expect(
      () => _insertIndicator(db, {
        'id': 'tag-field',
        'position': combinations.length + 2 + tagMeasures.length,
        'measure': 'field',
        'source_kind': 'tag',
        'source_id': 'tag',
        'field_type_id': 'type',
        'field_id': 'field',
      }),
      _constraintViolation,
    );
    expect(
      () => _insertIndicator(db, {
        'id': 'tag-goal',
        'position': combinations.length + 2 + tagMeasures.length,
        'measure': 'goal',
        'source_kind': 'tag',
        'source_id': 'tag',
      }),
      _constraintViolation,
    );
  });
  test('a fresh install has version 5 and empty indicator tables', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(db);

    expect(_version(db), 5);
    expect(
      _rows(db, ['indicator_panels', 'indicators']).values,
      everyElement(isEmpty),
    );
  });

  test('upgrading a stored baseline preserves every earlier table', () {
    final path = _baselinePath();
    final old = sqlite3.open(path);
    expect(_version(old), 1);
    final before = _baselineRows(old);
    expect(before.values, everyElement(isNotEmpty));
    old.close();

    initializeDatabaseAtPath(path);

    final upgraded = sqlite3.open(path);
    addTearDown(upgraded.close);
    expect(_version(upgraded), 5);
    expect(
      _rows(
        upgraded,
        before.keys.where(
          (table) => table != 'migrations' && table != 'sqlite_sequence',
        ),
      ),
      Map.of(before)
        ..remove('migrations')
        ..remove('sqlite_sequence')
        ..update(
          'focus_session',
          (rows) => [
            for (final row in rows) {...row, 'revision': 0},
          ],
        )
        ..update(
          'goals',
          (rows) => [
            for (final row in rows)
              {
                ...row,
                'direction': 'atLeast',
                'reading': null,
                'source_type_id': null,
                'source_field_id': null,
              },
          ],
        ),
    );
    expect(upgraded.select('SELECT * FROM migrations ORDER BY id'), [
      {'id': 1, 'migration': '0001_baseline', 'batch': 1},
      {'id': 2, 'migration': '0002_indicator_panels', 'batch': 2},
      {'id': 3, 'migration': '0003_focus_revision', 'batch': 2},
      {'id': 4, 'migration': '0004_goal_kinds', 'batch': 2},
      {'id': 5, 'migration': '0005_open_overdue', 'batch': 2},
    ]);
    _insertPanel(upgraded);
    expect(upgraded.select('PRAGMA foreign_key_check'), isEmpty);
  });

  test('a failed second migration rolls back schema, history and data', () {
    final path = _baselinePath();
    final db = sqlite3.open(path);
    addTearDown(db.close);
    final before = _baselineRows(db);
    final schema = schemaListing(db);
    final intercepted = InterceptedMigrationDatabase(db, (sql) {
      if (sql == 'PRAGMA user_version = 2') {
        throw StateError('Interrupted second migration');
      }
    });

    expect(() => migrateDatabase(intercepted), throwsStateError);

    final reopened = sqlite3.open(path);
    addTearDown(reopened.close);
    expect(_version(reopened), 1);
    expect(schemaListing(reopened), schema);
    expect(_baselineRows(reopened), before);
  });

  group('indicator schema', () {
    late Database db;

    setUp(() {
      db = sqlite3.openInMemory();
      addTearDown(db.close);
      migrateDatabase(db);
    });

    for (final (description, columns) in <(String, Map<String, Object?>)>[
      ('null id', {'id': null}),
      ('null name', {'name': null}),
      ('blank name', {'name': '\u2003'}),
      ('overlong name', {'name': 'é' * 61}),
      ('name with NUL', {'name': 'x\u0000y'}),
      ('unknown period', {'period': 'decade'}),
      ('negative position', {'position': -1}),
      ('fractional position', {'position': 1.5}),
      ('negative revision', {'revision': -1}),
      ('fractional revision', {'revision': 1.5}),
      ('absent creation instant', {'created_at_utc': null}),
    ]) {
      test('panels reject $description', () {
        expect(() => _insertPanel(db, columns), _constraintViolation);
      });
    }

    test('panel ids are unique', () {
      _insertPanel(db);
      expect(() => _insertPanel(db), _constraintViolation);
    });

    for (final (description, columns) in <(String, Map<String, Object?>)>[
      ('null id', {'id': null}),
      ('absent panel', {'panel_id': 'missing'}),
      ('null panel', {'panel_id': null}),
      ('negative position', {'position': -1}),
      ('fractional position', {'position': 1.5}),
      ('unknown measure', {'measure': 'missing'}),
      ('unknown source kind', {'source_kind': 'missing'}),
      ('everything with an id', {'source_id': 'unexpected'}),
      ('task without an id', {'source_kind': 'task'}),
      ('field without field id', {'measure': 'field', 'field_type_id': 'type'}),
      ('field without type id', {'measure': 'field', 'field_id': 'field'}),
      ('non-field with type id', {'field_type_id': 'type'}),
      ('non-field with field id', {'field_id': 'field'}),
      ('goal measure without a goal source', {'measure': 'goal'}),
      (
        'goal source for another measure',
        {'source_kind': 'goal', 'source_id': 'goal'},
      ),
      ('unknown view', {'view': 'missing'}),
      ('unknown period', {'period': 'decade'}),
      ('unknown size', {'wide': 2}),
      ('blank custom name', {'name': '\u2003'}),
      ('overlong custom name', {'name': 'é' * 61}),
      ('custom name with NUL', {'name': 'x\u0000y'}),
    ]) {
      test('indicators reject $description', () {
        _insertPanel(db);
        expect(() => _insertIndicator(db, columns), _constraintViolation);
      });
    }

    test('indicator ids are unique across panels', () {
      _insertPanel(db);
      _insertPanel(db, {'id': 'other', 'position': 1});
      _insertIndicator(db);
      expect(
        () => _insertIndicator(db, {'panel_id': 'other'}),
        _constraintViolation,
      );
    });

    test('indicator positions are unique within a panel', () {
      _insertPanel(db);
      _insertIndicator(db);
      expect(() => _insertIndicator(db, {'id': 'other'}), _constraintViolation);
    });

    test('deleting a panel cascades to its indicators', () {
      _insertPanel(db);
      _insertIndicator(db);
      db.execute("DELETE FROM indicator_panels WHERE id = 'panel'");
      expect(db.select('SELECT id FROM indicators'), isEmpty);
    });

    test('deleting a task leaves indicators pointing to its id', () {
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES ('task','Walk','2026-11-01')",
      );
      _insertPanel(db);
      _insertIndicator(db, {'source_kind': 'task', 'source_id': 'task'});
      db.execute("DELETE FROM tasks WHERE id = 'task'");
      expect(
        db.select('SELECT source_id FROM indicators').single['source_id'],
        'task',
      );
    });
  });
}
