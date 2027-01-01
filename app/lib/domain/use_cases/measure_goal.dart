import 'dart:math' as math;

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
    this.types,
  });
  final List<ActivityLog> logs;

  /// Current tracking setups by task, needed by numeric metric goals, whose
  /// [logs] must then be each task's full history, and to notice tasks that no
  /// longer record a goal's measure.
  final Map<TaskId, TrackingSetup> setups;
  final List<CompletedOccurrence> occurrences;
  final List<OccurrenceSlot> slots;
  final List<TaskScheduleSnapshot> schedules;

  /// The task types that exist, by id, needed by goals over a type, for which
  /// [setups] must then hold every task. `null` if they were not read.
  final Map<String, TaskType>? types;
}

/// Why a goal over a task type cannot be measured (REQ-GOL-056).
enum GoalSourceProblem { type, field }

/// `null` for a goal over chosen tasks, and while types are not read.
GoalSourceProblem? goalSourceProblem(Goal goal, GoalActivity activity) {
  final typeId = goal.sourceTypeId;
  final types = activity.types;
  if (typeId == null || types == null) return null;
  final type = types[typeId];
  if (type == null) return GoalSourceProblem.type;
  final fieldId = goal.sourceFieldId;
  return fieldId != null && totalField(type, fieldId, activity.logs) == null
      ? GoalSourceProblem.field
      : null;
}

/// Whether [goal] can be measured from [activity].
bool goalSourceReadable(Goal goal, GoalActivity activity) =>
    goal.sourceTypeId == null ||
    activity.types != null && goalSourceProblem(goal, activity) == null;

/// The tasks [goal] counts: the linked ones, or those of its source type among
/// [setups] (REQ-GOL-055). A number also counts what a task recorded under the
/// type before it got another one.
Set<String> goalTaskIds(Goal goal, Map<TaskId, TrackingSetup> setups) {
  final type = goal.sourceTypeId;
  if (type == null) return {for (final link in goal.tasks) link.taskId.value};
  return {
    for (final MapEntry(key: id, value: setup) in setups.entries)
      if (setup.type.id == type ||
          goal.sourceFieldId != null &&
              setup.history.any((s) => s.type.id == type))
        id.value,
  };
}

/// What [goal] counts within [period] (REQ-GOL-028 to REQ-GOL-033), in seconds
/// for time goals.
///
/// Only the tasks of [goalTaskIds] count, and only on dates inside the goal's
/// span and outside its breaks and pauses (REQ-GOL-027).
double? measureGoal(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  StartOfDay startOfDay = deviceStartOfDay,
}) {
  if (!goalSourceReadable(goal, activity)) return null;
  if (goal.measure.kind == GoalMeasureKind.completionRate) {
    final counts = goalOccurrenceCounts(goal, activity, period);
    return counts.planned == 0 ? null : counts.completed / counts.planned * 100;
  }
  if (goal.measure.kind == GoalMeasureKind.level) {
    return _readLevel(goal, activity, period, startOfDay);
  }
  return sumContributions(
    goal.measure.kind,
    goalContributions(goal, activity, period, startOfDay: startOfDay).values,
  );
}

/// The latest or best reading of a level goal, or null without one. Readings
/// are never added.
double? _readLevel(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period,
  StartOfDay startOfDay,
) {
  final values = [
    for (final link in goal.tasks)
      for (final point
          in linkedMetric(link, activity, asRecorded: true)?.points ??
              const <MetricPoint>[])
        if (localDateOf(point.at, startOfDay) case final date
            when period.contains(date) && _inSpan(goal, date))
          point.value,
  ];
  if (values.isEmpty) return null;
  return switch (goal.measure.reading!) {
    GoalReading.latest => values.last,
    GoalReading.best => values.reduce(
      goal.measure.direction == GoalDirection.atMost ? math.min : math.max,
    ),
  };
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
/// maps counts it once (REQ-GOL-039). [only] narrows the tasks counted.
Map<Object, double> goalContributions(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  StartOfDay startOfDay = deviceStartOfDay,
  Set<String>? only,
}) {
  final tasks = only ?? goalTaskIds(goal, activity.setups);
  final logs = activity.logs.where((log) => tasks.contains(log.taskId));
  bool counts(LocalDate date) => period.contains(date) && _inSpan(goal, date);
  bool startCounts(DateTime instant) =>
      counts(localDateOf(instant, startOfDay));

  switch (goal.measure.kind) {
    case GoalMeasureKind.completionRate || GoalMeasureKind.level:
      return {};
    case GoalMeasureKind.finishedTasks:
      return {
        for (final id in goalFinishedTasks(
          goal,
          activity,
          period,
          only: tasks,
        ).keys)
          id: 1,
      };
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
      // The whole history is derived before filtering, because values such
      // as pages read depend on earlier logs.
      return {
        for (final (taskId, metricId, points) in _numbers(
          goal,
          activity,
          tasks,
        ))
          for (final (i, point) in points.indexed)
            if (startCounts(point.at))
              // One log can yield several values, told apart by position.
              (taskId, metricId, point.logId, _position(points, i)):
                  point.value,
      };
  }
}

/// The tasks of [goal] that were finished within [period] and still are, with
/// the day each one was (REQ-GOL-066). [only] narrows the tasks counted.
Map<TaskId, LocalDate> goalFinishedTasks(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  Set<String>? only,
}) => {
  for (final id in only ?? goalTaskIds(goal, activity.setups))
    if (activity.setups[TaskId(id)]?.finishedOn case final day?
        when period.contains(day) && _inSpan(goal, day))
      TaskId(id): day,
};

/// What the number of [goal] reads from each of [tasks].
Iterable<(TaskId, String, List<MetricPoint>)> _numbers(
  Goal goal,
  GoalActivity activity,
  Set<String> tasks,
) sync* {
  if (goal.sourceTypeId case final type?) {
    final field = goal.sourceFieldId!;
    final byTask = <String, List<ActivityLog>>{};
    for (final log in activity.logs) {
      if (tasks.contains(log.taskId)) (byTask[log.taskId] ??= []).add(log);
    }
    for (final MapEntry(key: id, value: logs) in byTask.entries) {
      final taskId = TaskId(id);
      final points = typeFieldPoints(
        field,
        activity.setups[taskId] ?? TrackingSetup(),
        typeFieldLogs(type, field, logs),
      );
      yield (taskId, field, points);
    }
    return;
  }
  for (final link in goal.tasks) {
    if (!tasks.contains(link.taskId.value)) continue;
    yield (
      link.taskId,
      link.metricId!,
      linkedMetric(link, activity)?.points ?? const [],
    );
  }
}

int _position(List<MetricPoint> points, int index) {
  var position = 0;
  while (position < index &&
      points[index - position - 1].logId == points[index].logId) {
    position++;
  }
  return position;
}

/// The tasks of [goal] with something counted within [period].
Set<String> goalContributors(
  Goal goal,
  GoalActivity activity,
  LocalDateRange period, {
  StartOfDay startOfDay = deviceStartOfDay,
}) => {
  for (final id in goalTaskIds(goal, activity.setups))
    if (goal.measure.kind == GoalMeasureKind.completionRate
        ? goalOccurrenceCounts(goal, activity, period, only: {id}).planned > 0
        : goalContributions(
            goal,
            activity,
            period,
            startOfDay: startOfDay,
            only: {id},
          ).values.any((value) => value > 0))
      id,
};

/// The metric chosen by [link], derived from the task's logs in [activity];
/// null when neither its setup nor its logs have it.
TrackingMetric? linkedMetric(
  GoalTaskLink link,
  GoalActivity activity, {
  bool asRecorded = false,
}) => trackingMetrics(
  activity.setups[link.taskId] ?? TrackingSetup(),
  activity.logs.where((log) => log.taskId == link.taskId.value).toList(),
  asRecorded: asRecorded,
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
  LocalDateRange period, {
  Set<String>? only,
}) => countOccurrences(
  taskIds: only ?? goalTaskIds(goal, activity.setups),
  slots: activity.slots,
  schedules: activity.schedules,
  range: period,
  include: (date) => _inSpan(goal, date),
);
