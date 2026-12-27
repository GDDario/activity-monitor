import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/quick_add_task.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/local_date.dart';

import '../helpers/fake_task_repository.dart';

void main() {
  late FakeTaskRepository repository;
  late QuickAddTask add;
  final date = LocalDate(2026, 11, 17);

  setUp(() {
    repository = FakeTaskRepository();
    var ids = 0;
    String newId() => 'id-${++ids}';
    add = QuickAddTask(
      SaveTask(repository, newId: newId, clock: () => DateTime(2026, 11, 17)),
      newId: newId,
    );
  });

  test('saves a one-time personal task for the date without a time', () async {
    final result = await add.execute('  Water the plants ', date);

    final occurrence = repository.occurrences[result.value]!;
    final task = repository.tasks[occurrence.taskId]!;
    expect(repository.tasks, hasLength(1));
    expect(task.title.value, 'Water the plants');
    expect(task.schedule.cadence, TaskCadence.oneTime);
    expect(task.schedule.recurrenceEnabled, isFalse);
    expect(task.participants, isEmpty);
    expect(task.priority, TaskPriority.low);
    expect(occurrence.effectiveDate, date);
    expect(occurrence.timeWindow, isNull);
  });

  test('rejects a blank title without saving', () async {
    final result = await add.execute('   ', date);

    expect(result.failure!.code, TaskFailureCode.validation);
    expect(repository.saves, 0);
  });

  test('reports a storage failure unchanged', () async {
    repository.failNext = TaskFailure(TaskFailureCode.storageUnavailable);

    final result = await add.execute('Read', date);

    expect(result.failure!.code, TaskFailureCode.storageUnavailable);
    expect(repository.tasks, isEmpty);
  });
}
