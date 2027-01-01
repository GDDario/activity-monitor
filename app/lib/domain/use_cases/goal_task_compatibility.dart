import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';

/// Why a task cannot provide a goal's measure (REQ-GOL-018, REQ-GOL-019).
enum GoalTaskRefusal { needsDuration, noMetric, unitMismatch }

/// The numeric metrics a goal can choose on a task: those of the log fields its
/// current type has. Some, such as exercise repetitions, only exist once [logs],
/// the task's history, holds a value.
List<TrackingMetric> goalMetricChoices(
  TrackingSetup setup,
  List<ActivityLog> logs,
) {
  final fields = {
    for (final f in setup.type.fields)
      if (f.scope == FieldScope.log) f.id,
  };
  return [
    for (final metric in trackingMetrics(setup, logs))
      if (fields.contains(metric.id.split(':').first))
        _unrecordedBookPages(setup, metric) ? _pagesRead(metric) : metric,
  ];
}

/// The units a new task of [type] could provide to a numeric goal before
/// anything is logged.
Set<String> goalTypeUnits(TaskType type) => {
  for (final metric in goalMetricChoices(TrackingSetup(type: type), const []))
    metric.unit,
};

/// The units the built-in types supply, which are shown in the application's
/// language (REQ-GOL-048).
final suppliedGoalUnits = {
  for (final type in builtinTaskTypes())
    for (final unit in goalTypeUnits(type))
      if (unit.isNotEmpty) unit,
};

/// Why a task with [setup] and the [metrics] of [goalMetricChoices] cannot
/// provide [measure], or null if it can. Metric goals also need their [unit]; a
/// blank unit matches only a blank one.
GoalTaskRefusal? goalTaskRefusal(
  GoalMeasureKind measure,
  String? unit,
  TrackingSetup setup,
  List<TrackingMetric> metrics,
) => switch (measure) {
  GoalMeasureKind.time =>
    setup.type.sessionDurationField == null
        ? GoalTaskRefusal.needsDuration
        : null,
  // Every task can record sessions and complete occurrences.
  GoalMeasureKind.sessions ||
  GoalMeasureKind.activeDays ||
  GoalMeasureKind.occurrences => null,
  GoalMeasureKind.metric =>
    metrics.isEmpty
        ? GoalTaskRefusal.noMetric
        : metrics.any((m) => m.unit == unit)
        ? null
        : GoalTaskRefusal.unitMismatch,
};

/// A built-in book's current page is measured as pages read, which
/// [trackingMetrics] only names once a page was recorded.
bool _unrecordedBookPages(TrackingSetup setup, TrackingMetric metric) =>
    setup.type.builtin &&
    setup.type.icon == 'book' &&
    metric.id == 'currentPage' &&
    metric.points.isEmpty;

TrackingMetric _pagesRead(TrackingMetric metric) => TrackingMetric(
  id: metric.id,
  label: 'Pages read',
  unit: 'pages',
  summary: metric.summary,
  points: const [],
  additive: metric.additive,
  builtin: metric.builtin,
  whole: metric.whole,
  target: metric.target,
);
