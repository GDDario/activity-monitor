import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/indicator_span.dart';

import 'fake_goal_sources.dart';

IndicatorPanel exampleOverview() {
  var nextId = 0;
  return IndicatorPanel(
    id: 'overview',
    name: 'Overview',
    period: IndicatorPeriod.week,
    indicators: panelTemplate('overview')
        .buildIndicators(() => 'example-${nextId++}'),
  );
}

Future<List<IndicatorReading>> examplePanelReadings(
  IndicatorCalculation input,
) async => [
  for (final indicator in input.indicators) _exampleReading(input, indicator),
];

IndicatorReading _exampleReading(
  IndicatorCalculation input,
  Indicator indicator,
) {
  final span = IndicatorSpan(
    indicator.period ?? input.viewed,
    input.today,
    isPast: input.isPast,
  );
  final (value, previous, whole) = switch (indicator.measure) {
    IndicatorMeasure.completionRate => (18 / 23, 16 / 21, 23.0),
    IndicatorMeasure.completedTasks => (18.0, 16.0, null),
    IndicatorMeasure.trackedTime => (21900.0, 21000.0, null),
    IndicatorMeasure.activeDays => (6.0, 5.0, null),
    IndicatorMeasure.goalsReached => (2.0, null, 5.0),
    _ => (0.0, 0.0, null),
  };
  const weekdays = [2700.0, 4800.0, 3600.0, 5700.0, 1800.0, 0.0, 3300.0];
  final goals = [
    (
      title: 'Move every day',
      kind: GoalMeasureKind.activeDays,
      target: 5.0,
      actual: 5.0,
      result: GoalResult.met,
    ),
    (
      title: 'Time with friends',
      kind: GoalMeasureKind.occurrences,
      target: 5.0,
      actual: 6.0,
      result: GoalResult.exceeded,
    ),
    (
      title: 'Read 4,000 pages',
      kind: GoalMeasureKind.metric,
      target: 4000.0,
      actual: 3640.0,
      result: GoalResult.inProgress,
    ),
    (
      title: 'Read more',
      kind: GoalMeasureKind.time,
      target: 10800.0,
      actual: 8100.0,
      result: GoalResult.inProgress,
    ),
    (
      title: 'Focused study',
      kind: GoalMeasureKind.time,
      target: 7200.0,
      actual: 3600.0,
      result: GoalResult.inProgress,
    ),
  ];
  return IndicatorReading(
    indicator: indicator,
    span: span,
    value: value,
    previous: previous,
    whole: whole,
    parts: indicator.view == IndicatorView.overTime
        ? List.generate(span.parts.length, (i) => weekdays[i % 7])
        : const [],
    entries: switch (indicator.view) {
      IndicatorView.ranking => const [
        IndicatorEntry(title: 'Work', value: 7, builtinTitle: true),
        IndicatorEntry(title: 'Book', value: 5, builtinTitle: true),
        IndicatorEntry(title: 'Study', value: 3, builtinTitle: true),
        IndicatorEntry(title: 'General', value: 2, builtinTitle: true),
        IndicatorEntry(title: 'Gym', value: 1, builtinTitle: true),
      ],
      IndicatorView.list => [
        for (final g in goals)
          IndicatorEntry(
            title: g.title,
            value: g.actual,
            goal: (
              goal: testGoal(
                g.title,
                kind: g.kind,
                target: g.target,
                metric: g.kind == GoalMeasureKind.metric ? 'pages' : null,
              ),
              progress: GoalProgress(
                current: GoalPeriodResult(
                  start: span.range.start,
                  end: span.range.end,
                  target: g.target,
                  actual: g.actual,
                  result: g.result,
                ),
              ),
            ),
          ),
      ],
      _ => const [],
    },
  );
}
