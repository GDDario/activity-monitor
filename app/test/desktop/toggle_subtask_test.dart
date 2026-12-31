import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/use_cases/toggle_subtask.dart';

import '../helpers/task_action_fixture.dart';

void main() {
  late TaskActionFixture fixture;
  late ToggleSubtask toggle;

  setUp(() {
    fixture = TaskActionFixture();
    toggle = ToggleSubtask(
      SaveTask(
        fixture.repository,
        newId: () => 'new',
        clock: () => DateTime(2026, 12, 31),
      ),
    );
  });

  test('saves the subtask of that occurrence only', () async {
    final value = fixture.repository.aggregate(fixture.occurrence);

    final result = await toggle.execute(value, fixture.subtaskId, false);

    expect(result.isSuccess, isTrue);
    expect(fixture.occurrence.subtaskStates[fixture.subtaskId], isFalse);
    expect(fixture.occurrence.revision, 5);
  });

  test('refuses a stale revision', () async {
    final value = fixture.repository.aggregate(fixture.occurrence);
    await toggle.execute(value, fixture.subtaskId, false);

    final result = await toggle.execute(value, fixture.subtaskId, true);

    expect(result.failure!.code, TaskFailureCode.staleRevision);
    expect(fixture.occurrence.subtaskStates[fixture.subtaskId], isFalse);
  });
}
