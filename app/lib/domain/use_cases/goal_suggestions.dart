import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';

/// The measures a new goal can be created with, in the order they are listed.
const creatableGoalMeasures = [
  GoalMeasureKind.time,
  GoalMeasureKind.sessions,
  GoalMeasureKind.activeDays,
  GoalMeasureKind.occurrences,
  GoalMeasureKind.completionRate,
  GoalMeasureKind.finishedTasks,
  GoalMeasureKind.metric,
];

/// The measures a new goal can keep within a limit (REQ-GOL-059).
const limitGoalMeasures = {
  GoalMeasureKind.time,
  GoalMeasureKind.sessions,
  GoalMeasureKind.activeDays,
  GoalMeasureKind.occurrences,
  GoalMeasureKind.metric,
};

/// Whether a new goal of [measure] chooses between at least and at most.
bool goalMeasureHasDirection(GoalMeasureKind measure) =>
    measure == GoalMeasureKind.level || limitGoalMeasures.contains(measure);

/// A chosen task, with the metrics of [goalRecordedMetrics].
typedef GoalSuggestionTask = ({
  String id,
  TrackingSetup setup,
  List<TrackingMetric> metrics,
});

/// A task type as the source of a goal: what any of its tasks can provide, with
/// a metric for each field that adds up.
GoalSuggestionTask goalTypeSource(TaskType type) => (
  id: type.id,
  setup: TrackingSetup(type: type),
  metrics: [
    for (final field in availableIndicatorFields([type]))
      TrackingMetric(
        id: field.field.id,
        label: field.label,
        unit: field.unit,
        summary: MetricSummary.total,
        points: const [],
        builtin: type.builtin,
      ),
  ],
);

class GoalSuggestion {
  const GoalSuggestion(
    this.measure,
    this.unit,
    this.metrics, {
    this.label,
    this.builtin = false,
  });
  final GoalMeasureKind measure;
  final String? unit;

  /// The metric of each task, by task id; empty unless the measure is a number.
  final Map<String, String> metrics;

  /// The name of the number that is added up.
  final String? label;

  /// Whether [label] is supplied by the application, and so is translated.
  final bool builtin;
  GoalCadence get cadence => GoalCadence.week;
}

class GoalSuggestions {
  const GoalSuggestions(this.measures, this.units, this.suggestions);

  /// The measures every task can provide.
  final Set<GoalMeasureKind> measures;

  /// The units in which every task records a number.
  final Set<String> units;
  final List<GoalSuggestion> suggestions;
}

/// What a number without a unit counts, where the built-in types say so.
enum GoalCounted { issues, volumes, episodes, repetitions }

/// What the [metricId] of each of the [tasks] counts, if all count the same.
GoalCounted? goalCounted(
  Iterable<({TrackingSetup setup, String? metricId})> tasks,
) {
  final counted = {
    for (final (:setup, :metricId) in tasks)
      switch (metricId) {
        'units' when setup.type.builtin =>
          setup.values['comicUnit'] == 'Volumes'
              ? GoalCounted.volumes
              : GoalCounted.issues,
        'episodes' when setup.type.builtin => GoalCounted.episodes,
        final id? when id.endsWith(':reps') => GoalCounted.repetitions,
        _ => null,
      },
  };
  return counted.length == 1 ? counted.single : null;
}

/// What goals the [tasks] can share. Every suggestion is accepted by
/// [goalTaskRefusal] for every task. Without tasks, every measure is possible
/// and nothing is suggested. With [levels], the tasks are chosen ones, and a
/// single one with a number can have a level.
GoalSuggestions goalSuggestions(
  List<GoalSuggestionTask> tasks, {
  bool levels = false,
}) {
  if (tasks.isEmpty) {
    return GoalSuggestions(creatableGoalMeasures.toSet(), const {}, const []);
  }
  bool shared(GoalMeasureKind kind, String? unit) => tasks.every(
    (task) => goalTaskRefusal(kind, unit, task.setup, task.metrics) == null,
  );
  final units = {
    for (final metric in tasks.first.metrics)
      if (metric.additive && shared(GoalMeasureKind.metric, metric.unit))
        metric.unit,
  };
  final measures = {
    for (final kind in creatableGoalMeasures)
      if (kind == GoalMeasureKind.metric
          ? units.isNotEmpty
          : shared(kind, null))
        kind,
    if (levels &&
        tasks.length == 1 &&
        hasGoalReading(tasks.single.setup, tasks.single.metrics))
      GoalMeasureKind.level,
  };
  final suggestions = <GoalSuggestion>[];
  for (final source in tasks) {
    for (final kind in _suggestedMeasures(source.setup.type)) {
      if (!measures.contains(kind)) continue;
      if (kind != GoalMeasureKind.metric) {
        if (!suggestions.any((s) => s.measure == kind)) {
          suggestions.add(GoalSuggestion(kind, null, const {}));
        }
        continue;
      }
      for (final metric in _headlines(source)) {
        final metrics = _matching(tasks, source, metric);
        if (metrics == null ||
            suggestions.any(
              (s) => s.unit == metric.unit && _sameMetrics(s.metrics, metrics),
            )) {
          continue;
        }
        suggestions.add(
          GoalSuggestion(
            kind,
            metric.unit,
            metrics,
            label: source.setup.type.id == _builtinIds[2]
                ? (source.setup.values['comicUnit'] as String? ?? 'Issues')
                : metric.label,
            builtin: metric.builtin,
          ),
        );
      }
    }
  }
  return GoalSuggestions(measures, units, suggestions);
}

/// In the order of [builtinTaskTypes]: General, Book, Comic, Gym, Calisthenics,
/// Study, Work, Watching series and Cleaning.
final _builtinIds = [for (final type in builtinTaskTypes()) type.id];

List<GoalMeasureKind> _suggestedMeasures(TaskType type) =>
    switch (_builtinIds.indexOf(type.id)) {
      1 || 2 => const [
        GoalMeasureKind.metric,
        GoalMeasureKind.time,
        GoalMeasureKind.activeDays,
      ],
      3 || 4 => const [
        GoalMeasureKind.sessions,
        GoalMeasureKind.activeDays,
        GoalMeasureKind.metric,
      ],
      5 || 6 => const [GoalMeasureKind.time, GoalMeasureKind.activeDays],
      7 => const [GoalMeasureKind.metric, GoalMeasureKind.time],
      0 || 8 => const [GoalMeasureKind.occurrences, GoalMeasureKind.activeDays],
      _ => const [
        GoalMeasureKind.metric,
        GoalMeasureKind.time,
        GoalMeasureKind.occurrences,
      ],
    };

/// The numbers worth suggesting for a task: the ones its built-in type is
/// about, or those the user defined on a custom type.
Iterable<TrackingMetric> _headlines(GoalSuggestionTask task) {
  final type = task.setup.type;
  final index = _builtinIds.indexOf(type.id);
  return task.metrics.where(
    (m) =>
        m.additive &&
        switch (index) {
          1 => m.id == builtinBookCurrentPageFieldId,
          2 => m.id == 'units',
          3 || 4 => m.id.endsWith(':reps'),
          7 => m.id == 'episodes',
          -1 => type.fields.any(
            (f) => f.id == m.id && f.kind == FieldKind.number,
          ),
          _ => false,
        },
  );
}

/// The metric each task adds to a suggestion of [metric], or null if one has
/// no number of its own in that unit. A blank unit would otherwise mix in
/// unrelated numbers, such as a book's reread pages.
Map<String, String>? _matching(
  List<GoalSuggestionTask> tasks,
  GoalSuggestionTask source,
  TrackingMetric metric,
) {
  final metrics = <String, String>{};
  for (final task in tasks) {
    if (task.id == source.id) {
      metrics[task.id] = metric.id;
      continue;
    }
    final own = _headlines(task).where((m) => m.unit == metric.unit).toList();
    if (own.isEmpty) return null;
    metrics[task.id] =
        (own.where((m) => m.id == metric.id).firstOrNull ?? own.first).id;
  }
  return metrics;
}

bool _sameMetrics(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
