import 'package:app/domain/models/indicator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('open and overdue allow number, ranking and wide list', () {
    for (final name in ['openTasks', 'overdueTasks']) {
      final measure = IndicatorMeasure.values.byName(name);
      expect(viewsFor(measure, const IndicatorSource.everything()), {
        IndicatorView.number,
        IndicatorView.ranking,
        IndicatorView.list,
      });
      expect(viewsFor(measure, const IndicatorSource.task('t')), {
        IndicatorView.number,
        IndicatorView.list,
      });
      expect(
        () => Indicator(
          id: 'i',
          measure: measure,
          source: const IndicatorSource.everything(),
          view: IndicatorView.list,
        ),
        throwsA(isA<IndicatorValidationException>()),
      );
    }
  });
  Indicator make({
    String id = 'i',
    IndicatorMeasure measure = IndicatorMeasure.completedTasks,
    IndicatorSource source = const IndicatorSource.everything(),
    IndicatorView view = IndicatorView.number,
    bool wide = false,
    String? name,
    String? fieldTypeId,
    String? fieldId,
    IndicatorPeriod? period,
  }) => Indicator(
    id: id,
    measure: measure,
    source: source,
    view: view,
    wide: wide,
    name: name,
    fieldTypeId: fieldTypeId,
    fieldId: fieldId,
    period: period,
  );
  test(
    'names are trimmed',
    () => expect(make(name: '  Hello  ').name, 'Hello'),
  );
  test(
    'blank names report the name field',
    () => expect(
      () => make(name: ' '),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['name'],
          'name',
          'invalid',
        ),
      ),
    ),
  );
  test(
    'field measures require a field and type source',
    () => expect(
      () => make(measure: IndicatorMeasure.field),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields.keys,
          'fields',
          containsAll(['source', 'fieldTypeId', 'fieldId']),
        ),
      ),
    ),
  );
  test(
    'non field measures reject field identifiers',
    () => expect(
      () => make(fieldId: 'x'),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['fieldId'],
          'fieldId',
          'notAllowed',
        ),
      ),
    ),
  );
  test(
    'ranking excludes a single task',
    () => expect(
      () => make(
        source: const IndicatorSource.task('t'),
        view: IndicatorView.ranking,
        wide: true,
      ),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['view'],
          'view',
          'invalid',
        ),
      ),
    ),
  );
  test(
    'wide views require wide size',
    () => expect(
      () => make(view: IndicatorView.ranking),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['wide'],
          'wide',
          'required',
        ),
      ),
    ),
  );
  test(
    'daily over time is invalid',
    () => expect(
      () => make(
        view: IndicatorView.overTime,
        wide: true,
        period: IndicatorPeriod.day,
      ),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['period'],
          'period',
          'invalid',
        ),
      ),
    ),
  );
  test(
    'panel rejects more than 24 indicators',
    () => expect(
      () => IndicatorPanel(
        id: 'p',
        name: 'Panel',
        period: IndicatorPeriod.week,
        indicators: List.generate(25, (_) => make()),
      ),
      throwsA(
        isA<IndicatorValidationException>().having(
          (e) => e.fields['indicators'],
          'indicators',
          'tooMany',
        ),
      ),
    ),
  );
  const sources = [
    IndicatorSource.everything(),
    IndicatorSource.type('type'),
    IndicatorSource.task('task'),
    IndicatorSource.goal('goal'),
  ];
  const number = IndicatorView.number;
  const overTime = IndicatorView.overTime;
  const progress = IndicatorView.progress;
  const ranking = IndicatorView.ranking;
  const list = IndicatorView.list;
  const activitySources = {
    IndicatorSourceKind.everything,
    IndicatorSourceKind.type,
    IndicatorSourceKind.task,
  };
  const viewsAndSources = {
    IndicatorMeasure.completedTasks: (
      {number, overTime, ranking},
      activitySources,
    ),
    IndicatorMeasure.completionRate: (
      {number, overTime, progress},
      activitySources,
    ),
    IndicatorMeasure.trackedTime: (
      {number, overTime, ranking},
      activitySources,
    ),
    IndicatorMeasure.sessions: ({number, overTime, ranking}, activitySources),
    IndicatorMeasure.activeDays: ({number}, activitySources),
    IndicatorMeasure.openTasks: ({number, ranking, list}, activitySources),
    IndicatorMeasure.overdueTasks: ({number, ranking, list}, activitySources),
    IndicatorMeasure.field: (
      {number, overTime, ranking},
      {IndicatorSourceKind.type, IndicatorSourceKind.task},
    ),
    IndicatorMeasure.goalsReached: (
      {number, progress, list},
      {IndicatorSourceKind.everything},
    ),
    IndicatorMeasure.goal: (
      {number, overTime, progress},
      {IndicatorSourceKind.goal},
    ),
  };

  for (final measure in IndicatorMeasure.values) {
    final (views, accepted) = viewsAndSources[measure]!;
    for (final source in sources) {
      test('${measure.name} views for ${source.kind.name}', () {
        expect(viewsFor(measure, source), {
          for (final view in views)
            if (view != ranking || source.kind != IndicatorSourceKind.task)
              view,
        });
      });
      final allowed = accepted.contains(source.kind);
      test(
        '${measure.name} ${allowed ? 'accepts' : 'refuses'} ${source.kind.name}',
        () {
          Indicator build() => make(
            measure: measure,
            source: source,
            view: views.first,
            fieldTypeId: measure == IndicatorMeasure.field ? 'type' : null,
            fieldId: measure == IndicatorMeasure.field ? 'field' : null,
          );
          if (allowed) {
            expect(build().source, source);
          } else {
            expect(build, throwsA(_invalid('source', 'invalid')));
          }
        },
      );
    }
  }

  for (final (description, id) in [('missing', null), ('blank', ' \u2003')]) {
    test('a task source refuses a $description id', () {
      expect(
        () => make(source: IndicatorSource.task(id)),
        throwsA(_invalid('source', 'invalid')),
      );
    });
  }

  test('a type source refuses a field of another type', () {
    expect(
      () => make(
        measure: IndicatorMeasure.field,
        source: const IndicatorSource.type('type'),
        fieldTypeId: 'another-type',
        fieldId: 'field',
      ),
      throwsA(_invalid('source', 'invalid')),
    );
  });

  for (final (measure, view) in [
    (IndicatorMeasure.completedTasks, overTime),
    (IndicatorMeasure.goalsReached, list),
  ]) {
    test('${view.name} requires wide size', () {
      expect(
        () => make(measure: measure, view: view),
        throwsA(_invalid('wide', 'required')),
      );
    });
  }

  IndicatorPanel panel({
    String name = 'Panel',
    List<Indicator> indicators = const [],
  }) => IndicatorPanel(
    id: 'p',
    name: name,
    period: IndicatorPeriod.week,
    indicators: indicators,
  );

  test('a panel accepts exactly 24 distinct indicators', () {
    final indicators = List.generate(24, (i) => make(id: 'i-$i'));
    expect(panel(indicators: indicators).indicators, indicators);
  });

  test('a panel refuses a repeated indicator id', () {
    expect(
      () => panel(indicators: [make(), make()]),
      throwsA(_invalid('indicators', 'duplicate')),
    );
  });

  for (final (description, name) in [
    ('blank', ' \u2003'),
    ('61 characters', 'x' * 61),
  ]) {
    test('a panel refuses a name with $description', () {
      expect(() => panel(name: name), throwsA(_invalid('name', 'invalid')));
    });
  }

  test('a panel keeps a snapshot of its input indicators', () {
    final input = [make()];
    final stored = panel(indicators: input);
    input.clear();
    expect(stored.indicators, hasLength(1));
  });

  test('a panel exposes an unmodifiable indicator list', () {
    expect(() => panel().indicators.add(make()), throwsUnsupportedError);
  });
}

Matcher _invalid(String field, String code) =>
    isA<IndicatorValidationException>().having(
      (e) => e.fields[field],
      field,
      code,
    );
