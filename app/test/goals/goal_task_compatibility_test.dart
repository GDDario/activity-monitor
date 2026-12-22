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
}) => goalTaskRefusal(measure, unit, setup, goalMetricChoices(setup, const []));

void main() {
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

  test('metrics of fields the task type no longer has are not offered', () {
    final choices = goalMetricChoices(TrackingSetup(), [
      studyLog('past', testGoal('g').startDate),
    ]);

    expect(choices, isEmpty);
  });
}
