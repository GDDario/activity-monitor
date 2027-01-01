import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

export 'package:app/domain/models/task_occurrence.dart' show OccurrenceSlot;

abstract class TaskRepository {
  /// Every slot whose scheduled or effective date is in [range].
  Future<TaskResult<List<OccurrenceSlot>>> loadOccurrenceSlots(
    LocalDateRange range, {
    Set<TaskId>? taskIds,
  });
  Stream<TaskChange> get changes;
  Future<TaskResult<TaskAggregate>> loadTask(
    TaskId taskId,
    OccurrenceId occurrenceId,
  );
  Future<TaskResult<List<TaskAggregate>>> loadRange(LocalDateRange range);
  Future<TaskResult<List<TaskScheduleSnapshot>>> loadScheduleSnapshot(
    LocalDateRange range, {
    Set<TaskId>? taskIds,
  });
  Future<TaskResult<List<TaskOccurrence>>> loadFutureOccurrences(
    TaskId taskId,
    LocalDate after,
  );
  Future<TaskResult<List<TaskStreakHistory>>> loadStreakHistory(
    Set<TaskId> taskIds,
    LocalDate throughDate,
  );

  /// The completed, non-deleted occurrences of [taskIds] whose effective date
  /// is in [range], ordered by that date.
  Future<TaskResult<List<CompletedOccurrence>>> loadCompletedOccurrences(
    Set<TaskId> taskIds,
    LocalDateRange range,
  );
  Future<TaskResult<TaskSaveResult>> saveTask(PreparedTaskSave change);
  Future<TaskResult<bool>> ensureOccurrences(
    List<TaskOccurrence> candidates,
    Map<TaskId, int> expectedTaskRevisions,
  );
  Future<TaskResult<TaskMutationReceipt>> applyOccurrenceChange(
    PreparedOccurrenceChange change,
  );
  Future<TaskResult<TaskMutationReceipt>> restoreOccurrence(
    TaskUndoSnapshot snapshot,
  );
  Future<void> dispose();
}
