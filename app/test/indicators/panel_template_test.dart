import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:flutter_test/flutter_test.dart';

const _number = IndicatorView.number;
const _bars = IndicatorView.overTime;
const _ranking = IndicatorView.ranking;
const _progress = IndicatorView.progress;
const _list = IndicatorView.list;

/// Measure, presentation and own period of each indicator of [key].
List<(IndicatorMeasure, IndicatorView, IndicatorPeriod?)> _contents(
  String key,
) => [
  for (final i in panelTemplate(key).buildIndicators(() => 'id'))
    (i.measure, i.view, i.period),
];

void main() {
  test('templates are ordered by group, each with its period', () {
    expect(
      [for (final t in panelTemplates) (t.group, t.key, t.period)],
      [
        (TemplateGroup.direction, 'strategy', IndicatorPeriod.quarter),
        (TemplateGroup.management, 'weeklyReview', IndicatorPeriod.week),
        (TemplateGroup.dayToDay, 'operations', IndicatorPeriod.day),
        (TemplateGroup.subject, 'overview', IndicatorPeriod.week),
        (TemplateGroup.subject, 'reading', IndicatorPeriod.month),
        (TemplateGroup.subject, 'focusAndStudy', IndicatorPeriod.week),
        (TemplateGroup.subject, 'goals', IndicatorPeriod.month),
      ],
    );
  });

  test('every template builds valid indicators with their own ids', () {
    var id = 0;
    for (final template in panelTemplates) {
      final indicators = template.buildIndicators(() => '${id++}');
      expect(indicators.map((i) => i.id).toSet().length, indicators.length);
      IndicatorPanel(
        id: template.key,
        name: template.key,
        period: template.period,
        indicators: indicators,
      );
      for (final indicator in indicators) {
        expect(indicator.wide, requiresWideIndicator(indicator.view));
      }
    }
  });

  test('strategy follows goals and the quarter', () {
    expect(_contents('strategy'), [
      (IndicatorMeasure.goalsReached, _list, null),
      (IndicatorMeasure.goalsReached, _number, null),
      (IndicatorMeasure.completionRate, _bars, null),
      (IndicatorMeasure.trackedTime, _ranking, null),
      (IndicatorMeasure.completedTasks, _bars, IndicatorPeriod.year),
    ]);
  });

  test('weekly review looks at the week and what is waiting', () {
    expect(_contents('weeklyReview'), [
      (IndicatorMeasure.completionRate, _bars, null),
      (IndicatorMeasure.completedTasks, _number, null),
      (IndicatorMeasure.trackedTime, _bars, null),
      (IndicatorMeasure.completedTasks, _ranking, null),
      (IndicatorMeasure.overdueTasks, _ranking, null),
      (IndicatorMeasure.goalsReached, _list, null),
    ]);
  });

  test('operations works through the day', () {
    expect(_contents('operations'), [
      (IndicatorMeasure.openTasks, _number, null),
      (IndicatorMeasure.overdueTasks, _list, null),
      (IndicatorMeasure.completionRate, _progress, null),
      (IndicatorMeasure.completedTasks, _number, null),
      (IndicatorMeasure.trackedTime, _number, null),
      (IndicatorMeasure.completionRate, _progress, IndicatorPeriod.week),
    ]);
  });

  test('the templates by subject keep their indicators', () {
    expect(_contents('overview'), [
      (IndicatorMeasure.completedTasks, _number, null),
      (IndicatorMeasure.completionRate, _progress, null),
      (IndicatorMeasure.trackedTime, _number, null),
      (IndicatorMeasure.activeDays, _number, null),
      (IndicatorMeasure.trackedTime, _bars, null),
      (IndicatorMeasure.completedTasks, _ranking, null),
      (IndicatorMeasure.goalsReached, _list, null),
    ]);
    expect(
      [for (final c in _contents('reading')) c.$1],
      [
        IndicatorMeasure.field,
        IndicatorMeasure.trackedTime,
        IndicatorMeasure.sessions,
        IndicatorMeasure.activeDays,
        IndicatorMeasure.field,
        IndicatorMeasure.field,
      ],
    );
    expect(
      [for (final c in _contents('focusAndStudy')) c.$1],
      [
        IndicatorMeasure.trackedTime,
        IndicatorMeasure.sessions,
        IndicatorMeasure.activeDays,
        IndicatorMeasure.trackedTime,
        IndicatorMeasure.trackedTime,
        IndicatorMeasure.trackedTime,
      ],
    );
    expect(_contents('goals'), [
      (IndicatorMeasure.goalsReached, _number, null),
      (IndicatorMeasure.goalsReached, _list, null),
      (IndicatorMeasure.completedTasks, _number, null),
      (IndicatorMeasure.trackedTime, _number, null),
    ]);
  });

  test('reading uses built-in book and current-page identifiers', () {
    final book = builtinTaskTypes().singleWhere((t) => t.name == 'Book');
    final reading = panelTemplate('reading').buildIndicators(() => 'id');
    expect(reading.every((i) => i.source.id == book.id), isTrue);
    expect(
      reading
          .where((i) => i.measure == IndicatorMeasure.field)
          .every((i) => i.fieldId == 'currentPage' && i.fieldTypeId == book.id),
      isTrue,
    );
  });
}
