import 'package:app/domain/models/task.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/goal_database.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';

// 2027-01-07 is a Thursday; its week starts on Sunday 2027-01-03.
final _thursday = LocalDate(2027, 1, 7);
final _sunday = LocalDate(2027, 1, 3);

class _Store {
  _Store(this.path);
  final String path;
  var _ids = 0;
  var now = DateTime.utc(2027, 1, 7, 12);

  /// A new repository over the same file, as after a restart.
  GoalRepository open() {
    final repository = GoalRepository(
      GoalDatabase(path),
      newId: () => 'pause-${++_ids}',
      clock: () => now,
    );
    addTearDown(repository.dispose);
    return repository;
  }

  T sql<T>(T Function(Database db) action) {
    final db = sqlite3.open(path);
    try {
      db.execute('PRAGMA foreign_keys=ON');
      return action(db);
    } finally {
      db.close();
    }
  }

  /// Every stored goal row, to show that a rejected change stored nothing.
  Map<String, List<Map<String, Object?>>> rows() => sql(
    (db) => {
      for (final table in [
        'goals',
        'goal_tasks',
        'goal_targets',
        'goal_breaks',
      ])
        table: [
          for (final row in db.select('SELECT * FROM $table ORDER BY rowid'))
            Map<String, Object?>.from(row),
        ],
    },
  );
}

Future<_Store> _store() async {
  final directory = await Directory('../.scratches').createTemp('goals-');
  addTearDown(() => directory.delete(recursive: true));
  final store = _Store('${directory.path}/activity_monitor.db');
  initializeDatabaseAtPath(store.path);
  store.sql((db) {
    for (final id in ['study', 'reading']) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES (?,?,'2027-01-01')",
        [id, id],
      );
    }
  });
  return store;
}

Goal _goal({
  String id = 'goal',
  String title = 'English',
  String? description,
  GoalMeasure measure = const GoalMeasure(GoalMeasureKind.time),
  GoalCadence cadence = GoalCadence.week,
  LocalDate? endDate,
  GoalState state = GoalState.active,
  int revision = 0,
  List<GoalTaskLink>? tasks,
  List<GoalTarget>? targets,
  List<GoalBreak> breaks = const [],
}) => Goal(
  id: GoalId(id),
  title: title,
  description: description,
  measure: measure,
  cadence: cadence,
  startDate: _thursday,
  endDate: endDate,
  state: state,
  revision: revision,
  tasks: tasks ?? [GoalTaskLink(TaskId('study'))],
  targets: targets ?? [GoalTarget(_thursday, 9000)],
  breaks: breaks,
);

Matcher _fails(String code, [Map<String, String> fields = const {}]) => throwsA(
  isA<GoalFailure>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.fields, 'fields', fields),
);

/// 'saved', or the text a [GoalFailure] shows in logs and test output.
Future<String> _outcome(Future<void> operation) =>
    operation.then((_) => 'saved').onError<GoalFailure>((e, _) => e.toString());

List<String> _linked(Goal goal) => [for (final t in goal.tasks) t.taskId.value];

List<(GoalBreakKind, LocalDate, LocalDate?)> _breaks(Goal goal) => [
  for (final b in goal.breaks) (b.kind, b.from, b.until),
];

void main() {
  test('stores type sources and new goal kinds', () async {
    final repository = (await _store()).open();
    for (final kind in [
      GoalMeasureKind.completionRate,
      GoalMeasureKind.level,
      GoalMeasureKind.finishedTasks,
    ]) {
      final level = kind == GoalMeasureKind.level;
      final goal = Goal(
        id: GoalId(kind.name),
        title: kind.name,
        measure: GoalMeasure(
          kind,
          unit: level ? 'kg' : null,
          reading: level ? GoalReading.best : null,
        ),
        cadence: GoalCadence.week,
        startDate: _thursday,
        sourceTypeId: level ? null : 'type',
        tasks: level ? [GoalTaskLink(TaskId('study'), metricId: 'weight')] : [],
        targets: [GoalTarget(_thursday, 1)],
      );
      await repository.saveGoal(goal);
      final loaded = await repository.loadGoal(goal.id);
      expect(loaded.measure.kind, kind);
      expect(loaded.measure.reading, goal.measure.reading);
      expect(loaded.sourceTypeId, goal.sourceTypeId);
    }
  });

  test('new kinds retain both supported source choices', () async {
    final store = await _store();
    for (final kind in [
      GoalMeasureKind.completionRate,
      GoalMeasureKind.finishedTasks,
    ]) {
      for (final byType in [false, true]) {
        final goal = Goal(
          id: GoalId('${kind.name}-$byType'),
          title: kind.name,
          measure: GoalMeasure(kind),
          cadence: GoalCadence.week,
          startDate: _thursday,
          sourceTypeId: byType ? 'type' : null,
          tasks: byType ? [] : [GoalTaskLink(TaskId('study'))],
          targets: [GoalTarget(_thursday, 2)],
        );
        await store.open().saveGoal(goal);
        final loaded = await store.open().loadGoal(goal.id);
        expect(loaded.measure.kind, kind);
        expect(loaded.sourceTypeId, goal.sourceTypeId);
        expect(loaded.tasks.length, goal.tasks.length);
      }
    }
    for (final reading in GoalReading.values) {
      for (final direction in GoalDirection.values) {
        final goal = Goal(
          id: GoalId('${reading.name}-${direction.name}'),
          title: 'Level',
          measure: GoalMeasure(
            GoalMeasureKind.level,
            unit: 'kg',
            reading: reading,
            direction: direction,
          ),
          cadence: GoalCadence.week,
          startDate: _thursday,
          tasks: [GoalTaskLink(TaskId('study'), metricId: 'weight')],
          targets: [GoalTarget(_thursday, 2)],
        );
        await store.open().saveGoal(goal);
        final loaded = await store.open().loadGoal(goal.id);
        expect(loaded.measure.reading, reading);
        expect(loaded.measure.direction, direction);
        expect(loaded.tasks.single.metricId, 'weight');
      }
    }
  });

  test('each additive measure retains its type source', () async {
    final store = await _store();
    for (final kind in [
      GoalMeasureKind.time,
      GoalMeasureKind.sessions,
      GoalMeasureKind.activeDays,
      GoalMeasureKind.occurrences,
      GoalMeasureKind.metric,
    ]) {
      final metric = kind == GoalMeasureKind.metric;
      final goal = Goal(
        id: GoalId('type-${kind.name}'),
        title: kind.name,
        measure: GoalMeasure(
          kind,
          unit: metric ? 'kg' : null,
          direction: GoalDirection.atMost,
        ),
        cadence: GoalCadence.week,
        startDate: _thursday,
        sourceTypeId: 'type',
        sourceFieldId: metric ? 'weight' : null,
        tasks: [],
        targets: [GoalTarget(_thursday, 2)],
      );
      await store.open().saveGoal(goal);
      final loaded = await store.open().loadGoal(goal.id);
      expect(loaded.sourceTypeId, 'type');
      expect(loaded.sourceFieldId, metric ? 'weight' : null);
      expect(loaded.measure.direction, GoalDirection.atMost);
    }
  });

  test('refuses linking a task to a type source', () async {
    final repository = (await _store()).open();
    final goal = Goal(
      id: GoalId('type-goal'),
      title: 'Type goal',
      measure: const GoalMeasure(
        GoalMeasureKind.metric,
        unit: 'kg',
        direction: GoalDirection.atMost,
      ),
      cadence: GoalCadence.week,
      startDate: _thursday,
      sourceTypeId: 'type',
      sourceFieldId: 'weight',
      tasks: [],
      targets: [GoalTarget(_thursday, 1)],
    );
    await repository.saveGoal(goal);
    final loaded = await repository.loadGoal(goal.id);
    expect(loaded.sourceFieldId, 'weight');
    expect(loaded.measure.direction, GoalDirection.atMost);
    await expectLater(
      repository.link(goal.id, TaskId('study'), metricId: 'weight'),
      throwsA(isA<GoalFailure>().having((e) => e.code, 'code', 'validation')),
    );
    expect((await repository.loadGoal(goal.id)).tasks, isEmpty);
  });
  test(
    'new linked task rolls back with goal links and retries atomically',
    () async {
      final store = await _store();
      final repo = store.open();
      var i = 0;
      final draft = TaskDraft.newTask(
        date: _thursday,
        newId: () => 'fresh-${++i}',
      ).copyWith(title: 'New activity');
      final link = GoalTaskLink(draft.taskId);
      final bad = _goal(tasks: [link, GoalTaskLink(TaskId('missing'))]);
      await expectLater(
        repo.saveGoal(bad, newTasks: [draft]),
        throwsA(isA<GoalFailure>()),
      );
      expect(
        store.sql(
          (db) => db.select("SELECT * FROM tasks WHERE title='New activity'"),
        ),
        isEmpty,
      );
      await repo.saveGoal(_goal(tasks: [link]), newTasks: [draft]);
      expect(
        (await store.open().loadGoals()).single.tasks.single.taskId,
        draft.taskId,
      );
      expect(
        store.sql(
          (db) => db.select("SELECT * FROM task_occurrences WHERE task_id=?", [
            draft.taskId.value,
          ]),
        ),
        hasLength(1),
      );
    },
  );
  group('save and load', () {
    test('a goal with links, targets, and breaks survives restart', () async {
      final store = await _store();
      await store.open().saveGoal(
        _goal(
          title: 'Pages',
          description: 'Read every week',
          measure: const GoalMeasure(GoalMeasureKind.metric, unit: ''),
          cadence: GoalCadence.fixed,
          endDate: LocalDate(2027, 12, 31),
          tasks: [
            GoalTaskLink(TaskId('study'), metricId: 'pages'),
            GoalTaskLink(TaskId('reading'), metricId: 'current-page'),
          ],
          targets: [GoalTarget(_thursday, 12.5)],
          breaks: [
            GoalBreak(
              id: 'vacation',
              kind: GoalBreakKind.manual,
              from: LocalDate(2027, 7, 1),
              until: LocalDate(2027, 7, 14),
            ),
          ],
        ),
      );

      final goal = await store.open().loadGoal(GoalId('goal'));

      expect(goal.title.value, 'Pages');
      expect(goal.description, 'Read every week');
      expect(goal.measure.kind, GoalMeasureKind.metric);
      expect(goal.measure.unit, '');
      expect(goal.cadence, GoalCadence.fixed);
      expect(goal.startDate, _thursday);
      expect(goal.endDate, LocalDate(2027, 12, 31));
      expect(goal.state, GoalState.active);
      expect(goal.revision, 0);
      expect(goal.tasks.map((t) => (t.taskId.value, t.metricId)), [
        ('study', 'pages'),
        ('reading', 'current-page'),
      ]);
      expect(goal.targets.map((t) => (t.effectiveFrom, t.target)), [
        (_thursday, 12.5),
      ]);
      expect(goal.breaks.single.id, 'vacation');
      expect(_breaks(goal), [
        (GoalBreakKind.manual, LocalDate(2027, 7, 1), LocalDate(2027, 7, 14)),
      ]);
    });

    test('an edit replaces the goal and advances its revision', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      final created = store.rows()['goals']!.single['created_at_utc'];
      store.now = store.now.add(const Duration(days: 10));

      final original = await repository.loadGoal(GoalId('goal'));
      await repository.saveGoal(
        original
            .reviseTarget(10800, LocalDate(2027, 1, 20))
            .copyWith(tasks: [GoalTaskLink(TaskId('reading'))]),
        expected: original.revision,
      );

      final goal = await store.open().loadGoal(GoalId('goal'));
      expect(goal.revision, 1);
      expect(_linked(goal), ['reading']);
      expect(goal.targets.map((t) => (t.effectiveFrom, t.target)), [
        (_sunday, 9000),
        (LocalDate(2027, 1, 17), 10800),
      ]);
      expect(store.rows()['goals']!.single['created_at_utc'], created);
    });

    test('loads goals oldest first and hides archived ones', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal(id: 'z'));
      store.now = store.now.add(const Duration(minutes: 1));
      await repository.saveGoal(_goal(id: 'a'));
      store.now = store.now.add(const Duration(minutes: 1));
      await repository.saveGoal(_goal(id: 'old'));
      await repository.setState(
        GoalId('old'),
        GoalState.archived,
        _thursday,
        0,
      );

      expect((await repository.loadGoals()).map((g) => g.id.value), ['z', 'a']);
      expect(
        (await repository.loadGoals(includeArchived: true))
            .map((g) => g.id.value),
        ['z', 'a', 'old'],
      );
    });

    test('loads the goals a task feeds', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal(id: 'one'));
      await repository.saveGoal(
        _goal(id: 'two', tasks: [GoalTaskLink(TaskId('reading'))]),
      );
      await repository.saveGoal(_goal(id: 'old'));
      await repository.setState(
        GoalId('old'),
        GoalState.archived,
        _thursday,
        0,
      );

      final goals = await repository.loadGoalsForTask(TaskId('study'));
      expect(goals.map((g) => g.id.value), ['one']);
      expect(
        (await repository.loadGoalsForTask(
          TaskId('study'),
          includeArchived: true,
        )).map((g) => g.id.value),
        unorderedEquals(['one', 'old']),
      );
    });

    test('loading a missing goal reports notFound', () async {
      final store = await _store();
      await expectLater(
        store.open().loadGoal(GoalId('missing')),
        _fails('notFound'),
      );
    });

    test('an unreadable database reports storageUnavailable', () async {
      final store = await _store();
      final repository = GoalRepository(
        GoalDatabase('${store.path}.missing'),
        newId: () => 'id',
        clock: () => store.now,
      );
      addTearDown(repository.dispose);

      await expectLater(repository.loadGoals(), _fails('storageUnavailable'));
    });

    test('a storage failure names its SQLite codes and no path', () async {
      final store = await _store();
      final repository = GoalRepository(
        GoalDatabase('${store.path}.missing'),
        newId: () => 'id',
        clock: () => store.now,
      );
      addTearDown(repository.dispose);

      // 14 is SQLITE_CANTOPEN.
      expect(
        await _outcome(repository.loadGoals()),
        'GoalFailure(storageUnavailable, SQLite 14, extended 14)',
      );
    });

    test('an invalid stored goal reports an error type and no value', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      store.sql((db) {
        db.execute('PRAGMA ignore_check_constraints=ON');
        db.execute("UPDATE goals SET measure='private text'");
      });

      expect(
        await _outcome(repository.loadGoals()),
        'GoalFailure(storageUnavailable, ArgumentError)',
      );
    });

    test(
      'a constraint failure names its extended code and no content',
      () async {
        final repository = (await _store()).open();
        GoalBreak shared() => GoalBreak(
          id: 'shared',
          kind: GoalBreakKind.manual,
          from: _thursday,
          until: _thursday,
        );
        await repository.saveGoal(_goal(id: 'first', breaks: [shared()]));

        // 19 is SQLITE_CONSTRAINT and 1555 is SQLITE_CONSTRAINT_PRIMARYKEY.
        expect(
          await _outcome(
            repository.saveGoal(_goal(id: 'second', breaks: [shared()])),
          ),
          'GoalFailure(validation, SQLite 19, extended 1555)',
        );
      },
    );

    test('rejects a goal without tasks and stores nothing', () async {
      final store = await _store();
      final repository = store.open();

      await expectLater(
        repository.saveGoal(_goal(tasks: [])),
        _fails('validation', {'tasks': 'required'}),
      );

      expect(store.rows().values.expand((r) => r), isEmpty);
    });

    test('rejects an edit that removes every task', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      final before = store.rows();

      await expectLater(
        repository.saveGoal(_goal(tasks: []), expected: 0),
        _fails('validation', {'tasks': 'required'}),
      );

      expect(store.rows(), before);
    });

    test('names a task that no longer exists and stores nothing', () async {
      final store = await _store();

      await expectLater(
        store.open().saveGoal(
          _goal(
            tasks: [
              GoalTaskLink(TaskId('study')),
              GoalTaskLink(TaskId('gone')),
            ],
          ),
        ),
        _fails('validation', {'tasks.1': 'notFound'}),
      );

      expect(store.rows().values.expand((r) => r), isEmpty);
    });

    test('a save violating a constraint is all or nothing', () async {
      final store = await _store();
      final repository = store.open();
      GoalBreak shared() => GoalBreak(
        id: 'shared',
        kind: GoalBreakKind.manual,
        from: _thursday,
        until: _thursday,
      );
      await repository.saveGoal(_goal(id: 'first', breaks: [shared()]));
      final before = store.rows();

      await expectLater(
        repository.saveGoal(_goal(id: 'second', breaks: [shared()])),
        _fails('validation'),
      );

      expect(store.rows(), before);
    });

    test('a new goal must be active', () async {
      final store = await _store();

      await expectLater(
        store.open().saveGoal(_goal(state: GoalState.paused)),
        _fails('validation', {'state': 'notAllowed'}),
      );
    });

    test('an edit cannot change the state', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      await expectLater(
        repository.saveGoal(_goal(state: GoalState.archived), expected: 0),
        _fails('validation', {'state': 'notAllowed'}),
      );
    });
  });

  group('conflicts', () {
    Future<(_Store, GoalRepository)> changed() async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      await repository.saveGoal(_goal(title: 'Newer'), expected: 0);
      return (store, repository);
    }

    for (final (name, change)
        in <(String, Future<void> Function(GoalRepository))>[
          ('save', (r) => r.saveGoal(_goal(title: 'Stale'), expected: 0)),
          (
            'state change',
            (r) => r.setState(GoalId('goal'), GoalState.paused, _thursday, 0),
          ),
          ('delete', (r) => r.deleteGoal(GoalId('goal'), 0)),
          ('second creation', (r) => r.saveGoal(_goal(title: 'Again'))),
        ]) {
      test('a stale $name returns conflict and stores nothing', () async {
        final (store, repository) = await changed();
        final before = store.rows();

        await expectLater(change(repository), _fails('conflict'));

        expect(store.rows(), before);
      });
    }

    for (final (name, change)
        in <(String, Future<void> Function(GoalRepository))>[
          ('save', (r) => r.saveGoal(_goal(), expected: 0)),
          (
            'state change',
            (r) => r.setState(GoalId('goal'), GoalState.paused, _thursday, 0),
          ),
          ('delete', (r) => r.deleteGoal(GoalId('goal'), 0)),
          ('link', (r) => r.link(GoalId('goal'), TaskId('study'))),
          ('unlink', (r) => r.unlink(GoalId('goal'), TaskId('study'))),
        ]) {
      test('a $name of a missing goal reports notFound', () async {
        final store = await _store();

        await expectLater(change(store.open()), _fails('notFound'));

        expect(store.rows().values.expand((r) => r), isEmpty);
      });
    }

    test('a change made while another is in progress is not lost', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      final results = await Future.wait([
        for (final title in ['One', 'Two'])
          repository
              .saveGoal(_goal(title: title), expected: 0)
              .then((_) => 'saved')
              .onError<GoalFailure>((e, _) => e.cause == null ? e.code : '$e'),
      ]);

      expect(results, unorderedEquals(['saved', 'conflict']));
    });

    test('a save waits for a change that takes a while to finish', () async {
      final store = await _store();
      final repository = store.open();
      final other = sqlite3.open(store.path);
      addTearDown(other.close);
      other.execute('BEGIN IMMEDIATE');

      final save = _outcome(repository.saveGoal(_goal()));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      other.execute('COMMIT');

      expect(await save, 'saved');
    });

    test('a save gives up on a change that does not finish', () async {
      final store = await _store();
      final repository = GoalRepository(
        GoalDatabase(
          store.path,
          lockTimeout: const Duration(milliseconds: 200),
        ),
        newId: () => 'id',
        clock: () => store.now,
      );
      addTearDown(repository.dispose);
      final other = sqlite3.open(store.path);
      addTearDown(other.close);
      other.execute('BEGIN IMMEDIATE');

      // 5 is SQLITE_BUSY.
      expect(
        await _outcome(repository.saveGoal(_goal())),
        'GoalFailure(storageUnavailable, SQLite 5, extended 5)',
      );
    });
  });

  group('state', () {
    Future<(_Store, GoalRepository)> saved() async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      return (store, repository);
    }

    Future<Goal> set(
      GoalRepository repository,
      GoalState state,
      LocalDate today,
    ) async {
      final goal = await repository.loadGoal(GoalId('goal'));
      await repository.setState(goal.id, state, today, goal.revision);
      return repository.loadGoal(goal.id);
    }

    test('pausing creates an open pause from today', () async {
      final (store, repository) = await saved();

      final goal = await set(repository, GoalState.paused, _thursday);

      expect(goal.state, GoalState.paused);
      expect(goal.revision, 1);
      expect(_breaks(goal), [(GoalBreakKind.pause, _thursday, null)]);
      expect(_breaks(await store.open().loadGoal(goal.id)), _breaks(goal));
    });

    test('resuming closes the pause on the day before', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.paused, _thursday);

      final goal = await set(
        repository,
        GoalState.active,
        _thursday.addDays(14),
      );

      expect(goal.state, GoalState.active);
      expect(_breaks(goal), [
        (GoalBreakKind.pause, _thursday, _thursday.addDays(13)),
      ]);
    });

    test('resuming on the next day keeps a one-day pause', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.paused, _thursday);

      final goal = await set(
        repository,
        GoalState.active,
        _thursday.addDays(1),
      );

      expect(_breaks(goal), [(GoalBreakKind.pause, _thursday, _thursday)]);
    });

    test('resuming on the pause day removes the empty pause', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.paused, _thursday);

      final goal = await set(repository, GoalState.active, _thursday);

      expect(goal.state, GoalState.active);
      expect(goal.breaks, isEmpty);
    });

    test('an archived paused goal keeps its pause until restored', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.paused, _thursday);

      final archived = await set(
        repository,
        GoalState.archived,
        _thursday.addDays(2),
      );
      expect(_breaks(archived), [(GoalBreakKind.pause, _thursday, null)]);

      final restored = await set(
        repository,
        GoalState.active,
        _thursday.addDays(5),
      );
      expect(_breaks(restored), [
        (GoalBreakKind.pause, _thursday, _thursday.addDays(4)),
      ]);
    });

    test('archiving stores the date and restoring clears it', () async {
      final (store, repository) = await saved();

      final archived = await set(repository, GoalState.archived, _thursday);
      expect(archived.archivedOn, _thursday);
      expect(store.rows()['goals']!.single['archived_on'], '2027-01-07');

      final restored = await set(
        repository,
        GoalState.active,
        _thursday.addDays(3),
      );
      expect(restored.archivedOn, isNull);
      expect(store.rows()['goals']!.single['archived_on'], isNull);
    });

    test('restoring adds a break over the archived days', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.archived, _thursday);

      final restored = await set(
        repository,
        GoalState.active,
        _thursday.addDays(3),
      );

      expect(_breaks(restored), [
        (GoalBreakKind.manual, _thursday, _thursday.addDays(2)),
      ]);
    });

    test('restoring on the archive day adds no break', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.archived, _thursday);

      final restored = await set(repository, GoalState.active, _thursday);

      expect(restored.breaks, isEmpty);
    });

    test(
      'restoring a goal archived while paused adds no second break',
      () async {
        final (_, repository) = await saved();
        await set(repository, GoalState.paused, _thursday);
        await set(repository, GoalState.archived, _thursday.addDays(2));

        final restored = await set(
          repository,
          GoalState.active,
          _thursday.addDays(5),
        );

        expect(_breaks(restored), [
          (GoalBreakKind.pause, _thursday, _thursday.addDays(4)),
        ]);
      },
    );

    test('pausing an already paused goal keeps one open pause', () async {
      final (_, repository) = await saved();
      await set(repository, GoalState.paused, _thursday);

      final goal = await set(
        repository,
        GoalState.paused,
        _thursday.addDays(1),
      );

      expect(_breaks(goal), [(GoalBreakKind.pause, _thursday, null)]);
    });

    test('an archived goal cannot be edited, linked, or unlinked', () async {
      final (store, repository) = await saved();
      await set(repository, GoalState.archived, _thursday);
      final before = store.rows();
      final archived = _fails('validation', {'state': 'archived'});

      await expectLater(
        repository.saveGoal(_goal(state: GoalState.archived), expected: 1),
        archived,
      );
      await expectLater(
        repository.link(GoalId('goal'), TaskId('reading')),
        archived,
      );
      await expectLater(
        repository.unlink(GoalId('goal'), TaskId('study')),
        archived,
      );

      expect(store.rows(), before);
    });
  });

  group('links', () {
    test('linking and unlinking advance the revision', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      await repository.link(GoalId('goal'), TaskId('reading'));
      var goal = await repository.loadGoal(GoalId('goal'));
      expect(_linked(goal), ['study', 'reading']);
      expect(goal.revision, 1);

      await repository.unlink(GoalId('goal'), TaskId('study'));
      goal = await repository.loadGoal(GoalId('goal'));
      expect(_linked(goal), ['reading']);
      expect(goal.revision, 2);
    });

    test('links a metric goal with the chosen metric', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(
        _goal(
          measure: const GoalMeasure(GoalMeasureKind.metric, unit: 'pages'),
          tasks: [GoalTaskLink(TaskId('study'), metricId: 'pages')],
        ),
      );

      await expectLater(
        repository.link(GoalId('goal'), TaskId('reading')),
        _fails('validation', {'tasks.1.metric': 'required'}),
      );
      await repository.link(
        GoalId('goal'),
        TaskId('reading'),
        metricId: 'read',
      );

      final goal = await repository.loadGoal(GoalId('goal'));
      expect(goal.tasks.last.metricId, 'read');
    });

    test('rejects linking a task twice or a missing task', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      final before = store.rows();

      await expectLater(
        repository.link(GoalId('goal'), TaskId('study')),
        _fails('validation', {'tasks': 'duplicate'}),
      );
      await expectLater(
        repository.link(GoalId('goal'), TaskId('gone')),
        _fails('validation', {'tasks.1': 'notFound'}),
      );

      expect(store.rows(), before);
    });

    test('unlinking a task that is not linked reports notFound', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      await expectLater(
        repository.unlink(GoalId('goal'), TaskId('reading')),
        _fails('notFound'),
      );
    });

    test('unlinking the last task leaves the goal loadable', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      await repository.unlink(GoalId('goal'), TaskId('study'));

      final goal = await store.open().loadGoal(GoalId('goal'));
      expect(goal.tasks, isEmpty);
      expect(goal.targets, hasLength(1));
      expect(await store.open().loadGoals(), hasLength(1));
    });

    test('a goal without tasks can still be paused and resumed', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      await repository.unlink(GoalId('goal'), TaskId('study'));

      await repository.setState(GoalId('goal'), GoalState.paused, _thursday, 1);

      final goal = await repository.loadGoal(GoalId('goal'));
      expect(goal.state, GoalState.paused);
    });

    test('deleting a task removes its links and keeps the goal', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());

      store.sql((db) => db.execute("DELETE FROM tasks WHERE id='study'"));

      expect(store.rows()['goal_tasks'], isEmpty);
      final goal = await repository.loadGoal(GoalId('goal'));
      expect(goal.tasks, isEmpty);
    });
  });

  group('deletion', () {
    test('removes the goal and its parts but no activity', () async {
      final store = await _store();
      final repository = store.open();
      await repository.saveGoal(_goal());
      await repository.setState(GoalId('goal'), GoalState.paused, _thursday, 0);
      store.sql(
        (db) => db.execute(
          'INSERT INTO task_activity_logs(id,task_id,recorded_at,revision,payload) '
          "VALUES ('log','study','2027-01-07T10:00:00.000Z',0,'{}')",
        ),
      );

      await repository.deleteGoal(GoalId('goal'), 1);

      expect(store.rows().values.expand((r) => r), isEmpty);
      store.sql((db) {
        expect(db.select('SELECT * FROM tasks'), hasLength(2));
        expect(db.select('SELECT * FROM task_activity_logs'), hasLength(1));
      });
    });
  });

  group('changes', () {
    test('announces each stored change and no rejected one', () async {
      final store = await _store();
      final repository = store.open();
      final seen = <GoalId>[];
      repository.changes.listen(seen.add);
      final id = GoalId('goal');

      await repository.saveGoal(_goal());
      await repository.link(id, TaskId('reading'));
      await repository.unlink(id, TaskId('reading'));
      await repository.setState(id, GoalState.paused, _thursday, 2);
      await repository.loadGoals();
      await expectLater(repository.deleteGoal(id, 0), _fails('conflict'));
      await repository.deleteGoal(id, 3);
      await pumpEventQueue();

      expect(seen, List.filled(5, id));
    });
  });

  group('database constraints', () {
    test('source identifiers cannot consist of Unicode whitespace', () async {
      final store = await _store();
      store.sql((db) {
        const sql =
            "INSERT INTO goals(id,title,measure,unit,cadence,start_date,state,created_at_utc,source_type_id,source_field_id) VALUES ('x','X','metric','kg','week','2027-01-01','active','now',?,?)";
        expect(
          () => db.execute(sql, ['\u2003', 'weight']),
          throwsA(isA<SqliteException>()),
        );
        expect(
          () => db.execute(sql, ['type', '\u2003']),
          throwsA(isA<SqliteException>()),
        );
      });
    });
    const goal =
        'INSERT INTO goals(id,title,measure,unit,cadence,start_date,end_date,state,created_at_utc) VALUES ';
    String row({
      String title = "'T'",
      String measure = "'time'",
      String unit = 'NULL',
      String cadence = "'week'",
      String start = "'2027-01-07'",
      String end = 'NULL',
      String state = "'active'",
    }) =>
        "$goal('other',$title,$measure,$unit,$cadence,$start,$end,$state,'2027-01-07T00:00:00.000Z')";
    const link = 'INSERT INTO goal_tasks(goal_id,task_id,metric_id) VALUES ';
    const target =
        'INSERT INTO goal_targets(goal_id,effective_from,target) VALUES ';
    const pause =
        'INSERT INTO goal_breaks(id,goal_id,kind,from_date,until_date) VALUES ';

    final invalid = <String, String>{
      'a blank title': row(title: "'  '"),
      'a title above 200 characters': row(title: "'${'a' * 201}'"),
      'an unknown measure': row(measure: "'steps'"),
      'a metric goal without a unit': row(measure: "'metric'"),
      'a unit on another measure': row(unit: "'pages'"),
      'a unit above 32 characters': row(
        measure: "'metric'",
        unit: "'${'u' * 33}'",
      ),
      'an unknown cadence': row(cadence: "'daily'"),
      'a malformed start date': row(start: "'today'"),
      'an end date on a recurring goal': row(end: "'2027-02-01'"),
      'a fixed goal not ending after its start': row(
        cadence: "'fixed'",
        end: "'2027-01-07'",
      ),
      'an unknown state': row(state: "'draft'"),
      'a link to a missing goal': "$link('gone','reading',NULL)",
      'a link to a missing task': "$link('goal','gone',NULL)",
      'a repeated link': "$link('goal','study',NULL)",
      'a blank metric id': "$link('goal','reading',' ')",
      'a zero target': "$target('goal','2027-02-01',0)",
      'an infinite target': "$target('goal','2027-02-01',9e999)",
      'a textual target': "$target('goal','2027-02-01','many')",
      'a second target for a date': "$target('goal','2027-01-03',1)",
      'an unknown break kind': "$pause('b','goal','holiday','2027-02-01',NULL)",
      'a break without an end': "$pause('b','goal','break','2027-02-01',NULL)",
      'a break ending before it starts':
          "$pause('b','goal','break','2027-02-02','2027-02-01')",
      'a second open pause': "$pause('b','goal','pause','2027-02-01',NULL)",
    };

    // Shows that each rejection below is caused by the one value it changes.
    test('accept the rows the rejected ones are derived from', () async {
      final store = await _store();
      await store.open().saveGoal(_goal());

      store.sql((db) {
        db.execute(row());
        db.execute("$link('goal','reading',NULL)");
        db.execute("$target('goal','2027-02-01',1.5)");
        db.execute("$pause('b','goal','pause','2027-02-01',NULL)");
      });

      expect(store.rows()['goals'], hasLength(2));
    });

    for (final MapEntry(key: name, value: statement) in invalid.entries) {
      test('reject $name', () async {
        final store = await _store();
        await store.open().saveGoal(_goal());
        await store.open().setState(
          GoalId('goal'),
          GoalState.paused,
          _thursday,
          0,
        );

        expect(
          () => store.sql((db) => db.execute(statement)),
          throwsA(
            isA<SqliteException>().having(
              (e) => e.resultCode,
              'resultCode',
              19,
            ),
          ),
        );
      });
    }
  });
}
