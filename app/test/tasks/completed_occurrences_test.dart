import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

void main() {
  final week = LocalDateRange(LocalDate(2027, 1, 10), LocalDate(2027, 1, 16));
  late String path;
  late LocalTaskRepository repository;
  setUp(() async {
    final directory = await Directory('../.scratches').createTemp('completed-');
    addTearDown(() => directory.delete(recursive: true));
    path = '${directory.path}/tasks.sqlite';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    for (final id in ['study', 'reading', 'other']) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES (?,'Task','2027-01-01')",
        [id],
      );
    }
    var next = 0;
    void occurrence(
      String task,
      String scheduled,
      String effective, {
      bool completed = true,
      bool deleted = false,
    }) => db.execute(
      'INSERT INTO task_occurrences(id,task_id,scheduled_date,effective_date,completed,deleted_at_utc) VALUES (?,?,?,?,?,?)',
      [
        'occurrence-${next++}',
        task,
        scheduled,
        effective,
        completed ? 1 : 0,
        deleted ? '2027-01-20T12:00:00.000Z' : null,
      ],
    );
    occurrence('study', '2027-01-09', '2027-01-09');
    occurrence('study', '2027-01-10', '2027-01-10');
    occurrence('study', '2027-01-16', '2027-01-16');
    occurrence('study', '2027-01-17', '2027-01-17');
    // Moved into the range, and moved out of it: the effective date counts.
    occurrence('study', '2027-01-02', '2027-01-12');
    occurrence('study', '2027-01-13', '2027-01-22');
    occurrence('study', '2027-01-14', '2027-01-14', completed: false);
    occurrence('study', '2027-01-15', '2027-01-15', deleted: true);
    occurrence('reading', '2027-01-12', '2027-01-12');
    occurrence('other', '2027-01-12', '2027-01-12');
    db.close();
    repository = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(repository.dispose);
  });

  Future<List<(String, String)>> load(Set<String> tasks) async {
    final result = await repository.loadCompletedOccurrences({
      for (final id in tasks) TaskId(id),
    }, week);
    return [
      for (final o in result.value!) (o.taskId.value, '${o.effectiveDate}'),
    ];
  }

  test(
    'returns completed occurrences of the tasks effective in range',
    () async {
      expect(await load({'study', 'reading'}), [
        ('study', '2027-01-10'),
        ('reading', '2027-01-12'),
        ('study', '2027-01-12'),
        ('study', '2027-01-16'),
      ]);
    },
  );

  test('no tasks have no occurrences', () async {
    expect(await load(const {}), isEmpty);
  });

  test('a corrupt stored date is unavailable storage', () async {
    final db = sqlite3.open(path);
    db.execute('PRAGMA ignore_check_constraints=ON');
    db.execute(
      "UPDATE task_occurrences SET effective_date='2027-01-12x' WHERE task_id='reading'",
    );
    db.close();

    final result = await repository.loadCompletedOccurrences({
      TaskId('reading'),
    }, week);

    expect(result.failure!.code, TaskFailureCode.storageUnavailable);
  });
}
