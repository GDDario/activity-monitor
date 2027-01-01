import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/count_occurrences.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// A completed, non-deleted occurrence, on the date it counts for.
typedef CompletedOccurrence = ({TaskId taskId, LocalDate effectiveDate});

/// The recorded activity a goal is measured from. It may include tasks and
/// dates the goal does not count.
class GoalActivity {
  const GoalActivity({
    this.logs = const [],
    this.setups = const {},
    this.occurrences = const [],
    this.slots = const [],
    this.schedules = const [],
  });
  final List<ActivityLog> logs;

  /// Current tracking setups by task, needed by numeric metric goals, whose
  /// [logs] must then be each task's full history, and to notice tasks that no
  /// longer record a goal's measure.
  final Map<TaskId, TrackingSetup> setups;
  final List<CompletedOccurrence> occurrences;
  final List<OccurrenceSlot> slots;
  final List<TaskScheduleSnapshot> schedules;
}

/// What [goal] counts within [period] (REQ-GOL-028 to REQ-GOL-033), in seconds
/// for time goals.
///
/// Only linked tasks count, and only on dates inside the goal's span and outside
/// its breaks and pauses (REQ-GOL-027).
double? measureGoal(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  StartOfDay startOfDay = deviceStartOfDay,
}) {
  if (goal.measure.kind == GoalMeasureKind.completionRate) {
    final counts = goalOccurrenceCounts(goal, activity, period);
    return counts.planned == 0 ? null : counts.completed / counts.planned * 100;
  }
  if (goal.measure.kind == GoalMeasureKind.level ||
      goal.measure.kind == GoalMeasureKind.finishedTasks) {
    return null;
  }
  if (goal.sourceTypeId != null) return null;
  return sumContributions(
    goal.measure.kind,
    goalContributions(goal, activity, period, startOfDay: startOfDay).values,
  );
}

/// The total of the values of [goalContributions].
double sumContributions(GoalMeasureKind kind, Iterable<double> values) {
  final sum = values.fold(0.0, (sum, value) => sum + value);
  if (kind != GoalMeasureKind.time) return sum;
  // Portions scaled over several dates can add up to a hair less than the
  // durations, which would leave a reached target unmet.
  const perSecond = Duration.microsecondsPerSecond;
  return (sum * perSecond).round() / perSecond;
}

/// The parts of what [measureGoal] adds up, each under a key naming the
/// recorded activity it comes from. Goals of one measure and unit that count the
/// same activity from the same [activity] use the same key, so merging their
/// maps counts it once (REQ-GOL-039).
Map<Object, double> goalContributions(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  StartOfDay startOfDay = deviceStartOfDay,
}) {
  final tasks = {for (final link in goal.tasks) link.taskId.value};
  final logs = activity.logs.where((log) => tasks.contains(log.taskId));
  bool counts(LocalDate date) => period.contains(date) && _inSpan(goal, date);
  bool startCounts(DateTime instant) =>
      counts(localDateOf(instant, startOfDay));

  switch (goal.measure.kind) {
    case GoalMeasureKind.completionRate ||
        GoalMeasureKind.level ||
        GoalMeasureKind.finishedTasks:
      return {};
    case GoalMeasureKind.time:
      return {
        for (final log in logs)
          for (final portion in allocateLogTime(
            log,
            startOfDay: startOfDay,
          ).entries)
            if (counts(portion.key)) (log.id, portion.key): portion.value,
      };
    case GoalMeasureKind.sessions:
      return {
        for (final log in logs)
          if (startCounts(log.recordedAt)) log.id: 1,
      };
    case GoalMeasureKind.activeDays:
      return {
        for (final log in logs)
          for (final date in logActivityDates(log, startOfDay))
            if (counts(date)) date: 1,
      };
    case GoalMeasureKind.occurrences:
      // Equal entries are still separate completions, told apart by position.
      return {
        for (final (i, o) in activity.occurrences.indexed)
          if (tasks.contains(o.taskId.value) && counts(o.effectiveDate)) i: 1,
      };
    case GoalMeasureKind.metric:
      return {
        for (final link in goal.tasks)
          // The whole history is derived before filtering, because values such
          // as pages read depend on earlier logs.
          for (final (i, point)
              in (linkedMetric(link, activity)?.points ?? const <MetricPoint>[])
                  .indexed)
            if (startCounts(point.at))
              (link.taskId, link.metricId, i): point.value,
      };
  }
}

/// The metric chosen by [link], derived from the task's logs in [activity];
/// null when neither its setup nor its logs have it.
TrackingMetric? linkedMetric(GoalTaskLink link, GoalActivity activity) =>
    trackingMetrics(
      activity.setups[link.taskId] ?? TrackingSetup(),
      activity.logs.where((log) => log.taskId == link.taskId.value).toList(),
    ).where((m) => m.id == link.metricId).firstOrNull;

bool _inSpan(Goal goal, LocalDate date) {
  final end = goal.endDate;
  return date.compareTo(goal.startDate) >= 0 &&
      (end == null || date.compareTo(end) <= 0) &&
      !goal.breaks.any((b) {
        final until = b.until;
        return date.compareTo(b.from) >= 0 &&
            (until == null || date.compareTo(until) <= 0);
      });
}

OccurrenceCounts goalOccurrenceCounts(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period,
) => countOccurrences(
  taskIds: {for (final link in goal.tasks) link.taskId.value},
  slots: activity.slots,
  schedules: activity.schedules,
  range: period,
  include: (date) => _inSpan(goal, date),
);
