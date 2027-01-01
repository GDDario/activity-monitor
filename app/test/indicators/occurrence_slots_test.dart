import 'dart:io';

import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/task_database_operations.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('slot and schedule reads restrict results to requested tasks', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(db);
    db.execute(
      "INSERT INTO tasks (id, title, start_date, recurrence_enabled, cadence) VALUES ('a', 'A', '2024-01-01', 1, 'daily'), ('b', 'B', '2024-01-01', 1, 'daily')",
    );
    db.execute(
      "INSERT INTO task_occurrences (id, task_id, scheduled_date, effective_date) VALUES ('a1', 'a', '2024-01-02', '2024-01-02'), ('b1', 'b', '2024-01-02', '2024-01-02')",
    );
    expect(
      readOccurrenceSlots(
        db,
        '2024-01-01',
        '2024-01-31',
        taskIds: ['a'],
      ).map((r) => r['id']),
      ['a1'],
    );
    expect(
      readOccurrenceSlots(db, '2024-01-01', '2024-01-31', taskIds: []),
      isEmpty,
    );
    expect(
      readTaskSchedules(
        db,
        '2024-01-01',
        '2024-01-31',
        taskIds: ['a'],
      ).map((r) => (r['task'] as Map)['id']),
      ['a'],
    );
    expect(
      readTaskSchedules(db, '2024-01-01', '2024-01-31', taskIds: []),
      isEmpty,
    );
  });
  test(
    'reads deleted and moved slots by either scheduled or effective date',
    () {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks (id, title, start_date) VALUES ('t', 'Task', '2024-01-01')",
      );
      db.execute(
        "INSERT INTO task_occurrences (id, task_id, scheduled_date, effective_date, deleted_at_utc) VALUES ('out', 't', '2024-01-02', '2024-02-02', NULL), ('in', 't', '2024-02-03', '2024-01-03', NULL), ('deleted', 't', '2024-01-04', '2024-01-04', '2024-01-04T12:00:00Z'), ('outside', 't', '2024-02-05', '2024-02-05', NULL)",
      );
      final rows = readOccurrenceSlots(db, '2024-01-01', '2024-01-31');
      expect(rows.map((row) => row['id']).toSet(), {'out', 'in', 'deleted'});
    },
  );

  test('hydrates both inclusive boundaries and preserves slot flags', () async {
    final directory = Directory('../.scratches')..createSync();
    final fixture = directory.createTempSync('occurrence-slots-');
    final path = '${fixture.path}/tasks.sqlite';
    addTearDown(() => fixture.deleteSync(recursive: true));
    final db = sqlite3.open(path);
    try {
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks (id, title, start_date) VALUES ('t', 'Task', '2024-01-01')",
      );
      db.execute('''
        INSERT INTO task_occurrences
          (id, task_id, scheduled_date, effective_date, completed, deleted_at_utc)
        VALUES ('start', 't', '2024-01-01', '2024-02-02', 1, NULL),
               ('end', 't', '2023-12-31', '2024-01-31', 0, '2024-01-31T12:00:00Z')
      ''');
    } finally {
      db.close();
    }
    final repo = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(repo.dispose);
    final start = LocalDate(2024, 1, 1);
    final end = LocalDate(2024, 1, 31);
    final result = await repo.loadOccurrenceSlots(LocalDateRange(start, end));
    expect(
      result.value,
      unorderedEquals([
        (
          taskId: TaskId('t'),
          scheduledDate: start,
          effectiveDate: LocalDate(2024, 2, 2),
          completed: true,
          deleted: false,
        ),
        (
          taskId: TaskId('t'),
          scheduledDate: LocalDate(2023, 12, 31),
          effectiveDate: end,
          completed: false,
          deleted: true,
        ),
      ]),
    );
  });
}
