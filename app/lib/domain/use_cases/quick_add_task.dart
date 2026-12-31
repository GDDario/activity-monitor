import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';

/// Creates a task from a title alone, with the defaults of an untouched new
/// task (REQ-DSK-011).
class QuickAddTask {
  const QuickAddTask(this.save, {required this.newId});
  final SaveTask save;
  final String Function() newId;

  Future<TaskResult<OccurrenceId>> execute(String title, LocalDate date) async {
    final result = await save.execute(
      TaskDraft.newTask(date: date, newId: newId).copyWith(title: title),
    );
    return result.isSuccess
        ? TaskSuccess(result.value!.aggregate.occurrence.id)
        : TaskError(result.failure!);
  }
}
