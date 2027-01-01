import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';

import 'helpers/task_migration_fixture.dart';

Map<String, Object?> _snapshot(Database db) => {
  'version': db.select('PRAGMA user_version').single.values.single,
  'schema': db
      .select('SELECT * FROM sqlite_master ORDER BY name')
      .map((r) => Map<String, Object?>.from(r))
      .toList(),
  'rows': {
    for (final table in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    ))
      table['name'] as String: db
          .select('SELECT * FROM "${table['name']}" ORDER BY rowid')
          .map((r) => Map<String, Object?>.from(r))
          .toList(),
  },
};

void main() {
  test('minimal task rows keep identity, bytes, completion, links and unknown times', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    createStoredTaskFixture(db);
    final tasks = db.select('SELECT * FROM tasks ORDER BY id');
    expect(tasks, hasLength(2));
    expect(tasks.last['id'], 'pending-id');
    expect(tasks.last['title'], '  Example: Café 🧘  ');
    expect(tasks.last['cadence'], 'daily');
    expect(tasks.last['start_date'], '2024-02-29');
    expect(tasks.first['title'], 'Weekly review');
    expect(tasks.first['cadence'], 'weekly');
    for (final task in tasks) {
      expect(task['recurrence_enabled'], 0);
      expect(task['priority'], 'low');
      expect(task['revision'], 0);
      expect(task['streak_enabled'], 0);
      for (final column in [
        'notes',
        'rule_effective_date',
        'start_minute',
        'end_minute',
        'reminder_minutes_before',
        'day_period',
        'created_at_utc',
        'updated_at_utc',
      ]) {
        expect(task[column], isNull, reason: column);
      }
    }
    final occurrences = db.select('SELECT * FROM task_occurrences ORDER BY id');
    expect(occurrences, hasLength(2));
    expect(occurrences.first['completed'], 1);
    expect(occurrences.last['completed'], 0);
    for (final occurrence in occurrences) {
      expect(occurrence['task_id'], occurrence['id']);
      expect(occurrence['scheduled_date'], occurrence['effective_date']);
      expect(occurrence['completed_at_utc'], isNull);
      expect(occurrence['deleted_at_utc'], isNull);
      expect(occurrence['start_minute'], isNull);
      expect(occurrence['end_minute'], isNull);
      expect(occurrence['reminder_minutes_before'], isNull);
      expect(occurrence['is_schedule_exception'], 0);
      expect(occurrence['revision'], 0);
    }
    expect(occurrences.first['scheduled_date'], '2026-11-01');
    expect(occurrences.last['scheduled_date'], '2024-02-29');
    expect(
      db
          .select('SELECT * FROM task_participants ORDER BY task_id')
          .map((r) => r.values.toList()),
      [
        ['done-id', 'person'],
        ['pending-id', 'person'],
      ],
    );
    expect(
      db.select('SELECT * FROM calendar_participants').single.values.toList(),
      ['person', '  Alex 👩🏽‍💻  ', null, 0],
    );
    for (final table in [
      'task_weekdays',
      'task_subtasks',
      'task_occurrence_subtasks',
      'task_tags',
      'tags',
      'task_schedule_history',
    ]) {
      expect(db.select('SELECT * FROM $table'), isEmpty);
    }
    expect(
      db.select(
        "SELECT name FROM sqlite_master WHERE name IN ('calendar_entries', 'calendar_entry_participants')",
      ),
      isEmpty,
    );
    expect(db.select('SELECT * FROM unrelated').single['value'], 'keep');
    expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    expect(db.select('PRAGMA user_version').single.values.single, 5);
    expect(
      db
          .select('SELECT migration FROM migrations ORDER BY id')
          .map((r) => r['migration']),
      [
        '0001_baseline',
        '0002_indicator_panels',
        '0003_focus_revision',
        '0004_goal_kinds',
        '0005_open_overdue',
      ],
    );
    final stored = _snapshot(db);
    migrateDatabase(db);
    expect(_snapshot(db), stored);
  });

  for (final stage in [
    'CREATE TABLE migrations',
    'CREATE TABLE tasks',
    'INSERT INTO task_types',
    'CREATE TABLE focus_session',
    'INSERT INTO migrations',
    'PRAGMA user_version = 1',
  ]) {
    test(
      'failure after $stage rolls back schema, records, history and version',
      () {
        final db = sqlite3.openInMemory();
        addTearDown(db.close);
        final original = _snapshot(db);
        var injected = false;
        final intercepted = InterceptedMigrationDatabase(db, (sql) {
          if (sql.startsWith(stage)) {
            injected = true;
            throw StateError('Injected SQLite migration stage failure');
          }
        });
        expect(() => migrateDatabase(intercepted), throwsStateError);
        expect(injected, isTrue);
        expect(_snapshot(db), original);
        migrateDatabase(db);
        expect(db.select('SELECT * FROM migrations'), hasLength(5));
      },
    );
  }

  for (final invalid in [List.filled(201, 'a').join(), '\u2003', 'a\u0000b']) {
    test(
      'invalid titles are rejected without trimming or dropping records $invalid',
      () {
        final db = sqlite3.openInMemory();
        addTearDown(db.close);
        createStoredTaskFixture(db);
        final original = _snapshot(db);
        expect(
          () => db.execute('UPDATE tasks SET title = ? WHERE id = ?', [
            invalid,
            'pending-id',
          ]),
          throwsA(isA<SqliteException>()),
        );
        expect(_snapshot(db), original);
      },
    );
  }

  test('malformed start dates are rejected without dropping records', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    createStoredTaskFixture(db);
    final original = _snapshot(db);
    expect(
      () => db.execute(
        "UPDATE tasks SET start_date = '2026-xx-07' WHERE id = 'pending-id'",
      ),
      throwsA(isA<SqliteException>()),
    );
    expect(_snapshot(db), original);
  });

  test('a file-backed database is unchanged after reopening', () {
    final directory = Directory('../.scratches/task-migration-test');
    directory.createSync(recursive: true);
    final file = File(
      '${directory.path}/reopen-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
    var db = sqlite3.open(file.path);
    createStoredTaskFixture(db);
    final expected = _snapshot(db);
    db.close();
    db = sqlite3.open(file.path);
    addTearDown(db.close);
    migrateDatabase(db);
    expect(_snapshot(db), expected);
  });
}
