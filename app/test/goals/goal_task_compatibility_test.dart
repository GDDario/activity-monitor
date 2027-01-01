import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';

import '../helpers/fake_goal_sources.dart';

TaskType _builtin(String name) =>
    builtinTaskTypes().singleWhere((t) => t.name == name);

TrackingSetup _pagesIn(String unit) => TrackingSetup(
  type: TaskType(
    id: 'custom-$unit',
    name: 'Reading',
    icon: 'book',
    fields: [
      TrackingField(
        id: 'pages',
        label: 'Pages',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: unit,
      ),
    ],
  ),
);

GoalTaskRefusal? _refusal(
  GoalMeasureKind measure,
  TrackingSetup setup, {
  String? unit,
}) =>
    goalTaskRefusal(measure, unit, setup, goalRecordedMetrics(setup, const []));

void main() {
  test('a level without metrics reports no metric', () {
    expect(
      _refusal(GoalMeasureKind.level, TrackingSetup(), unit: 'kg'),
      GoalTaskRefusal.noMetric,
    );
  });
  test('a time goal needs a type with Duration', () {
    expect(
      _refusal(GoalMeasureKind.time, TrackingSetup()),
      GoalTaskRefusal.needsDuration,
    );
    expect(
      _refusal(GoalMeasureKind.time, TrackingSetup(type: studyType())),
      isNull,
    );
  });

  test('every task can provide sessions, active days, and occurrences', () {
    for (final measure in [
      GoalMeasureKind.sessions,
      GoalMeasureKind.activeDays,
      GoalMeasureKind.occurrences,
    ]) {
      expect(_refusal(measure, TrackingSetup()), isNull);
    }
  });

  test('a numeric goal needs a metric in its unit', () {
    expect(
      _refusal(GoalMeasureKind.metric, TrackingSetup(), unit: 'pages'),
      GoalTaskRefusal.noMetric,
    );
    expect(
      _refusal(GoalMeasureKind.metric, _pagesIn('páginas'), unit: 'pages'),
      GoalTaskRefusal.unitMismatch,
    );
    expect(
      _refusal(GoalMeasureKind.metric, _pagesIn('pages'), unit: 'pages'),
      isNull,
    );
  });

  test('a blank unit matches only a blank unit', () {
    expect(_refusal(GoalMeasureKind.metric, _pagesIn(''), unit: ''), isNull);
    expect(
      _refusal(GoalMeasureKind.metric, _pagesIn('pages'), unit: ''),
      GoalTaskRefusal.unitMismatch,
    );
  });

  test('a book offers pages read in pages before anything is recorded', () {
    final metric = goalMetricChoices(
      TrackingSetup(type: _builtin('Book'), values: const {'totalPages': 100}),
      const [],
    ).singleWhere((m) => m.id == 'currentPage');

    expect(metric.unit, 'pages');
    expect(metric.label, 'Pages read');
  });

  test('non-additive numeric readings are not offered to new goals', () {
    for (final summary in [
      MetricSummary.latest,
      MetricSummary.average,
      MetricSummary.highest,
    ]) {
      final setup = TrackingSetup(
        type: TaskType(
          id: 'weight',
          name: 'Weight',
          icon: 'task',
          fields: [
            TrackingField(
              id: 'weight',
              label: 'Weight',
              kind: FieldKind.number,
              scope: FieldScope.log,
              unit: 'kg',
              summary: summary,
            ),
          ],
        ),
      );
      expect(goalMetricChoices(setup, const []), isEmpty);
      expect(goalTypeUnits(setup.type), isNot(contains('kg')));
      expect(
        _refusal(GoalMeasureKind.metric, setup, unit: 'kg'),
        GoalTaskRefusal.onlyReadings,
      );
    }
  });

  test('an additive value in another unit remains a unit mismatch', () {
    final setup = TrackingSetup(
      type: TaskType(
        id: 'mixed',
        name: 'Mixed',
        icon: 'task',
        fields: [
          TrackingField(
            id: 'weight',
            label: 'Weight',
            kind: FieldKind.number,
            scope: FieldScope.log,
            unit: 'kg',
            summary: MetricSummary.latest,
          ),
          TrackingField(
            id: 'distance',
            label: 'Distance',
            kind: FieldKind.number,
            scope: FieldScope.log,
            unit: 'km',
          ),
        ],
      ),
    );
    expect(
      _refusal(GoalMeasureKind.metric, setup, unit: 'kg'),
      GoalTaskRefusal.unitMismatch,
    );
    expect(goalTypeUnits(setup.type), {'km'});
  });

  test('the current summary decides whether old readings can be chosen', () {
    TaskType type(MetricSummary summary) => TaskType(
      id: 'weight',
      name: 'Weight',
      icon: 'task',
      fields: [
        TrackingField(
          id: 'weight',
          label: 'Weight',
          kind: FieldKind.number,
          scope: FieldScope.log,
          unit: 'kg',
          summary: summary,
        ),
      ],
    );
    final log = ActivityLog(
      id: 'old',
      taskId: 'weight',
      recordedAt: DateTime(2027),
      type: type(MetricSummary.total),
      values: {'weight': 80},
    );
    final setup = TrackingSetup(type: type(MetricSummary.latest));
    expect(goalMetricChoices(setup, [log]), isEmpty);
    expect(goalRecordedMetrics(setup, [log]).single.additive, isFalse);
  });

  test('built-in count metrics remain available and weight does not', () {
    for (final (name, id, values) in [
      ('Book', 'currentPage', <String, Object?>{'currentPage': 10}),
      (
        'Comic',
        'units',
        <String, Object?>{
          'units': [
            {'episode': 1},
          ],
        },
      ),
      (
        'Watching series',
        'episodes',
        <String, Object?>{
          'episodes': [
            {'episode': 1},
          ],
        },
      ),
      (
        'Cleaning',
        'checklist',
        <String, Object?>{
          'checklist': [
            {'title': 'Desk', 'done': true},
          ],
        },
      ),
    ]) {
      final type = _builtin(name);
      final log = ActivityLog(
        id: name,
        taskId: name,
        recordedAt: DateTime(2027),
        type: type,
        values: values,
      );
      expect(
        goalMetricChoices(TrackingSetup(type: type), [log]).map((m) => m.id),
        contains(id),
      );
    }
    final type = _builtin('Gym');
    final log = ActivityLog(
      id: 'exercise',
      taskId: 'exercise',
      recordedAt: DateTime(2027),
      type: type,
      values: {
        'sets': [
          {'exercise': 'Squat', 'reps': 5, 'weight': 80},
        ],
      },
    );
    final choices = goalMetricChoices(TrackingSetup(type: type), [log]);
    expect(choices.map((m) => m.id), contains('sets:Squat:reps'));
    expect(choices.map((m) => m.id), isNot(contains('sets:Squat:kg:weight')));
    final weightOnly = TaskType(
      id: 'weight',
      name: 'Weight',
      icon: 'task',
      fields: [
        TrackingField(
          id: 'weight',
          label: 'Weight',
          kind: FieldKind.number,
          scope: FieldScope.log,
          summary: MetricSummary.highest,
        ),
      ],
    );
    expect(
      goalTaskRefusal(
        GoalMeasureKind.metric,
        '',
        TrackingSetup(type: weightOnly),
        goalRecordedMetrics(TrackingSetup(type: weightOnly), const []),
      ),
      GoalTaskRefusal.onlyReadings,
    );
  });

  test('metrics of fields the task type no longer has are not offered', () {
    final choices = goalMetricChoices(TrackingSetup(), [
      studyLog('past', testGoal('g').startDate),
    ]);

    expect(choices, isEmpty);
  });
}
