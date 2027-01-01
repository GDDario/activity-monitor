import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';

void main() {
  test('book suggestions are compatible and start with pages', () {
    final setup = TrackingSetup(type: builtinTaskTypes()[1]);
    final metrics = goalRecordedMetrics(setup, const []);
    final result = goalSuggestions([
      (id: 'book', setup: setup, metrics: metrics),
    ]);
    expect(result.suggestions.first.measure, GoalMeasureKind.metric);
    expect(result.suggestions.first.unit, 'pages');
    for (final suggestion in result.suggestions) {
      expect(
        goalTaskRefusal(suggestion.measure, suggestion.unit, setup, metrics),
        isNull,
      );
    }
  });

  test('shared measures exclude time when a task lacks duration', () {
    final study = TrackingSetup(type: builtinTaskTypes()[5]);
    final general = TrackingSetup();
    final result = goalSuggestions([
      (
        id: 'study',
        setup: study,
        metrics: goalRecordedMetrics(study, const []),
      ),
      (
        id: 'general',
        setup: general,
        metrics: goalRecordedMetrics(general, const []),
      ),
    ]);
    expect(result.measures, contains(GoalMeasureKind.activeDays));
    expect(result.measures, isNot(contains(GoalMeasureKind.time)));
    expect(
      result.suggestions.every((s) => s.measure != GoalMeasureKind.time),
      isTrue,
    );
  });

  test('no tasks has no suggestions and allows all existing measures', () {
    final result = goalSuggestions(const []);
    expect(result.suggestions, isEmpty);
    expect(
      result.measures,
      containsAll([
        GoalMeasureKind.time,
        GoalMeasureKind.metric,
        GoalMeasureKind.occurrences,
      ]),
    );
  });

  test('built-in preferences are identified by type id', () {
    final types = builtinTaskTypes();
    for (final (index, expected) in [
      (0, GoalMeasureKind.occurrences),
      (1, GoalMeasureKind.metric),
      (2, GoalMeasureKind.metric),
      (3, GoalMeasureKind.sessions),
      (4, GoalMeasureKind.sessions),
      (5, GoalMeasureKind.time),
      (6, GoalMeasureKind.time),
      (7, GoalMeasureKind.metric),
      (8, GoalMeasureKind.occurrences),
    ]) {
      final setup = TrackingSetup(type: types[index].copyWith(name: 'Renamed'));
      final metrics = goalRecordedMetrics(setup, const []);
      final result = goalSuggestions([
        (id: '$index', setup: setup, metrics: metrics),
      ]);
      expect(result.suggestions.first.measure, expected);
      for (final suggestion in result.suggestions) {
        expect(
          goalTaskRefusal(suggestion.measure, suggestion.unit, setup, metrics),
          isNull,
        );
      }
    }
  });

  test(
    'custom numbers are suggested alongside occurrences without duration',
    () {
      final setup = TrackingSetup(
        type: TaskType(
          id: 'custom',
          name: 'Book',
          icon: 'task',
          fields: [
            TrackingField(
              id: 'count',
              label: 'Count',
              kind: FieldKind.number,
              scope: FieldScope.log,
              unit: 'items',
            ),
          ],
        ),
      );
      final result = goalSuggestions([
        (
          id: 'custom',
          setup: setup,
          metrics: goalRecordedMetrics(setup, const []),
        ),
      ]);
      expect(result.suggestions.map((s) => s.measure), [
        GoalMeasureKind.metric,
        GoalMeasureKind.occurrences,
      ]);
      expect(result.suggestions.first.metrics['custom'], 'count');
      expect(result.suggestions.first.unit, 'items');
    },
  );

  test('numeric suggestions use a compatible metric for every task', () {
    TrackingSetup setup(String id, String unit) => TrackingSetup(
      type: TaskType(
        id: id,
        name: id,
        icon: 'task',
        fields: [
          TrackingField(
            id: id,
            label: id,
            kind: FieldKind.number,
            scope: FieldScope.log,
            unit: unit,
          ),
        ],
      ),
    );
    final first = setup('first', 'pages');
    final second = setup('second', 'pages');
    final different = setup('different', 'km');
    final result = goalSuggestions([
      (
        id: 'first',
        setup: first,
        metrics: goalRecordedMetrics(first, const []),
      ),
      (
        id: 'second',
        setup: second,
        metrics: goalRecordedMetrics(second, const []),
      ),
    ]);
    final metric = result.suggestions.first;
    expect(metric.metrics, {'first': 'first', 'second': 'second'});
    expect(result.units, {'pages'});
    final mixed = goalSuggestions([
      (
        id: 'first',
        setup: first,
        metrics: goalRecordedMetrics(first, const []),
      ),
      (
        id: 'different',
        setup: different,
        metrics: goalRecordedMetrics(different, const []),
      ),
    ]);
    expect(mixed.measures, isNot(contains(GoalMeasureKind.metric)));
    expect(mixed.measures, contains(GoalMeasureKind.occurrences));
  });

  GoalSuggestionTask task(
    String id,
    TrackingSetup setup, [
    List<String> exercises = const [],
  ]) => (
    id: id,
    setup: setup,
    metrics: [
      ...goalRecordedMetrics(setup, const []),
      for (final exercise in exercises)
        TrackingMetric(
          id: 'sets:$exercise:reps',
          label: '$exercise · repetitions',
          unit: '',
          summary: MetricSummary.total,
          points: const [],
          builtin: true,
        ),
    ],
  );

  test('no suggestion for any pair of tasks is refused (AC-GOL-039)', () {
    final all = [
      for (final (i, type) in builtinTaskTypes().indexed)
        task('$i', TrackingSetup(type: type), [if (i == 3) 'Squat']),
      task(
        'custom',
        TrackingSetup(
          type: TaskType(
            id: 'custom',
            name: 'Run',
            icon: 'task',
            fields: [
              TrackingField(
                id: 'distance',
                label: 'Distance',
                kind: FieldKind.number,
                scope: FieldScope.log,
                unit: 'km',
              ),
            ],
          ),
        ),
      ),
    ];
    for (final first in all) {
      for (final second in all) {
        if (first.id == second.id) continue;
        final chosen = [first, second];
        for (final suggestion in goalSuggestions(chosen).suggestions) {
          for (final item in chosen) {
            expect(
              goalTaskRefusal(
                suggestion.measure,
                suggestion.unit,
                item.setup,
                item.metrics,
              ),
              isNull,
              reason: '${first.id} + ${second.id}',
            );
            if (suggestion.measure == GoalMeasureKind.metric) {
              expect(
                item.metrics.any(
                  (m) =>
                      m.additive &&
                      m.id == suggestion.metrics[item.id] &&
                      m.unit == suggestion.unit,
                ),
                isTrue,
              );
            }
          }
        }
      }
    }
  });

  test('a blank unit does not mix unrelated numbers in a suggestion', () {
    final types = builtinTaskTypes();
    final result = goalSuggestions([
      task('comic', TrackingSetup(type: types[2])),
      task('book', TrackingSetup(type: types[1])),
    ]);
    // Reread pages have no unit either, but are not issues.
    expect(result.units, contains(''));
    expect(
      result.suggestions.map((s) => s.measure),
      isNot(contains(GoalMeasureKind.metric)),
    );
  });

  test('repetitions of one exercise are matched across tasks', () {
    final gym = TrackingSetup(type: builtinTaskTypes()[3]);
    final result = goalSuggestions([
      task('a', gym, ['Squat']),
      task('b', gym, ['Row', 'Squat']),
    ]);
    final squat = result.suggestions.firstWhere(
      (s) => s.metrics['a'] == 'sets:Squat:reps',
    );
    expect(squat.metrics['b'], 'sets:Squat:reps');
  });

  test('numbers without a unit are named by what they count', () {
    final types = builtinTaskTypes();
    final comic = TrackingSetup(
      type: types[2],
      values: {'comicUnit': 'Volumes'},
    );
    expect(
      goalCounted([(setup: comic, metricId: 'units')]),
      GoalCounted.volumes,
    );
    expect(
      goalCounted([
        (setup: comic, metricId: 'units'),
        (setup: TrackingSetup(type: types[7]), metricId: 'episodes'),
      ]),
      isNull,
    );
  });

  test('exercise repetitions are suggested when recorded', () {
    final setup = TrackingSetup(type: builtinTaskTypes()[3]);
    final repetitions = TrackingMetric(
      id: 'sets:Squat:reps',
      label: 'Squat · repetitions',
      unit: '',
      summary: MetricSummary.total,
      points: const [],
      builtin: true,
    );
    final result = goalSuggestions([
      (id: 'gym', setup: setup, metrics: [repetitions]),
    ]);
    expect(result.suggestions.map((s) => s.measure), [
      GoalMeasureKind.sessions,
      GoalMeasureKind.activeDays,
      GoalMeasureKind.metric,
    ]);
    expect(result.suggestions.last.metrics['gym'], repetitions.id);
  });
}
