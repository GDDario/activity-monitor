import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'templates provide the specified measures in order with valid indicators',
    () {
      final expected = <String, List<IndicatorMeasure>>{
        'overview': [
          IndicatorMeasure.completedTasks,
          IndicatorMeasure.completionRate,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.activeDays,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.completedTasks,
          IndicatorMeasure.goalsReached,
        ],
        'reading': [
          IndicatorMeasure.field,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.sessions,
          IndicatorMeasure.activeDays,
          IndicatorMeasure.field,
          IndicatorMeasure.field,
        ],
        'focusAndStudy': [
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.sessions,
          IndicatorMeasure.activeDays,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.trackedTime,
        ],
        'goals': [
          IndicatorMeasure.goalsReached,
          IndicatorMeasure.goalsReached,
          IndicatorMeasure.completedTasks,
          IndicatorMeasure.trackedTime,
        ],
        'operations': [
          IndicatorMeasure.completionRate,
          IndicatorMeasure.completedTasks,
          IndicatorMeasure.trackedTime,
          IndicatorMeasure.completionRate,
          IndicatorMeasure.completedTasks,
          IndicatorMeasure.completedTasks,
        ],
      };
      var id = 0;
      expect(panelTemplates.map((t) => t.key), expected.keys);
      for (final template in panelTemplates) {
        final indicators = template.buildIndicators(() => '${id++}');
        expect(indicators.map((i) => i.measure), expected[template.key]);
        expect(indicators.map((i) => i.id).toSet().length, indicators.length);
      }
    },
  );
  test('reading uses built-in book and current-page identifiers', () {
    final book = builtinTaskTypes().singleWhere((t) => t.name == 'Book');
    final reading = panelTemplates
        .singleWhere((t) => t.key == 'reading')
        .buildIndicators(() => 'id');
    expect(reading.every((i) => i.source.id == book.id), isTrue);
    expect(
      reading
          .where((i) => i.measure == IndicatorMeasure.field)
          .every((i) => i.fieldId == 'currentPage' && i.fieldTypeId == book.id),
      isTrue,
    );
  });
  test('overview and operations show completion rates against their whole', () {
    final rates = [
      for (final template in [panelTemplates.first, panelTemplates.last])
        for (final indicator in template.buildIndicators(() => 'id'))
          if (indicator.measure == IndicatorMeasure.completionRate)
            indicator.view,
    ];
    expect(rates, List.filled(3, IndicatorView.progress));
  });

  test('goal lists and operation period overrides match the template', () {
    final overview = panelTemplates.first.buildIndicators(() => 'id');
    final goals = panelTemplates
        .singleWhere((t) => t.key == 'goals')
        .buildIndicators(() => 'id');
    final operations = panelTemplates.last.buildIndicators(() => 'id');
    expect(overview.last.view, IndicatorView.list);
    expect(goals[1].view, IndicatorView.list);
    expect(operations[3].period, IndicatorPeriod.month);
    expect(operations[4].period, IndicatorPeriod.week);
    expect(operations[5].period, IndicatorPeriod.month);
  });
}
