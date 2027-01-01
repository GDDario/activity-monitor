import 'package:app/domain/models/task.dart';
import 'package:app/domain/use_cases/ensure_task_occurrences.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

typedef OccurrenceCounts = ({int planned, int completed});

OccurrenceCounts countOccurrences({
  required Set<String> taskIds,
  required List<OccurrenceSlot> slots,
  required List<TaskScheduleSnapshot> schedules,
  required LocalDateRange range,
  bool Function(LocalDate)? include,
}) {
  var planned = 0, completed = 0;
  final scheduledByTask = <String, Set<LocalDate>>{};
  bool counts(LocalDate date) =>
      range.contains(date) && (include?.call(date) ?? true);
  for (final slot in slots) {
    final taskId = slot.taskId.value;
    if (!taskIds.contains(taskId)) continue;
    (scheduledByTask[taskId] ??= {}).add(slot.scheduledDate);
    if (slot.deleted || !counts(slot.effectiveDate)) continue;
    planned++;
    if (slot.completed) completed++;
  }
  for (final snapshot in schedules) {
    if (!taskIds.contains(snapshot.task.id.value)) continue;
    for (final (date, _) in expandTaskSchedule(
      snapshot,
      range,
      excludedSlots: scheduledByTask[snapshot.task.id.value] ?? const {},
    )) {
      if (counts(date)) planned++;
    }
  }
  return (planned: planned, completed: completed);
}
