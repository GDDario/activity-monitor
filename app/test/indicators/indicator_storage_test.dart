import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/indicator_database.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';

import '../helpers/fake_goal_sources.dart';

IndicatorPanel _panel(
  String id, {
  String? name,
  List<Indicator> indicators = const [],
}) => IndicatorPanel(
  id: id,
  name: name ?? id,
  period: IndicatorPeriod.month,
  indicators: indicators,
);

Indicator _count(String id) => Indicator(
  id: id,
  measure: IndicatorMeasure.completedTasks,
  source: const IndicatorSource.everything(),
  view: IndicatorView.number,
);

Matcher _fails(String code) =>
    throwsA(isA<IndicatorFailure>().having((e) => e.code, 'code', code));

void main() {
  late String path;
  final now = DateTime.utc(2026, 12, 26, 12);

  IndicatorRepository open({
    Duration lockTimeout = const Duration(seconds: 5),
  }) {
    final repository = IndicatorRepository(
      IndicatorDatabase(path, lockTimeout: lockTimeout),
      clock: () => now,
    );
    addTearDown(repository.dispose);
    return repository;
  }

  T sql<T>(T Function(Database) run) {
    final db = sqlite3.open(path);
    try {
      return run(db);
    } finally {
      db.close();
    }
  }

  List<(String, int)> positions() => sql(
    (db) => [
      for (final row in db.select(
        'SELECT id,position FROM indicator_panels ORDER BY position',
      ))
        (row['id'] as String, row['position'] as int),
    ],
  );

  setUp(() {
    final root = Directory('../.scratches')..createSync(recursive: true);
    final dir = root.createTempSync('indicator-store-');
    addTearDown(() => dir.deleteSync(recursive: true));
    path = '${dir.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
  });

  test('a panel of the previous Operations stays as it was', () async {
    Indicator item(
      String id,
      IndicatorMeasure measure,
      IndicatorView view, [
      IndicatorPeriod? period,
    ]) => Indicator(
      id: id,
      measure: measure,
      source: const IndicatorSource.everything(),
      view: view,
      period: period,
      wide: requiresWideIndicator(view),
    );
    const rate = IndicatorMeasure.completionRate;
    const done = IndicatorMeasure.completedTasks;
    final indicators = [
      item('a', rate, IndicatorView.progress),
      item('b', done, IndicatorView.number),
      item('c', IndicatorMeasure.trackedTime, IndicatorView.number),
      item('d', rate, IndicatorView.progress, IndicatorPeriod.month),
      item('e', done, IndicatorView.overTime, IndicatorPeriod.week),
      item('f', done, IndicatorView.ranking, IndicatorPeriod.month),
    ];
    await open().savePanel(
      IndicatorPanel(
        id: 'operations',
        name: 'Operations',
        period: IndicatorPeriod.day,
        indicators: indicators,
      ),
    );

    initializeDatabaseAtPath(path);
    final kept = (await open().loadPanels()).single;

    expect(kept.name, 'Operations');
    expect(kept.period, IndicatorPeriod.day);
    expect(
      kept.indicators.map((i) => (i.id, i.measure, i.view, i.period, i.wide)),
      indicators.map((i) => (i.id, i.measure, i.view, i.period, i.wide)),
    );
  });

  test('the provider opens the initialized database', () async {
    final container = ProviderContainer(
      overrides: [
        databaseInitializationProvider.overrideWith((ref) async => path),
      ],
    );
    addTearDown(container.dispose);
    final repository = await container.read(indicatorRepositoryProvider.future);
    expect(await repository.loadPanels(), isEmpty);
  });

  test('undo restores ordered settings after reopening SQLite', () async {
    final repository = open();
    final field = Indicator(
      id: 'field',
      measure: IndicatorMeasure.field,
      source: const IndicatorSource.task('book'),
      fieldTypeId: 'reading',
      fieldId: 'pages',
      view: IndicatorView.overTime,
      period: IndicatorPeriod.week,
      wide: true,
      name: 'Pages',
    );
    await repository.savePanel(
      _panel('p', indicators: [_count('a'), field, _count('b')]),
    );
    final goals = FakeGoals();
    final logs = FakeLogs();
    final tasks = FakeCompletions();
    final model = IndicatorsViewModel(
      repository,
      LoadIndicators(
        logs,
        tasks,
        LoadGoalProgress(
          goals,
          logs,
          tasks,
          clock: () => now,
          calculate: calculateInline,
        ),
        clock: () => now,
        calculate: (input) async => calculateIndicators(input),
      ),
      newId: () => 'new',
    );
    addTearDown(() async {
      model.dispose();
      await goals.changed.close();
      await logs.changed.close();
      await tasks.dispose();
    });
    await model.load();
    final result = await model.removeIndicator('field');
    expect(result.error, isNull);
    expect(await model.undoRemoval(result.receipt!), isNull);
    final restored = (await open().loadPanels()).single;
    expect(restored.indicators.map((i) => i.id), ['a', 'field', 'b']);
    final item = restored.indicators[1];
    expect(
      (
        item.measure,
        item.source.kind,
        item.source.id,
        item.fieldTypeId,
        item.fieldId,
        item.view,
        item.period,
        item.wide,
        item.name,
      ),
      (
        field.measure,
        field.source.kind,
        field.source.id,
        field.fieldTypeId,
        field.fieldId,
        field.view,
        field.period,
        field.wide,
        field.name,
      ),
    );
    final second = await model.removeIndicator('field');
    final afterRemoval = (await repository.loadPanels()).single;
    await repository.savePanel(
      _panel('p', name: 'Newer', indicators: afterRemoval.indicators),
      expected: afterRemoval.revision,
    );
    expect(await model.undoRemoval(second.receipt!), 'conflict');
    final newer = (await open().loadPanels()).single;
    expect(newer.name, 'Newer');
    expect(newer.indicators.map((i) => i.id), ['a', 'b']);
  });

  test('a goal over the period survives reopening', () async {
    final goal = Indicator(
      id: 'goal',
      measure: IndicatorMeasure.goal,
      source: const IndicatorSource.goal('goal'),
      view: IndicatorView.overTime,
      wide: true,
    );
    await open().savePanel(_panel('p', indicators: [goal]));
    final saved = (await open().loadPanels()).single.indicators.single;
    expect((saved.view, saved.wide), (IndicatorView.overTime, true));
  });

  test('a completion rate over the period survives reopening', () async {
    final rate = Indicator(
      id: 'rate',
      measure: IndicatorMeasure.completionRate,
      source: const IndicatorSource.everything(),
      view: IndicatorView.overTime,
      wide: true,
    );
    await open().savePanel(_panel('p', indicators: [rate]));
    final saved = (await open().loadPanels()).single.indicators.single;
    expect(
      (saved.measure, saved.view),
      (IndicatorMeasure.completionRate, IndicatorView.overTime),
    );
  });

  test(
    'open and overdue indicators retain sources and views after reopening',
    () async {
      final indicators = [
        for (final measure in [
          IndicatorMeasure.openTasks,
          IndicatorMeasure.overdueTasks,
        ])
          for (final source in [
            const IndicatorSource.everything(),
            const IndicatorSource.type('type'),
            const IndicatorSource.task('task'),
          ])
            for (final view in viewsFor(measure, source))
              Indicator(
                id: '${measure.name}-${source.kind.name}-${view.name}',
                measure: measure,
                source: source,
                view: view,
                wide: requiresWideIndicator(view),
              ),
      ];
      await open().savePanel(_panel('outstanding', indicators: indicators));
      final stored = (await open().loadPanels()).single.indicators;
      expect(
        stored.map((i) => (i.measure, i.source, i.view, i.wide)),
        indicators.map((i) => (i.measure, i.source, i.view, i.wide)),
      );
    },
  );

  test(
    'a panel and its ordered indicator settings survive reopening',
    () async {
      final field = Indicator(
        id: 'field',
        measure: IndicatorMeasure.field,
        source: const IndicatorSource.task('missing-task'),
        fieldTypeId: 'book',
        fieldId: 'pages',
        view: IndicatorView.overTime,
        period: IndicatorPeriod.week,
        wide: true,
        name: ' Pages ',
      );
      await open().savePanel(
        _panel(
          'p',
          name: "Alex's panel 🧘",
          indicators: [field, _count('count')],
        ),
      );

      final panel = (await open().loadPanels()).single;
      expect(
        (panel.id, panel.name, panel.period, panel.revision),
        ('p', "Alex's panel 🧘", IndicatorPeriod.month, 0),
      );
      expect(
        panel.indicators.map(
          (i) => (
            i.id,
            i.measure,
            i.source.kind,
            i.source.id,
            i.fieldTypeId,
            i.fieldId,
            i.view,
            i.period,
            i.wide,
            i.name,
          ),
        ),
        [
          (
            'field',
            IndicatorMeasure.field,
            IndicatorSourceKind.task,
            'missing-task',
            'book',
            'pages',
            IndicatorView.overTime,
            IndicatorPeriod.week,
            true,
            'Pages',
          ),
          (
            'count',
            IndicatorMeasure.completedTasks,
            IndicatorSourceKind.everything,
            null,
            null,
            null,
            IndicatorView.number,
            null,
            false,
            null,
          ),
        ],
      );
    },
  );

  test('a goal shown as a number survives reopening', () async {
    final goal = Indicator(
      id: 'goal',
      measure: IndicatorMeasure.goal,
      source: const IndicatorSource.goal('books'),
      view: IndicatorView.number,
    );
    await open().savePanel(_panel('panel', indicators: [goal]));
    final stored = (await open().loadPanels()).single.indicators.single;
    expect(
      (stored.measure, stored.source, stored.view),
      (goal.measure, goal.source, IndicatorView.number),
    );
  });

  test('saving appends a new panel to the order', () async {
    final repository = open();
    await repository.savePanel(_panel('z'));
    await repository.savePanel(_panel('a'));
    expect((await repository.loadPanels()).map((p) => p.id), ['z', 'a']);
  });

  test(
    'saving replaces the whole indicator list in the supplied order',
    () async {
      final repository = open();
      final keep = _count('keep');
      await repository.savePanel(
        _panel('p', indicators: [_count('remove'), keep]),
      );
      await repository.savePanel(
        _panel('p', name: 'Updated', indicators: [keep, _count('add')]),
        expected: 0,
      );
      final panel = (await open().loadPanels()).single;
      expect((panel.name, panel.revision), ('Updated', 1));
      expect(panel.indicators.map((i) => i.id), ['keep', 'add']);
    },
  );

  test(
    'a failed replacement rolls back the name, revision and all indicators',
    () async {
      final repository = open();
      await repository.savePanel(_panel('p', indicators: [_count('original')]));
      await repository.savePanel(
        _panel('other', indicators: [_count('taken')]),
      );
      await expectLater(
        repository.savePanel(
          _panel(
            'p',
            name: 'Private name',
            indicators: [_count('new'), _count('taken')],
          ),
          expected: 0,
        ),
        _fails('validation'),
      );
      final panel = (await open().loadPanels()).first;
      expect(
        (panel.name, panel.revision, panel.indicators.single.id),
        ('p', 0, 'original'),
      );
    },
  );

  test('moving a panel keeps consecutive positions after reopening', () async {
    final repository = open();
    for (final id in ['a', 'b', 'c']) {
      await repository.savePanel(_panel(id));
    }
    await repository.movePanel('a', 2, 0);
    expect(positions(), [('b', 0), ('c', 1), ('a', 2)]);
    expect((await open().loadPanels()).map((p) => p.id), ['b', 'c', 'a']);
  });

  test('deleting a panel closes the gap in positions', () async {
    final repository = open();
    for (final id in ['a', 'b', 'c']) {
      await repository.savePanel(_panel(id));
    }
    await repository.deletePanel('b', 0);
    expect(positions(), [('a', 0), ('c', 1)]);
  });

  test('deleting a panel preserves its recorded source activity', () async {
    sql(
      (db) => db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES ('task','Walk','2026-12-26')",
      ),
    );
    final repository = open();
    await repository.savePanel(
      _panel(
        'p',
        indicators: [
          Indicator(
            id: 'i',
            measure: IndicatorMeasure.trackedTime,
            source: const IndicatorSource.task('task'),
            view: IndicatorView.number,
          ),
        ],
      ),
    );
    await repository.deletePanel('p', 0);
    expect(sql((db) => db.select('SELECT id FROM tasks').single['id']), 'task');
  });

  for (final action in ['save', 'move', 'delete']) {
    Future<void> mutate(IndicatorRepository repository, int revision) =>
        switch (action) {
          'save' => repository.savePanel(_panel('p'), expected: revision),
          'move' => repository.movePanel('p', 1, revision),
          _ => repository.deletePanel('p', revision),
        };

    test('$action rejects a stale revision', () async {
      final repository = open();
      await repository.savePanel(_panel('p'));
      await repository.savePanel(_panel('p', name: 'Newer'), expected: 0);
      await expectLater(mutate(open(), 0), _fails('conflict'));
    });

    test('$action reports a missing panel', () async {
      await expectLater(mutate(open(), 0), _fails('notFound'));
    });
  }

  test('a move advances the revision of the moved panel', () async {
    final repository = open();
    await repository.savePanel(_panel('a'));
    await repository.savePanel(_panel('b'));
    await repository.movePanel('b', -1, 0);
    await expectLater(repository.deletePanel('b', 0), _fails('conflict'));
  });

  test('an out-of-range move reports validation', () async {
    final repository = open();
    await repository.savePanel(_panel('p'));
    await expectLater(repository.movePanel('p', -1, 0), _fails('validation'));
  });

  test('creating with an existing panel id reports conflict', () async {
    final repository = open();
    await repository.savePanel(_panel('p'));
    await expectLater(repository.savePanel(_panel('p')), _fails('conflict'));
  });

  test('concurrent creates cannot exceed 30 panels', () async {
    final repository = open();
    for (var i = 0; i < 29; i++) {
      await repository.savePanel(_panel('p$i'));
    }
    Future<String> create(String id) => open()
        .savePanel(_panel(id))
        .then((_) => 'saved')
        .onError<IndicatorFailure>((e, _) => e.code);
    expect(
      await Future.wait([create('a'), create('b')]),
      unorderedEquals(['saved', 'validation']),
    );
    expect(await repository.loadPanels(), hasLength(30));
  });

  test('a missing database is unavailable', () async {
    File(path).deleteSync();
    await expectLater(open().loadPanels(), _fails('storageUnavailable'));
  });

  test(
    'a stored indicator that cannot be presented makes the panel unavailable',
    () async {
      final repository = open();
      await repository.savePanel(_panel('p', indicators: [_count('i')]));
      sql((db) => db.execute("UPDATE indicators SET view = 'list', wide = 1"));
      await expectLater(repository.loadPanels(), _fails('storageUnavailable'));
    },
  );

  test('a stored tag source is read back', () async {
    final repository = open();
    await repository.savePanel(_panel('p', indicators: [_count('i')]));
    sql(
      (db) => db.execute(
        "UPDATE indicators SET source_kind = 'tag', source_id = 'tag'",
      ),
    );
    final panel = (await repository.loadPanels()).single;
    expect(panel.indicators.single.source, const IndicatorSource.tag('tag'));
  });

  test('a locked database reports an unavailable write without exposing the panel name', () async {
    final db = sqlite3.open(path);
    addTearDown(db.close);
    db.execute('BEGIN IMMEDIATE');
    final repository = open(lockTimeout: const Duration(milliseconds: 25));
    try {
      await repository.savePanel(_panel('p', name: 'Private name'));
      fail('Expected unavailable storage');
    } on IndicatorFailure catch (failure) {
      expect(failure.code, 'storageUnavailable');
      expect(failure.toString(), isNot(contains('Private name')));
    }
  });

  test('changes announce successful writes and omit rejected writes', () async {
    final repository = open();
    final changes = repository.changes.toList();
    await repository.savePanel(_panel('a'));
    await repository.savePanel(_panel('b'));
    await expectLater(repository.deletePanel('a', 1), _fails('conflict'));
    await repository.movePanel('a', 1, 0);
    await repository.deletePanel('a', 1);
    await repository.dispose();
    expect(await changes, ['a', 'b', 'a', 'a']);
  });
}
