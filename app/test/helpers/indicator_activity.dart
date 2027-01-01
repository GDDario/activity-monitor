import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';

import 'fake_goal_sources.dart';

/// Tracking with the details of its tasks, as task details read them.
class ActivityLogs extends FakeLogs {
  ActivityLogs() {
    taskTypes.addAll(builtinTaskTypes());
  }

  @override
  Future<TrackingDetail> loadDetail(String id) async => TrackingDetail(
    id: id,
    title: titles[id] ?? id,
    revision: 0,
    setup: setups[id]!,
    logs: [
      for (final log in logs)
        if (log.taskId == id) log,
    ],
  );

  /// Adds a study task, with its saved occurrences on [days] of November 2026.
  void addTask(
    FakeCompletions tasks,
    String id, {
    String? title,
    List<int> days = const [],
    Set<int> completed = const {},
  }) {
    titles[id] = title ?? id;
    setups[id] = TrackingSetup(type: studyType());
    tasks.tasks[TaskId(id)] = Task(
      id: TaskId(id),
      title: TaskTitle(title ?? id),
      schedule: TaskSchedule(
        cadence: TaskCadence.oneTime,
        recurrenceEnabled: false,
        startDate: LocalDate(2026, 11, 1),
      ),
    );
    for (final day in days) {
      final date = LocalDate(2026, 11, day);
      final occurrence = OccurrenceId('$id-$day');
      tasks.occurrences[occurrence] = TaskOccurrence(
        id: occurrence,
        taskId: TaskId(id),
        scheduledDate: date,
        effectiveDate: date,
        completed: completed.contains(day),
      );
    }
  }
}
