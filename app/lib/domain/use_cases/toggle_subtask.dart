import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/subtask_id.dart';

/// Checks or unchecks one subtask of an occurrence, refusing a stale one.
class ToggleSubtask {
  const ToggleSubtask(this.save);
  final SaveTask save;

  Future<TaskResult<TaskSaveResult>> execute(
    TaskAggregate aggregate,
    SubtaskId id,
    bool completed,
  ) {
    final draft = TaskDraft.fromAggregate(aggregate);
    return save.execute(
      draft.copyWith(
        subtasks: [
          for (final s in draft.subtasks)
            s.id == id ? s.copyWith(completed: completed) : s,
        ],
      ),
    );
  }
}
