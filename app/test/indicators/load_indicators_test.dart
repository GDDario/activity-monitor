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
    LocalDateRange range,
  ) async {
    bool active(TaskSchedule rule, LocalDate? until) =>
        rule.recurrenceEnabled &&
        rule.startDate.compareTo(range.end) <= 0 &&
        (until == null || until.compareTo(range.start) > 0);
    final all = await super.loadScheduleSnapshot(range);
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
  wide: view == IndicatorView.list,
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
