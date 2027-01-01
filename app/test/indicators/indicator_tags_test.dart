import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/indicator_database.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/task_occurrence.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';

import '../helpers/fake_goal_sources.dart';

/// The measures a tag may be the source of.
const _tagged = [
  IndicatorMeasure.completedTasks,
  IndicatorMeasure.completionRate,
  IndicatorMeasure.trackedTime,
  IndicatorMeasure.sessions,
  IndicatorMeasure.activeDays,
  IndicatorMeasure.openTasks,
  IndicatorMeasure.overdueTasks,
];

/// January 2027; the 20th is a Wednesday and the week starts on the 17th.
LocalDate _day(int day) => LocalDate(2027, 1, day);

final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);

Indicator _indicator(
  IndicatorMeasure measure,
  IndicatorSource source, {
  IndicatorView view = IndicatorView.number,
}) => Indicator(
  id: '${measure.name}-${source.id}-${view.name}',
  measure: measure,
  source: source,
  view: view,
  wide: requiresWideIndicator(view),
);

OccurrenceSlot _slot(String task, int day, {bool completed = false}) => (
  taskId: TaskId(task),
  scheduledDate: _day(day),
  effectiveDate: _day(day),
  completed: completed,
  deleted: false,
);

/// A study task and a book with the tag `acme`, the first also with `home`, and
/// a task without tags. Each was done on Monday of this and of last week, is
/// missed on Tuesday, is planned on Thursday and has hours of its own.
IndicatorCalculation _input(
  List<Indicator> indicators, {
  int today = 20,
  Map<String, String> names = const {'acme': 'Acme', 'home': 'Home', 'x': 'X'},
}) => IndicatorCalculation(
  indicators: indicators,
  viewed: IndicatorPeriod.week,
  today: _day(today),
  currentDay: _day(20),
  isPast: today < 20,
  startOfDay: utcStartOfDay,
  detailed: true,
  types: [studyType(), _book],
  tasks: [
    (id: 'algebra', title: 'algebra', setup: TrackingSetup(type: studyType())),
    (id: 'novel', title: 'novel', setup: TrackingSetup(type: _book)),
    (id: 'essay', title: 'essay', setup: TrackingSetup(type: studyType())),
  ],
  tags: (
    names: names,
    byTask: const {
      'algebra': {'acme', 'home'},
      'novel': {'acme'},
    },
  ),
  logs: [
    for (final (task, hours) in [('algebra', 1), ('novel', 2), ('essay', 4)])
      for (final day in [11, 18])
        studyLog('$task-$day', _day(day), taskId: task, hours: hours),
  ],
  slots: [
    for (final task in ['algebra', 'novel', 'essay']) ...[
      _slot(task, 11, completed: true),
      _slot(task, 18, completed: true),
      _slot(task, 19),
      _slot(task, 21),
    ],
  ],
);

IndicatorReading _read(
  IndicatorMeasure measure,
  IndicatorSource source, {
  int today = 20,
  IndicatorView view = IndicatorView.number,
}) => calculateIndicators(
  _input([_indicator(measure, source, view: view)], today: today),
).single;

void main() {
  test('a tag is accepted by the measures that count tasks', () {
    const source = IndicatorSource.tag('acme');
    for (final measure in _tagged) {
      expect(_indicator(measure, source).source, source);
    }
    for (final measure in [
      IndicatorMeasure.field,
      IndicatorMeasure.goalsReached,
      IndicatorMeasure.goal,
    ]) {
      expect(
        () => Indicator(
          id: 'i',
          measure: measure,
          source: source,
          view: IndicatorView.number,
          fieldTypeId: measure == IndicatorMeasure.field ? 'book' : null,
          fieldId: measure == IndicatorMeasure.field ? 'pages' : null,
        ),
        throwsA(
          isA<IndicatorValidationException>().having(
            (e) => e.fields['source'],
            'source',
            'invalid',
          ),
        ),
      );
    }
    expect(
      viewsFor(IndicatorMeasure.trackedTime, source),
      contains(IndicatorView.ranking),
    );
  });

  // Values of each measure for one task with the tag, and the same for another
  // and for a third: a tag adds up its tasks, whatever their types.
  for (final (measure, acme, home, everything) in [
    (IndicatorMeasure.completedTasks, 2.0, 1.0, 3.0),
    (IndicatorMeasure.completionRate, .5, .5, .5),
    (IndicatorMeasure.trackedTime, 3 * 3600.0, 3600.0, 7 * 3600.0),
    (IndicatorMeasure.sessions, 2.0, 1.0, 3.0),
    (IndicatorMeasure.activeDays, 1.0, 1.0, 1.0),
    (IndicatorMeasure.openTasks, 2.0, 1.0, 3.0),
    (IndicatorMeasure.overdueTasks, 2.0, 1.0, 3.0),
  ]) {
    test('${measure.name} counts the tasks with the tag', () {
      expect(_read(measure, const IndicatorSource.tag('acme')).value, acme);
      expect(_read(measure, const IndicatorSource.tag('home')).value, home);
      expect(
        _read(measure, const IndicatorSource.everything()).value,
        everything,
      );
    });

    test('${measure.name} rows of a tag are of its tasks', () {
      final reading = _read(measure, const IndicatorSource.tag('acme'));
      expect(
        {
          for (final row in reading.rows)
            switch (row) {
              IndicatorTaskRow(:final taskId) => taskId,
              IndicatorOccurrenceRow(:final taskId) => taskId,
              IndicatorGoalRow() => '',
            },
        },
        {'algebra', 'novel'},
      );
    });
  }

  test('current tags count in past periods too', () {
    const source = IndicatorSource.tag('acme');
    expect(_read(IndicatorMeasure.completedTasks, source, today: 16).value, 2);
    expect(
      _read(IndicatorMeasure.trackedTime, source, today: 16).value,
      3 * 3600,
    );
  });

  test('a ranking over a tag is by task', () {
    final reading = _read(
      IndicatorMeasure.trackedTime,
      const IndicatorSource.tag('acme'),
      view: IndicatorView.ranking,
    );
    expect(
      [for (final entry in reading.entries) (entry.id, entry.value)],
      [('novel', 7200.0), ('algebra', 3600.0)],
    );
    expect(reading.sourceName, 'Acme');
  });

  test('a tag on no task is empty, and one without a name is missing', () {
    const unused = IndicatorSource.tag('x');
    expect(_read(IndicatorMeasure.completedTasks, unused).value, 0);
    expect(
      _read(IndicatorMeasure.completionRate, unused).status,
      IndicatorStatus.nothingPlanned,
    );
    final gone = _read(
      IndicatorMeasure.completedTasks,
      const IndicatorSource.tag('gone'),
    );
    expect(gone.status, IndicatorStatus.sourceMissing);
    expect(gone.missingSource, IndicatorMissingSource.tag);
  });

  group('stored tags', () {
    late String path;

    void sql(String statement) {
      final db = sqlite3.open(path);
      try {
        db.execute('PRAGMA foreign_keys=ON');
        db.execute(statement);
      } finally {
        db.close();
      }
    }

    setUp(() {
      final root = Directory('../.scratches')..createSync(recursive: true);
      final dir = root.createTempSync('indicator-tags-');
      addTearDown(() => dir.deleteSync(recursive: true));
      path = '${dir.path}/activity_monitor.db';
      initializeDatabaseAtPath(path);
      sql(
        "INSERT INTO tasks (id, title, start_date) VALUES ('a', 'Algebra', '2027-01-18'), ('b', 'Budget', '2027-01-18')",
      );
      sql(
        "INSERT INTO tags (id, name, normalized_name) VALUES ('z', 'Zeta', 'zeta'), ('c', 'Acme', 'acme'), ('u', 'Unused', 'unused')",
      );
      sql(
        "INSERT INTO task_tags (task_id, tag_id) VALUES ('a', 'c'), ('a', 'z'), ('b', 'c')",
      );
      sql(
        "INSERT INTO task_occurrences (id, task_id, scheduled_date, effective_date, completed) VALUES ('a1', 'a', '2027-01-18', '2027-01-18', 1), ('b1', 'b', '2027-01-18', '2027-01-18', 1)",
      );
    });

    TrackingRepository tracking() {
      final repository = TrackingRepository(TrackingDatabase(path));
      addTearDown(repository.dispose);
      return repository;
    }

    LoadIndicators loader() {
      final logs = tracking();
      final tasks = LocalTaskRepository(TaskDatabase(path: path));
      addTearDown(tasks.dispose);
      DateTime clock() => DateTime(2027, 1, 20, 12);
      return LoadIndicators(
        logs,
        tasks,
        LoadGoalProgress(FakeGoals(), logs, tasks, clock: clock),
        clock: clock,
        calculate: (input) async => calculateIndicators(input),
      );
    }

    test('are read with the tasks, by name', () async {
      final (:tasks, :tags) = await tracking().loadTaggedTasks();
      expect([for (final task in tasks) task.id], ['a', 'b']);
      expect(tags.names.values, ['Acme', 'Unused', 'Zeta']);
      expect(tags.byTask, {
        'a': {'c', 'z'},
        'b': {'c'},
      });
    });

    test('keep an indicator through a rename, until deleted', () async {
      final repository = IndicatorRepository(
        IndicatorDatabase(path),
        clock: () => DateTime.utc(2027, 1, 20),
      );
      addTearDown(repository.dispose);
      await repository.savePanel(
        IndicatorPanel(
          id: 'p',
          name: 'Panel',
          period: IndicatorPeriod.week,
          indicators: [
            _indicator(
              IndicatorMeasure.completedTasks,
              const IndicatorSource.tag('c'),
            ),
          ],
        ),
      );
      final indicators = (await repository.loadPanels()).single.indicators;
      expect(indicators.single.source, const IndicatorSource.tag('c'));
      Future<IndicatorReading> read() async => (await loader().execute(
        indicators,
        IndicatorPeriod.week,
      )).readings.single;

      expect((await read()).value, 2);
      sql("UPDATE tags SET name='Apex', normalized_name='apex' WHERE id='c'");
      final renamed = await read();
      expect((renamed.value, renamed.sourceName), (2, 'Apex'));
      sql("DELETE FROM task_tags WHERE tag_id='c'");
      final unused = await read();
      expect((unused.value, unused.status), (0, IndicatorStatus.ready));
      sql("DELETE FROM tags WHERE id='c'");
      expect((await read()).missingSource, IndicatorMissingSource.tag);
    });

    test('in use are offered by the editor, with the chosen one', () async {
      IndicatorEditorViewModel editor(String? chosen) {
        final model = IndicatorEditorViewModel(
          loader(),
          id: 'i',
          panelPeriod: IndicatorPeriod.week,
          viewedPeriod: IndicatorPeriod.week,
          original: chosen == null
              ? null
              : _indicator(
                  IndicatorMeasure.completedTasks,
                  IndicatorSource.tag(chosen),
                ),
        );
        addTearDown(model.dispose);
        return model;
      }

      List<String?> tags(IndicatorEditorViewModel model) => [
        for (final source in model.sources)
          if (source.kind == IndicatorSourceKind.tag) source.id,
      ];

      final fresh = editor(null);
      await fresh.load();
      expect(tags(fresh), ['c', 'z']);
      expect(fresh.sources.last.kind, IndicatorSourceKind.tag);

      final unused = editor('u');
      await unused.load();
      expect(tags(unused), ['u', 'c', 'z']..sort(_byName));
      unused.setMeasure(
        unused.measures.singleWhere(
          (choice) => choice.measure == IndicatorMeasure.trackedTime,
        ),
      );
      expect(unused.source, const IndicatorSource.tag('u'));

      final gone = editor('gone');
      await gone.load();
      expect(tags(gone), ['c', 'z', 'gone']);

      unused.setMeasure(
        unused.measures.singleWhere(
          (choice) => choice.measure == IndicatorMeasure.goalsReached,
        ),
      );
      expect(tags(unused), isEmpty);
    });
  });
}

/// Acme, Unused, Zeta.
int _byName(String? a, String? b) => 'cuz'.indexOf(a!) - 'cuz'.indexOf(b!);
