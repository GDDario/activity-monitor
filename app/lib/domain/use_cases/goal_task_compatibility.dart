import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';

/// Why a task cannot provide a goal's measure (REQ-GOL-018, REQ-GOL-019).
enum GoalTaskRefusal {
  needsDuration,
  noMetric,
  onlyReadings,
  unitMismatch,

  /// A level already has its task.
  oneTaskOnly,
}

/// The numeric metrics a goal can choose on a task: those of the log fields its
/// current type has. Some, such as exercise repetitions, only exist once [logs],
/// the task's history, holds a value.
List<TrackingMetric> goalMetricChoices(
  TrackingSetup setup,
  List<ActivityLog> logs,
) => [
  for (final metric in goalRecordedMetrics(setup, logs))
    if (metric.additive) metric,
];

/// Current numeric metrics, including readings retained by older goals.
List<TrackingMetric> goalRecordedMetrics(
  TrackingSetup setup,
  List<ActivityLog> logs,
) {
  final fields = {
    for (final f in setup.type.fields)
      if (f.scope == FieldScope.log) f.id: f,
  };
  return [
    for (final metric in trackingMetrics(setup, logs))
      if (fields[metric.id.split(':').first] case final field?)
        _currentMetric(
          _unrecordedBookPages(setup, metric) ? _pagesRead(metric) : metric,
          field,
        ),
  ];
}

/// The numbers a level can read on a task: the values recorded in the numeric
/// log fields of its current type, whatever their summary, and the weight of
/// each exercise once logged.
List<TrackingMetric> goalLevelMetrics(
  TrackingSetup setup,
  List<ActivityLog> logs,
) => [
  for (final metric in trackingMetrics(setup, logs, asRecorded: true))
    if (_isReading(setup, metric)) metric,
];

/// Whether one of the [metrics] of a task can be read by a level.
bool hasGoalReading(TrackingSetup setup, List<TrackingMetric> metrics) =>
    metrics.any((metric) => _isReading(setup, metric));

bool _isReading(TrackingSetup setup, TrackingMetric metric) {
  final id = metric.id.split(':').first;
  return setup.type.fields.any(
    (f) =>
        f.id == id &&
        f.scope == FieldScope.log &&
        (f.numeric || metric.id.endsWith(':weight')),
  );
}

// A field's summary may have changed since its last log.
TrackingMetric _currentMetric(TrackingMetric metric, TrackingField field) {
  final additive =
      field.summary == MetricSummary.total && !metric.id.endsWith(':weight');
  if (metric.additive == additive) return metric;
  return TrackingMetric(
    id: metric.id,
    label: metric.label,
    unit: metric.unit,
    summary: metric.summary,
    points: metric.points,
    additive: additive,
    builtin: metric.builtin,
    whole: metric.whole,
    target: metric.target,
  );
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

/// Why a task with [setup] and the [metrics] of [goalRecordedMetrics] cannot
/// provide [measure], or null if it can. Metric goals also need their [unit]; a
/// blank unit matches only a blank one. A level takes the [metrics] of
/// [goalLevelMetrics], and any unit while it has none.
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
  GoalMeasureKind.completionRate ||
  GoalMeasureKind.finishedTasks ||
  GoalMeasureKind.occurrences => null,
  GoalMeasureKind.level =>
    metrics.isEmpty
        ? GoalTaskRefusal.noMetric
        : unit == null || metrics.any((m) => m.unit == unit)
        ? null
        : GoalTaskRefusal.unitMismatch,
  GoalMeasureKind.metric =>
    metrics.isEmpty
        ? GoalTaskRefusal.noMetric
        : !metrics.any((m) => m.additive)
        ? GoalTaskRefusal.onlyReadings
        : metrics.any((m) => m.additive && m.unit == unit)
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
