import 'package:app/domain/models/goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = LocalDate(2027, 1, 1);
  Goal goal(
    GoalMeasure measure, {
    String? type,
    String? field,
    List<GoalTaskLink> tasks = const [],
    double target = 1,
  }) => Goal(
    id: GoalId('goal'),
    title: 'Goal',
    measure: measure,
    cadence: GoalCadence.week,
    startDate: date,
    tasks: tasks,
    sourceTypeId: type,
    sourceFieldId: field,
    targets: [GoalTarget(date, target)],
  );
  void rejects(String field, Goal Function() build) => expect(
    build,
    throwsA(
      isA<GoalValidationException>().having(
        (e) => e.fields.keys,
        'fields',
        contains(field),
      ),
    ),
  );

  test('validates new measures, sources and targets', () {
    for (final kind in [
      GoalMeasureKind.time,
      GoalMeasureKind.sessions,
      GoalMeasureKind.activeDays,
      GoalMeasureKind.occurrences,
    ]) {
      expect(
        goal(
          GoalMeasure(kind, direction: GoalDirection.atMost),
          type: 'type',
        ).copyWith().sourceTypeId,
        'type',
      );
    }
    expect(
      goal(
        const GoalMeasure(GoalMeasureKind.metric, unit: 'kg'),
        type: 'type',
        field: 'weight',
      ).sourceFieldId,
      'weight',
    );
    expect(
      goal(
        const GoalMeasure(
          GoalMeasureKind.level,
          unit: 'kg',
          reading: GoalReading.latest,
        ),
        tasks: [GoalTaskLink(TaskId('a'), metricId: 'weight')],
      ).measure.reading,
      GoalReading.latest,
    );
    expect(
      goal(
        const GoalMeasure(GoalMeasureKind.completionRate),
        target: 1.5,
      ).targets.single.target,
      1.5,
    );
    expect(
      goal(
        const GoalMeasure(GoalMeasureKind.finishedTasks),
        target: 2,
      ).targets.single.target,
      2,
    );
    rejects(
      'direction',
      () => goal(
        const GoalMeasure(
          GoalMeasureKind.completionRate,
          direction: GoalDirection.atMost,
        ),
      ),
    );
    rejects(
      'direction',
      () => goal(
        const GoalMeasure(
          GoalMeasureKind.finishedTasks,
          direction: GoalDirection.atMost,
        ),
      ),
    );
    rejects(
      'reading',
      () => goal(const GoalMeasure(GoalMeasureKind.level, unit: 'kg')),
    );
    rejects(
      'reading',
      () => goal(
        const GoalMeasure(GoalMeasureKind.time, reading: GoalReading.best),
      ),
    );
    rejects(
      'unit',
      () => goal(
        const GoalMeasure(GoalMeasureKind.level, reading: GoalReading.best),
      ),
    );
    rejects(
      'source',
      () => goal(
        const GoalMeasure(
          GoalMeasureKind.level,
          unit: 'kg',
          reading: GoalReading.best,
        ),
        type: 'type',
      ),
    );
    rejects(
      'sourceField',
      () => goal(
        const GoalMeasure(GoalMeasureKind.metric, unit: 'kg'),
        type: 'type',
      ),
    );
    for (final kind in [
      GoalMeasureKind.completionRate,
      GoalMeasureKind.finishedTasks,
    ]) {
      rejects(
        'tasks',
        () => goal(
          GoalMeasure(kind),
          tasks: [GoalTaskLink(TaskId('a'), metricId: 'weight')],
        ),
      );
    }
    rejects(
      'sourceField',
      () => goal(const GoalMeasure(GoalMeasureKind.time), field: 'field'),
    );
    rejects(
      'tasks',
      () => goal(
        const GoalMeasure(GoalMeasureKind.time),
        type: 'type',
        tasks: [GoalTaskLink(TaskId('a'))],
      ),
    );
    rejects(
      'tasks',
      () => goal(
        const GoalMeasure(
          GoalMeasureKind.level,
          unit: 'kg',
          reading: GoalReading.latest,
        ),
        tasks: [GoalTaskLink(TaskId('a'))],
      ),
    );
    rejects(
      'tasks',
      () => goal(
        const GoalMeasure(
          GoalMeasureKind.level,
          unit: 'kg',
          reading: GoalReading.best,
        ),
        tasks: [
          GoalTaskLink(TaskId('a'), metricId: 'x'),
          GoalTaskLink(TaskId('b'), metricId: 'x'),
        ],
      ),
    );
    rejects(
      'targets.0',
      () => goal(
        const GoalMeasure(GoalMeasureKind.completionRate),
        target: 100.1,
      ),
    );
    rejects(
      'targets.0',
      () => goal(const GoalMeasure(GoalMeasureKind.finishedTasks), target: 1.5),
    );
  });

  test('measure, direction and source combinations are validated', () {
    for (final kind in GoalMeasureKind.values) {
      for (final direction in GoalDirection.values) {
        for (final byType in [false, true]) {
          final isLevel = kind == GoalMeasureKind.level;
          final isMetric = kind == GoalMeasureKind.metric;
          final restricted =
              kind == GoalMeasureKind.completionRate ||
              kind == GoalMeasureKind.finishedTasks;
          Goal build() => goal(
            GoalMeasure(
              kind,
              direction: direction,
              unit: isLevel || isMetric ? 'kg' : null,
              reading: isLevel ? GoalReading.best : null,
            ),
            type: byType ? 'type' : null,
            field: byType && isMetric ? 'weight' : null,
            tasks: byType
                ? []
                : [
                    GoalTaskLink(
                      TaskId('a'),
                      metricId: isLevel || isMetric ? 'weight' : null,
                    ),
                  ],
          );
          if (restricted && direction == GoalDirection.atMost) {
            rejects('direction', build);
          } else if (isLevel && byType) {
            rejects('source', build);
          } else {
            final saved = build().copyWith();
            expect(saved.measure.direction, direction);
            expect(saved.sourceTypeId, byType ? 'type' : null);
            expect(saved.sourceFieldId, byType && isMetric ? 'weight' : null);
            expect(saved.measure.reading, isLevel ? GoalReading.best : null);
          }
        }
      }
    }
  });
}
