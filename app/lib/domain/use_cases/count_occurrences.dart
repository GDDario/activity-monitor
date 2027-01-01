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
  _visitOccurrences(taskIds, slots, schedules, range, include, (_, done) {
    planned++;
    if (done) completed++;
  });
  return (planned: planned, completed: completed);
}

/// The same counts for each day of [range] that has something planned.
Map<LocalDate, OccurrenceCounts> countOccurrencesByDay({
  required Set<String> taskIds,
  required List<OccurrenceSlot> slots,
  required List<TaskScheduleSnapshot> schedules,
  required LocalDateRange range,
}) {
  final days = <LocalDate, OccurrenceCounts>{};
  _visitOccurrences(taskIds, slots, schedules, range, null, (date, done) {
    final (:planned, :completed) = days[date] ?? (planned: 0, completed: 0);
    days[date] = (
      planned: planned + 1,
      completed: done ? completed + 1 : completed,
    );
  });
  return days;
}

/// Calls [visit] once for each planned occurrence.
void _visitOccurrences(
  Set<String> taskIds,
  List<OccurrenceSlot> slots,
  List<TaskScheduleSnapshot> schedules,
  LocalDateRange range,
  bool Function(LocalDate)? include,
  void Function(LocalDate date, bool completed) visit,
) {
  final scheduledByTask = <String, Set<LocalDate>>{};
  bool counts(LocalDate date) =>
      range.contains(date) && (include?.call(date) ?? true);
  for (final slot in slots) {
    final taskId = slot.taskId.value;
    if (!taskIds.contains(taskId)) continue;
    (scheduledByTask[taskId] ??= {}).add(slot.scheduledDate);
    if (slot.deleted || !counts(slot.effectiveDate)) continue;
    visit(slot.effectiveDate, slot.completed);
  }
  for (final snapshot in schedules) {
    if (!taskIds.contains(snapshot.task.id.value)) continue;
    for (final (date, _) in expandTaskSchedule(
      snapshot,
      range,
      excludedSlots: scheduledByTask[snapshot.task.id.value] ?? const {},
    )) {
      if (counts(date)) visit(date, false);
    }
  }
}
