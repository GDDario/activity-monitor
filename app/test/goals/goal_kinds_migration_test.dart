import 'dart:convert';
import 'dart:io';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/migrations/migration_0001_baseline.dart';
import 'package:app/data/services/database/migrations/migration_0002_indicator_panels.dart';
import 'package:app/data/services/database/migrations/migration_0003_focus_revision.dart';
import 'package:app/data/services/goal_database.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers/task_migration_fixture.dart';

const _tables = ['goals', 'goal_tasks', 'goal_targets', 'goal_breaks'];

Map<String, List<Map<String, Object?>>> _rows(
  Database db, {
  bool upgraded = false,
}) => {
  for (final table in _tables)
    table: [
      for (final row in db.select('SELECT * FROM $table ORDER BY rowid'))
        Map<String, Object?>.from(row)..removeWhere(
          (key, _) =>
              upgraded &&
              table == 'goals' &&
              [
                'direction',
                'reading',
                'source_type_id',
                'source_field_id',
              ].contains(key),
        ),
    ],
};

void main() {
  test('old measures retain their results after upgrade', () async {
    final directory = await Directory('../.scratches')
        .createTemp('goal-upgrade-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/goals.db';
    final db = sqlite3.open(path);
    migrateDatabase(
      db,
      migrations: const [
        Migration0001Baseline(),
        Migration0002IndicatorPanels(),
        Migration0003FocusRevision(),
      ],
    );
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('task','Task','2027-01-03')",
    );
    for (final kind in [
      'time',
      'sessions',
      'activeDays',
      'occurrences',
      'metric',
      'archived',
    ]) {
      final measure = kind == 'archived' ? 'sessions' : kind;
      db.execute(
        "INSERT INTO goals(id,title,measure,unit,cadence,start_date,state,archived_on,created_at_utc) VALUES (?,?,?,?,'week','2027-01-03',?,?,?)",
        [
          kind,
          kind,
          measure,
          kind == 'metric' ? 'words' : null,
          kind == 'archived' ? 'archived' : 'active',
          kind == 'archived' ? '2027-01-06' : null,
          '2027-01-03',
        ],
      );
      db.execute('INSERT INTO goal_tasks VALUES (?,?,?)', [
        kind,
        'task',
        kind == 'metric' ? 'words' : null,
      ]);
      db.execute("INSERT INTO goal_targets VALUES (?,'2027-01-03',1.0)", [
        kind,
      ]);
    }
    final type = TaskType(
      id: 'study',
      name: 'Study',
      icon: 'task',
      fields: [
        TrackingField(
          id: 'duration',
          label: 'Duration',
          kind: FieldKind.duration,
          scope: FieldScope.log,
          unit: 'seconds',
        ),
        TrackingField(
          id: 'words',
          label: 'Words',
          kind: FieldKind.number,
          scope: FieldScope.log,
          unit: 'words',
        ),
      ],
    );
    final log = ActivityLog(
      id: 'log',
      taskId: 'task',
      recordedAt: DateTime(2027, 1, 4, 12),
      type: type,
      values: {'duration': 60, 'words': 3},
    );
    db.execute('INSERT INTO task_activity_logs VALUES (?,?,?,?,?,?)', [
      'log',
      'task',
      null,
      '2027-01-04T12:00:00Z',
      0,
      jsonEncode(encodeActivityLog(log)),
    ]);
    db.execute(
      "INSERT INTO task_occurrences(id,task_id,scheduled_date,effective_date,completed) VALUES ('occurrence','task','2027-01-04','2027-01-04',1)",
    );
    migrateDatabase(db);
    final loadedLog = decodeActivityLog(
      jsonDecode(
        db
                .select("SELECT payload FROM task_activity_logs WHERE id='log'")
                .single['payload']
            as String,
      ),
    );
    final occurrence = db
        .select(
          "SELECT task_id,effective_date FROM task_occurrences WHERE id='occurrence'",
        )
        .single;
    db.close();
    final repository = GoalRepository(
      GoalDatabase(path),
      newId: () => 'id',
      clock: DateTime.now,
    );
    addTearDown(repository.dispose);
    final activity = GoalActivity(
      logs: [loadedLog],
      setups: {TaskId('task'): TrackingSetup(type: type)},
      occurrences: [
        (
          taskId: TaskId(occurrence['task_id'] as String),
          effectiveDate: LocalDate.parse(
            occurrence['effective_date'] as String,
          ),
        ),
      ],
    );
    final goals = await repository.loadGoals(includeArchived: true);
    final actual = {
      for (final goal in goals)
        goal.id.value: goalProgress(
          goal,
          activity,
          LocalDate(2027, 1, 5),
        ).current!.actual,
    };
    expect(actual, {
      'time': 60,
      'sessions': 1,
      'activeDays': 1,
      'occurrences': 1,
      'metric': 3,
      'archived': 1,
    });
  });
  test('a failure during the upgrade rolls everything back', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    const old = [
      Migration0001Baseline(),
      Migration0002IndicatorPanels(),
      Migration0003FocusRevision(),
    ];
    migrateDatabase(db, migrations: old);
    db.execute(
      "INSERT INTO goals(id,title,measure,cadence,start_date,state,created_at_utc) VALUES ('g','Goal','time','week','2027-01-01','active','2027-01-01')",
    );
    db.execute(
      "INSERT INTO goals(id,title,measure,cadence,start_date,state,archived_on,created_at_utc) VALUES ('archived','Archived','sessions','week','2027-01-01','archived','2027-01-09','2027-01-02')",
    );
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('a','A','2027-01-01')",
    );
    db.execute("INSERT INTO goal_tasks VALUES ('g','a',NULL)");
    db.execute("INSERT INTO goal_targets VALUES ('g','2027-01-01',1.0)");
    db.execute(
      "INSERT INTO goal_breaks VALUES ('b','g','break','2027-01-02','2027-01-03')",
    );
    final before = _rows(db);
    var injected = false;
    final failing = InterceptedMigrationDatabase(db, (sql) {
      if (sql.startsWith('INSERT INTO goal_targets(rowid,')) {
        injected = true;
        throw StateError('injected failure');
      }
    });
    expect(() => migrateDatabase(failing), throwsStateError);
    expect(injected, isTrue);
    expect(db.select('PRAGMA user_version').single.values.single, 3);
    expect(_rows(db), before);
    migrateDatabase(db);
    expect(_rows(db, upgraded: true), before);
  });
  test('upgrade preserves goal rows and cascading children', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(
      db,
      migrations: const [
        Migration0001Baseline(),
        Migration0002IndicatorPanels(),
        Migration0003FocusRevision(),
      ],
    );
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('a','A','2027-01-01'),('b','B','2027-01-01')",
    );
    db.execute(
      "INSERT INTO goals(id,title,measure,cadence,start_date,state,created_at_utc) VALUES ('g','Goal','time','week','2027-01-01','active','2027-01-01')",
    );
    db.execute(
      "INSERT INTO goal_tasks(goal_id,task_id) VALUES ('g','b'),('g','a')",
    );
    db.execute(
      "INSERT INTO goal_targets VALUES ('g','2027-01-01',1.0),('g','2027-01-08',2.0)",
    );
    db.execute(
      "INSERT INTO goal_breaks VALUES ('break','g','break','2027-01-01','2027-01-02'),('pause','g','pause','2027-01-03',NULL)",
    );
    final before = {
      for (final table in [
        'goals',
        'goal_tasks',
        'goal_targets',
        'goal_breaks',
      ])
        table: [
          for (final row in db.select('SELECT * FROM $table ORDER BY rowid'))
            Map<String, Object?>.from(row),
        ],
    };
    final schema = {
      for (final table in _tables.skip(1))
        table: db.select(
          "SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
          [table],
        ).single['sql'],
    };
    migrateDatabase(db);
    for (final table in _tables.skip(1)) {
      expect(
        db.select(
          "SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
          [table],
        ).single['sql'],
        schema[table],
      );
    }
    for (final table in [
      'goals',
      'goal_tasks',
      'goal_targets',
      'goal_breaks',
    ]) {
      final rows = [
        for (final row in db.select('SELECT * FROM $table ORDER BY rowid'))
          Map<String, Object?>.from(row),
      ];
      if (table == 'goals') {
        for (final row in rows) {
          expect(row.remove('direction'), 'atLeast');
          expect(row.remove('reading'), isNull);
          expect(row.remove('source_type_id'), isNull);
          expect(row.remove('source_field_id'), isNull);
        }
      }
      expect(rows, before[table]);
    }
    expect(
      db
          .select('SELECT task_id FROM goal_tasks ORDER BY rowid')
          .map((r) => r['task_id']),
      ['b', 'a'],
    );
    expect(db.select('SELECT * FROM goal_targets'), hasLength(2));
    expect(db.select('SELECT * FROM goal_breaks'), hasLength(2));
    expect(
      db.select(
        "SELECT name FROM sqlite_master WHERE type='index' AND name IN ('goal_tasks_by_task','goal_breaks_open_pause')",
      ),
      hasLength(2),
    );
    db.execute("DELETE FROM goals WHERE id='g'");
    for (final table in ['goal_tasks', 'goal_targets', 'goal_breaks']) {
      expect(db.select('SELECT * FROM $table'), isEmpty);
    }
  });
}
