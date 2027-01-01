import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_task_repository.dart';

/// Like the stored repository, lists only the tasks with a rule in the range.
class _StoredSchedules extends FakeTaskRepository {
  @override
  Future<TaskResult<List<TaskScheduleSnapshot>>> loadScheduleSnapshot(
    LocalDateRange range, {
    Set<TaskId>? taskIds,
  }) async {
    bool active(TaskSchedule rule, LocalDate? until) =>
        rule.recurrenceEnabled &&
        rule.startDate.compareTo(range.end) <= 0 &&
        (until == null || until.compareTo(range.start) > 0);
    final all = await super.loadScheduleSnapshot(range, taskIds: taskIds);
    return TaskSuccess([
      for (final snapshot in all.value!)
        if (active(snapshot.task.schedule, null) ||
            snapshot.history.any((p) => active(p.schedule, p.until)))
          snapshot,
    ]);
  }
}

Indicator _indicator(
  IndicatorMeasure measure, {
  IndicatorSource source = const IndicatorSource.everything(),
  IndicatorPeriod? period,
  String? fieldTypeId,
  String? fieldId,
  IndicatorView? view,
}) => Indicator(
  id: measure.name,
  measure: measure,
  source: source,
  period: period,
  view:
      view ??
      (measure == IndicatorMeasure.goal
          ? IndicatorView.progress
          : IndicatorView.number),
  wide: view != null && requiresWideIndicator(view),
  fieldTypeId: fieldTypeId,
  fieldId: fieldId,
);

void main() {
  const viewed = IndicatorPeriod.week;
  final now = DateTime.utc(2027, 1, 7, 14);
  final today = LocalDate(2027, 1, 7);
  final study = studyType();
  final book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);
  late FakeGoals goals;
  late FakeLogs tracking;
  late FakeTaskRepository tasks;
  late LoadIndicators loader;

  setUp(() {
    goals = FakeGoals();
    tracking = FakeLogs()..taskTypes.addAll([study, book]);
    tasks = _StoredSchedules();
    loader = LoadIndicators(
      tracking,
      tasks,
      LoadGoalProgress(
        goals,
        tracking,
        tasks,
        clock: () => now,
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      ),
      clock: () => now,
      startOfDay: utcStartOfDay,
      calculate: (input) async => calculateIndicators(input),
    );
  });

  Future<IndicatorReading> read(Indicator indicator) async =>
      (await loader.execute([indicator], viewed)).readings.single;

  test('loads old one-time slots and uses now in a past panel', () async {
    final id = TaskId('study');
    final old = LocalDate(2025, 1, 1);
    final setup = TrackingSetup(type: study);
    tracking.setups[id.value] = setup;
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle('Study'),
      tracking: setup,
      schedule: TaskSchedule(
        cadence: TaskCadence.oneTime,
        recurrenceEnabled: false,
        startDate: old,
      ),
    );
    final occurrence = TaskOccurrence(
      id: OccurrenceId('old'),
      taskId: id,
      scheduledDate: old,
      effectiveDate: old,
    );
    tasks.occurrences[occurrence.id] = occurrence;
    final indicators = [
      _indicator(IndicatorMeasure.openTasks),
      _indicator(IndicatorMeasure.overdueTasks),
    ];
    Future<List<IndicatorReading>> load() async => (await loader.execute(
      indicators,
      viewed,
      asOf: LocalDate(2026, 12, 1),
    )).readings;
    expect((await load()).map((r) => r.value), [0, 1]);
    tasks.occurrences[occurrence.id] = occurrence.copyWith(
      effectiveDate: LocalDate(2027, 1, 8),
    );
    expect((await load()).map((r) => r.value), [1, 0]);
    tasks.occurrences[occurrence.id] = occurrence.copyWith(
      effectiveDate: LocalDate(2027, 1, 8),
      completed: true,
    );
    expect((await load()).map((r) => r.value), [0, 0]);
  });

  test('loads a closed past month with the whole preceding month', () async {
    final result = await loader.execute(
      [_indicator(IndicatorMeasure.sessions)],
      IndicatorPeriod.month,
      asOf: LocalDate(2024, 2, 29),
    );
    expect(
      result.readings.single.span.previous,
      LocalDateRange(LocalDate(2024, 1, 1), LocalDate(2024, 1, 31)),
    );
    expect(result.calculatedAt, now);
  });

  test(
    'a closed leap February includes the last days of January in comparison',
    () async {
      tracking.setups['study'] = TrackingSetup(type: study);
      tracking.logs.addAll([
        studyLog('jan30', LocalDate(2024, 1, 30)),
        studyLog('jan31', LocalDate(2024, 1, 31)),
        studyLog('feb', LocalDate(2024, 2, 1)),
      ]);
      final reading = (await loader.execute(
        [_indicator(IndicatorMeasure.sessions)],
        IndicatorPeriod.month,
        asOf: LocalDate(2024, 2, 29),
      )).readings.single;
      expect(reading.value, 1);
      expect(reading.previous, 2);
    },
  );

  test(
    'returns values in indicator order with the calculation instant',
    () async {
      tracking.setups['study'] = TrackingSetup(type: study);
      tracking.logs.add(studyLog('one', today));
      final result = await loader.execute([
        _indicator(IndicatorMeasure.trackedTime),
        _indicator(IndicatorMeasure.sessions),
      ], viewed);
      expect(
        [result.calculatedAt, result.readings.map((r) => r.value).toList()],
        [
          now,
          [3600.0, 1.0],
        ],
      );
    },
  );

  test('reads the covering span once for all bounded log measures', () async {
    tracking.setups['study'] = TrackingSetup(type: study);
    await loader.execute([
      _indicator(IndicatorMeasure.trackedTime),
      _indicator(IndicatorMeasure.sessions, period: IndicatorPeriod.month),
    ], viewed);
    expect(tracking.logRequests, [
      ('study', LocalDateRange(LocalDate(2026, 12, 1), LocalDate(2027, 1, 31))),
    ]);
  });

  test(
    'reads field history once including tasks that used to have the type',
    () async {
      tracking.setups['changed'] = TrackingSetup(type: book).changeType(study);
      tracking.setups['study'] = TrackingSetup(type: study);
      await loader.execute([
        _indicator(
          IndicatorMeasure.field,
          source: IndicatorSource.type(book.id),
          fieldTypeId: book.id,
          fieldId: 'currentPage',
        ),
        _indicator(IndicatorMeasure.sessions),
      ], viewed);
      expect(tracking.logRequests, [
        ('changed', null),
        (
          'study',
          LocalDateRange(LocalDate(2026, 12, 27), LocalDate(2027, 1, 9)),
        ),
      ]);
    },
  );

  /// A daily rule that ran from December 28 to 31, in the previous period, with
  /// only its first day ever opened, and completed.
  void studiedLastWeek() {
    final id = TaskId('study');
    final setup = TrackingSetup(type: study);
    final daily = TaskSchedule(
      cadence: TaskCadence.daily,
      recurrenceEnabled: true,
      startDate: LocalDate(2026, 12, 28),
    );
    tracking.setups[id.value] = setup;
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle('Study'),
      tracking: setup,
      schedule: TaskSchedule(
        cadence: TaskCadence.oneTime,
        recurrenceEnabled: false,
        startDate: LocalDate(2027, 2, 1),
      ),
    );
    tasks.histories[id] = [SchedulePeriod(daily, until: LocalDate(2027, 1, 1))];
    final occurrence = TaskOccurrence(
      id: OccurrenceId('opened'),
      taskId: id,
      scheduledDate: daily.startDate,
      effectiveDate: daily.startDate,
      completed: true,
    );
    tasks.occurrences[occurrence.id] = occurrence;
  }

  test('completed tasks compare with those of the previous period', () async {
    studiedLastWeek();
    final reading = await read(_indicator(IndicatorMeasure.completedTasks));
    expect(reading.previous, 1);
  });

  test('a past week matches the value calculated at its end', () async {
    studiedLastWeek();
    final indicator = _indicator(IndicatorMeasure.completedTasks);
    final historical = (await loader.execute(
      [indicator],
      viewed,
      asOf: LocalDate(2027, 1, 2),
    )).readings.single;
    final atEnd = LoadIndicators(
      tracking,
      tasks,
      loader.goals,
      clock: () => DateTime.utc(2027, 1, 2, 12),
      startOfDay: utcStartOfDay,
      calculate: (input) async => calculateIndicators(input),
    );
    final original = (await atEnd.execute([indicator], viewed)).readings.single;
    expect(historical.value, original.value);
    expect(historical.value, 1);
  });

  test(
    'past completion rate includes all planned days of the closed week',
    () async {
      studiedLastWeek();
      final reading = (await loader.execute(
        [_indicator(IndicatorMeasure.completionRate)],
        IndicatorPeriod.week,
        asOf: LocalDate(2027, 1, 2),
      )).readings.single;
      expect(reading.whole, 4);
      expect(reading.value, .25);
    },
  );

  test(
    'the completion rate compares with the days planned in the previous period',
    () async {
      studiedLastWeek();
      final reading = await read(_indicator(IndicatorMeasure.completionRate));
      expect(reading.previous, .25);
    },
  );

  test('everything reads finished tasks and their recorded activity', () async {
    tracking.setups['study'] = TrackingSetup(type: study)
        .finish(today.addDays(-1));
    tracking.logs.add(studyLog('keep', today.addDays(-1)));
    final reading = await read(_indicator(IndicatorMeasure.trackedTime));
    expect(reading.value, 3600);
  });

  group('one goal over the period', () {
    /// A Sunday, eighteen weeks before the week of today.
    final long = LocalDate(2026, 9, 6);

    Goal weekly(String id, LocalDate start, {List<GoalTarget>? targets}) {
      final goal = testGoal(id, start: start, target: 3600);
      return Goal(
        id: goal.id,
        title: id,
        measure: goal.measure,
        cadence: goal.cadence,
        startDate: start,
        tasks: goal.tasks,
        targets: targets ?? goal.targets,
      );
    }

    Future<IndicatorReading> over(
      String id, {
      IndicatorPeriod period = viewed,
      LocalDate? asOf,
    }) async => (await loader.execute(
      [
        _indicator(
          IndicatorMeasure.goal,
          source: IndicatorSource.goal(id),
          view: IndicatorView.overTime,
        ),
      ],
      period,
      asOf: asOf,
    )).readings.single;

    setUp(() => tracking.setups['study'] = TrackingSetup(type: study));

    test('gives the last 12 periods, the current one included', () async {
      goals.goals.add(weekly('long', long));
      tracking.logs.add(studyLog('now', today));
      final reading = await over('long');
      expect(reading.view, IndicatorView.overTime);
      expect(reading.periods, hasLength(12));
      expect(reading.periods.first.start, LocalDate(2026, 10, 18));
      expect(reading.periods.last, same(reading.goal!.progress.current));
      expect(reading.periods.last.actual, 3600);
      expect(reading.openPeriod, same(reading.periods.last));
    });

    test('gives every period of a younger goal with its target', () async {
      final start = LocalDate(2026, 12, 20);
      goals.goals.add(
        weekly(
          'young',
          start,
          targets: [
            GoalTarget(start, 100),
            GoalTarget(LocalDate(2027, 1, 3), 150),
          ],
        ),
      );
      final reading = await over('young');
      expect(reading.periods.map((p) => p.target), [100, 100, 150]);
    });

    test('ends at the period of a past date, closed on its end', () async {
      goals.goals.add(weekly('long', long));
      final reading = await over('long', asOf: LocalDate(2026, 12, 26));
      expect(reading.periods.last.start, LocalDate(2026, 12, 20));
      expect(reading.openPeriod, isNull);
    });

    test('shows its periods in a panel viewed by day', () async {
      goals.goals.add(weekly('long', long));
      final reading = await over('long', period: IndicatorPeriod.day);
      expect(reading.view, IndicatorView.overTime);
      expect(reading.periods, hasLength(12));
    });

    test('shows progress for a goal with fixed dates', () async {
      goals.goals.add(
        testGoal(
          'trip',
          cadence: GoalCadence.fixed,
          end: LocalDate(2027, 2, 1),
        ),
      );
      final reading = await over('trip');
      expect(reading.view, IndicatorView.progress);
      expect(reading.periods, isEmpty);
    });

    test('an archived goal has no period in progress', () async {
      goals.goals.add(
        testGoal('old', state: GoalState.archived, archivedOn: today),
      );
      final reading = await over('old');
      expect(reading.periods, hasLength(1));
      expect(reading.openPeriod, isNull);
    });
  });

  test('loading unopened days leaves occurrence storage empty', () async {
    final id = TaskId('study');
    final setup = TrackingSetup(type: study);
    tracking.setups[id.value] = setup;
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle('Study'),
      tracking: setup,
      schedule: TaskSchedule(
        cadence: TaskCadence.daily,
        recurrenceEnabled: true,
        startDate: today.addDays(-4),
      ),
    );
    final reading = await read(_indicator(IndicatorMeasure.completionRate));
    expect([reading.whole, tasks.occurrences], [5.0, {}]);
  });

  test('the provider calculates readings on its default worker', () async {
    tracking.setups['study'] = TrackingSetup(type: study);
    tracking.logs.add(studyLog('time', today));
    final container = ProviderContainer(
      overrides: [
        trackingRepositoryProvider.overrideWith((ref) async => tracking),
        taskRepositoryProvider.overrideWith((ref) async => tasks),
        loadGoalProgressProvider.overrideWith((ref) async => loader.goals),
        taskClockProvider.overrideWithValue(() => DateTime(2027, 1, 7, 14)),
      ],
    );
    addTearDown(container.dispose);
    final worker = await container.read(loadIndicatorsProvider.future);
    final result = await worker.execute([
      _indicator(IndicatorMeasure.trackedTime),
    ], viewed);
    expect(result.readings.single.value, 3600);
  });

  test('a deleted task gives sourceMissing', () async {
    final reading = await read(
      _indicator(
        IndicatorMeasure.sessions,
        source: const IndicatorSource.task('deleted'),
      ),
    );
    expect(reading.status, IndicatorStatus.sourceMissing);
  });

  test('an unknown type gives sourceMissing', () async {
    final reading = await read(
      _indicator(
        IndicatorMeasure.sessions,
        source: const IndicatorSource.type('unknown'),
      ),
    );
    expect(reading.status, IndicatorStatus.sourceMissing);
  });

  test('a removed field without recorded values gives sourceMissing', () async {
    final changedBook = book.copyWith(fields: []);
    tracking.taskTypes
      ..remove(book)
      ..add(changedBook);
    tracking.setups['book'] = TrackingSetup(type: book)
        .copyWith(type: changedBook);
    final reading = await read(
      _indicator(
        IndicatorMeasure.field,
        source: IndicatorSource.type(book.id),
        fieldTypeId: book.id,
        fieldId: 'currentPage',
      ),
    );
    expect(reading.status, IndicatorStatus.sourceMissing);
  });

  test('a removed field still counts its recorded values', () async {
    final changedBook = book.copyWith(fields: []);
    tracking.taskTypes
      ..remove(book)
      ..add(changedBook);
    tracking.setups['book'] = TrackingSetup(type: changedBook);
    tracking.logs.add(
      ActivityLog(
        id: 'page',
        taskId: 'book',
        recordedAt: now,
        type: book,
        values: {'currentPage': 20},
      ),
    );
    final reading = await read(
      _indicator(
        IndicatorMeasure.field,
        source: IndicatorSource.type(book.id),
        fieldTypeId: book.id,
        fieldId: 'currentPage',
      ),
    );
    expect(reading.value, 20);
    expect(reading.fieldRemoved, isTrue);
  });

  test('goals reached counts met and exceeded among active goals with a current period', () async {
    goals.goals.addAll([
      testGoal('met', target: 3600),
      testGoal('exceeded', target: 1800),
      testGoal('in progress', target: 7200),
      testGoal('future', start: today.addDays(14), target: 1800),
      testGoal('paused', state: GoalState.paused, target: 1800),
      testGoal(
        'archived',
        state: GoalState.archived,
        archivedOn: today,
        target: 1800,
      ),
    ]);
    tracking.setups['study'] = TrackingSetup(type: study);
    tracking.logs.add(studyLog('one', today));
    final reading = await read(
      _indicator(IndicatorMeasure.goalsReached, view: IndicatorView.list),
    );
    expect(
      [
        reading.value,
        reading.whole,
        reading.previous,
        reading.entries.map((e) => e.id).toList(),
      ],
      [
        2.0,
        3.0,
        null,
        ['met', 'exceeded', 'in progress'],
      ],
    );
  });

  test(
    'one goal reads the completion rate and counts from its own period',
    () async {
      final id = TaskId('study');
      final start = LocalDate(2027, 1, 3);
      tracking.setups['study'] = TrackingSetup(type: study);
      tasks.tasks[id] = Task(
        id: id,
        title: TaskTitle('Study'),
        tracking: tracking.setups['study'],
        schedule: TaskSchedule(
          cadence: TaskCadence.daily,
          recurrenceEnabled: true,
          startDate: start,
        ),
      );
      for (var i = 0; i < 3; i++) {
        final occurrenceId = OccurrenceId('done-$i');
        final date = start.addDays(i);
        tasks.occurrences[occurrenceId] = TaskOccurrence(
          id: occurrenceId,
          taskId: id,
          scheduledDate: date,
          effectiveDate: date,
          completed: true,
        );
      }
      goals.goals.add(
        testGoal(
          'rate',
          kind: GoalMeasureKind.completionRate,
          start: start,
          target: 80,
        ),
      );
      final reading = await read(
        _indicator(
          IndicatorMeasure.goal,
          source: const IndicatorSource.goal('rate'),
        ),
      );
      expect(reading.value, 60);
      expect(
        (
          reading.goal!.progress.current!.completed,
          reading.goal!.progress.current!.planned,
        ),
        (3, 5),
      );
    },
  );

  test(
    'goals reached lists open limits and rates without counting them',
    () async {
      for (final measure in [
        const GoalMeasure(
          GoalMeasureKind.sessions,
          direction: GoalDirection.atMost,
        ),
        const GoalMeasure(GoalMeasureKind.completionRate),
      ]) {
        goals.goals.add(
          Goal(
            id: GoalId(measure.kind.name),
            title: measure.kind.name,
            measure: measure,
            cadence: GoalCadence.week,
            startDate: today,
            tasks: [GoalTaskLink(TaskId('study'))],
            targets: [GoalTarget(today, 1)],
          ),
        );
      }
      goals.goals.add(testGoal('ordinary'));
      final reading = await read(
        _indicator(IndicatorMeasure.goalsReached, view: IndicatorView.list),
      );
      expect(reading.whole, 1);
      expect(reading.entries, hasLength(3));
    },
  );

  test(
    'goals reached counts closed limits and has no value when none count',
    () async {
      Goal limit(String id, {required bool closed}) => Goal(
        id: GoalId(id),
        title: id,
        measure: const GoalMeasure(
          GoalMeasureKind.sessions,
          direction: GoalDirection.atMost,
        ),
        cadence: GoalCadence.fixed,
        startDate: today.addDays(-7),
        endDate: closed ? today.addDays(-1) : today.addDays(1),
        tasks: [GoalTaskLink(TaskId('study'))],
        targets: [GoalTarget(today.addDays(-7), 1)],
      );
      goals.goals.add(limit('open', closed: false));
      var reading = await read(
        _indicator(IndicatorMeasure.goalsReached, view: IndicatorView.list),
      );
      expect(reading.value, isNull);
      expect(reading.whole, 0);
      expect(reading.entries, hasLength(1));
      goals.goals.add(limit('closed', closed: true));
      reading = await read(
        _indicator(IndicatorMeasure.goalsReached, view: IndicatorView.list),
      );
      expect(reading.value, 1);
      expect(reading.whole, 1);
      expect(reading.entries, hasLength(2));
    },
  );

  test('goals reached with only paused goals gives noGoals', () async {
    goals.goals.add(testGoal('paused', state: GoalState.paused));
    final reading = await read(_indicator(IndicatorMeasure.goalsReached));
    expect(reading.status, IndicatorStatus.noGoals);
  });

  test(
    'goals reached counts a limit on the last day of a past period',
    () async {
      final end = LocalDate(2026, 12, 26);
      goals.goals.add(
        Goal(
          id: GoalId('limit'),
          title: 'Limit',
          measure: const GoalMeasure(
            GoalMeasureKind.sessions,
            direction: GoalDirection.atMost,
          ),
          cadence: GoalCadence.week,
          startDate: LocalDate(2026, 12, 20),
          tasks: [GoalTaskLink(TaskId('study'))],
          targets: [GoalTarget(LocalDate(2026, 12, 20), 1)],
        ),
      );
      final reading = (await loader.execute(
        [_indicator(IndicatorMeasure.goalsReached)],
        viewed,
        asOf: end,
      )).readings.single;
      expect(reading.value, 1);
      expect(reading.whole, 1);
    },
  );

  test('a past goal period ending on the selected day is closed', () async {
    goals.goals.add(testGoal('goal', start: LocalDate(2026, 12, 20)));
    final reading = (await loader.execute(
      [
        _indicator(
          IndicatorMeasure.goal,
          source: const IndicatorSource.goal('goal'),
        ),
      ],
      viewed,
      asOf: LocalDate(2026, 12, 26),
    )).readings.single;
    expect(reading.goal!.progress.current!.result, GoalResult.notMet);
    expect(reading.goal!.progress.pacePerDay, isNull);
    expect(reading.goal!.progress.history, isEmpty);
  });

  test(
    'a past goal uses its earlier target and excludes later goals',
    () async {
      final original = testGoal(
        'old',
        start: LocalDate(2026, 12, 20),
        target: 10,
      );
      goals.goals.add(
        Goal(
          id: original.id,
          title: original.title.value,
          measure: original.measure,
          cadence: original.cadence,
          startDate: original.startDate,
          tasks: original.tasks,
          targets: [...original.targets, GoalTarget(LocalDate(2027, 1, 3), 20)],
        ),
      );
      goals.goals.add(testGoal('later', start: LocalDate(2027, 1, 3)));
      final result = await loader.execute(
        [
          _indicator(
            IndicatorMeasure.goal,
            source: const IndicatorSource.goal('old'),
          ),
          _indicator(IndicatorMeasure.goalsReached),
        ],
        viewed,
        asOf: LocalDate(2026, 12, 26),
      );
      expect(result.readings.first.whole, 10);
      expect(result.readings.last.whole, 1);
    },
  );

  for (final state in [GoalState.archived, GoalState.paused]) {
    test('one goal shows a ${state.name} goal in its own period', () async {
      goals.goals.add(
        testGoal(
          'goal',
          state: state,
          archivedOn: state == GoalState.archived ? today : null,
        ),
      );
      tracking.setups['study'] = TrackingSetup(type: study);
      tracking.logs.add(studyLog('one', today));
      final reading = (await loader.execute([
        _indicator(
          IndicatorMeasure.goal,
          source: const IndicatorSource.goal('goal'),
        ),
      ], IndicatorPeriod.day)).readings.single;
      expect(
        (
          reading.goal?.goal.state,
          reading.goal?.progress.current?.start,
          reading.value,
          reading.whole,
          reading.previous,
        ),
        (state, LocalDate(2027, 1, 3), 3600.0, 36000.0, null),
      );
    });
  }

  test('past goals retain current paused and archived states', () async {
    final start = LocalDate(2026, 12, 20);
    goals.goals.addAll([
      testGoal('active', start: start),
      testGoal('paused', start: start, state: GoalState.paused),
      testGoal(
        'archived',
        start: start,
        state: GoalState.archived,
        archivedOn: today,
      ),
    ]);
    final result = await loader.execute(
      [
        _indicator(IndicatorMeasure.goalsReached),
        _indicator(
          IndicatorMeasure.goal,
          source: const IndicatorSource.goal('paused'),
        ),
        _indicator(
          IndicatorMeasure.goal,
          source: const IndicatorSource.goal('archived'),
        ),
      ],
      viewed,
      asOf: LocalDate(2026, 12, 26),
    );
    expect(result.readings.first.whole, 1);
    expect(result.readings[1].goal!.goal.state, GoalState.paused);
    expect(result.readings[2].goal!.goal.state, GoalState.archived);
  });

  test(
    'goals beginning later in the same week are excluded from past totals',
    () async {
      goals.goals.add(testGoal('later', start: LocalDate(2027, 1, 1)));
      final reading = (await loader.execute(
        [_indicator(IndicatorMeasure.goalsReached)],
        viewed,
        asOf: LocalDate(2026, 12, 31),
      )).readings.single;
      expect(reading.status, IndicatorStatus.noGoals);
    },
  );

  test(
    'a selected goal starting later has no progress on a past date',
    () async {
      goals.goals.add(testGoal('later', start: LocalDate(2027, 1, 1)));
      final reading = (await loader.execute(
        [
          _indicator(
            IndicatorMeasure.goal,
            source: const IndicatorSource.goal('later'),
          ),
        ],
        viewed,
        asOf: LocalDate(2026, 12, 31),
      )).readings.single;
      expect(reading.goal!.progress.current, isNull);
    },
  );

  test('an unknown goal gives sourceMissing', () async {
    final reading = await read(
      _indicator(
        IndicatorMeasure.goal,
        source: const IndicatorSource.goal('unknown'),
      ),
    );
    expect(reading.status, IndicatorStatus.sourceMissing);
  });

  test('activity-only panels do not read goals', () async {
    goals.failure = const GoalFailure('storageUnavailable');
    final reading = await read(_indicator(IndicatorMeasure.sessions));
    expect(reading.value, 0);
  });

  test('tracking failures become storageUnavailable', () async {
    tracking.failure = const TrackingFailure('storageUnavailable');
    await expectLater(
      read(_indicator(IndicatorMeasure.trackedTime)),
      throwsA(
        isA<IndicatorFailure>().having(
          (e) => e.code,
          'code',
          'storageUnavailable',
        ),
      ),
    );
  });

  test('failed slot reads become storageUnavailable', () async {
    tasks.failNext = TaskFailure(TaskFailureCode.storageUnavailable);
    await expectLater(
      read(_indicator(IndicatorMeasure.completedTasks)),
      throwsA(
        isA<IndicatorFailure>().having(
          (e) => e.code,
          'code',
          'storageUnavailable',
        ),
      ),
    );
  });

  test('failed goal reads become storageUnavailable', () async {
    goals.failure = const GoalFailure('storageUnavailable');
    await expectLater(
      read(_indicator(IndicatorMeasure.goalsReached)),
      throwsA(
        isA<IndicatorFailure>().having(
          (e) => e.code,
          'code',
          'storageUnavailable',
        ),
      ),
    );
  });
}
