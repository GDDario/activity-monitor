import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/goal_database.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 18);
final _start = LocalDate(2027, 1, 4);
final _weekEnd = LocalDate(2027, 1, 23);
final _lastDate = LocalDate(9999, 12, 31);

/// A calendar whose days begin 13 hours late, but only in a worker isolate, so
/// that a result shows where the calculation ran.
DateTime _workerStartOfDay(LocalDate date) =>
    Isolate.current.debugName == goalWorkerLabel
    ? utcStartOfDay(date).add(const Duration(hours: 13))
    : utcStartOfDay(date);

class _RateTasks extends FakeCompletions {
  final slotRanges = <LocalDateRange>[];
  final scheduleRanges = <LocalDateRange>[];
  final requestedTasks = <Set<TaskId>?>[];

  @override
  Future<TaskResult<List<OccurrenceSlot>>> loadOccurrenceSlots(
    LocalDateRange range, {
    Set<TaskId>? taskIds,
  }) {
    slotRanges.add(range);
    requestedTasks.add(taskIds);
    return super.loadOccurrenceSlots(range, taskIds: taskIds);
  }

  @override
  Future<TaskResult<List<TaskScheduleSnapshot>>> loadScheduleSnapshot(
    LocalDateRange range, {
    Set<TaskId>? taskIds,
  }) {
    scheduleRanges.add(range);
    requestedTasks.add(taskIds);
    return super.loadScheduleSnapshot(range, taskIds: taskIds);
  }
}

void main() {
  test(
    'loads slots and schedules once only for rate goal dates and tasks',
    () async {
      final goals = FakeGoals()
        ..goals.addAll([
          testGoal('rate', kind: GoalMeasureKind.completionRate, target: 80),
          testGoal(
            'rate2',
            kind: GoalMeasureKind.completionRate,
            target: 75,
            tasks: ['other'],
            start: LocalDate(2027, 1, 10),
          ),
          testGoal('time', tasks: ['unrelated']),
        ]);
      final tasks = _RateTasks();
      GoalCalculation? observed;
      final load = LoadGoalProgress(
        goals,
        FakeLogs(),
        tasks,
        clock: () => _now,
        startOfDay: utcStartOfDay,
        calculate: (input) async {
          observed = input;
          return calculateGoals(input);
        },
      );
      await load.executeAll();
      expect(tasks.slotRanges, [
        LocalDateRange(_start, LocalDate(2027, 1, 20)),
      ]);
      expect(tasks.scheduleRanges, tasks.slotRanges);
      expect(tasks.requestedTasks, [
        {TaskId('study'), TaskId('other')},
        {TaskId('study'), TaskId('other')},
      ]);
      expect(observed!.activity.slots, isEmpty);
      goals.goals.removeWhere(
        (g) => g.measure.kind == GoalMeasureKind.completionRate,
      );
      await load.executeAll();
      expect(tasks.slotRanges, hasLength(1));
      expect(tasks.scheduleRanges, hasLength(1));
    },
  );

  test('an archived rate goal reads no dates after its archive', () async {
    final goals = FakeGoals()
      ..goals.add(
        testGoal(
          'rate',
          kind: GoalMeasureKind.completionRate,
          target: 80,
          state: GoalState.archived,
          archivedOn: LocalDate(2027, 1, 12),
        ),
      );
    final tasks = _RateTasks();
    final load = LoadGoalProgress(
      goals,
      FakeLogs(),
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    );
    await load.execute(GoalId('rate'));
    expect(
      tasks.slotRanges.single,
      LocalDateRange(_start, LocalDate(2027, 1, 12)),
    );
    expect(tasks.scheduleRanges, tasks.slotRanges);
  });

  test('unavailable rate occurrences fail the goal load', () async {
    final goals = FakeGoals()
      ..goals.add(
        testGoal('rate', kind: GoalMeasureKind.completionRate, target: 80),
      );
    final tasks = _RateTasks()
      ..failNext = TaskFailure(TaskFailureCode.storageUnavailable);
    final load = LoadGoalProgress(
      goals,
      FakeLogs(),
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    );
    await expectLater(
      load.execute(GoalId('rate')),
      throwsA(
        isA<GoalFailure>().having((e) => e.code, 'code', 'storageUnavailable'),
      ),
    );
  });
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late LoadGoalProgress load;
  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs();
    tasks = FakeCompletions();
    load = LoadGoalProgress(
      goals,
      logs,
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
    );
  });

  group('worker isolate', () {
    Future<double> actual(LoadGoalProgress load) async {
      goals.goals.add(testGoal('goal'));
      logs.logs.add(studyLog('sunday', LocalDate(2027, 1, 17), hours: 2));
      return (await load.execute(GoalId('goal'))).progress.current!.actual!;
    }

    test('runs the calculation off the calling isolate', () async {
      final worker = LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => _now,
        startOfDay: _workerStartOfDay,
      );
      // Late days push the Sunday log onto the previous Saturday, but only in
      // a worker.
      expect(await actual(worker), 0);
    });

    test('can run inline, as tests with a faked clock need', () async {
      final inline = LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => _now,
        startOfDay: _workerStartOfDay,
        calculate: calculateInline,
      );
      expect(await actual(inline), 7200);
    });
  });

  group('one goal', () {
    test('day over reaches both single and overview calculations', () async {
      goals.goals.add(testGoal('goal'));
      final inline = LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => _now,
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      );
      final single = await inline.execute(
        GoalId('goal'),
        asOf: _weekEnd,
        dayOver: true,
      );
      final overview = await inline.executeAll(asOf: _weekEnd, dayOver: true);
      expect(single.progress.current!.result, GoalResult.notMet);
      expect(overview.goals.single.progress.current!.result, GoalResult.notMet);
      expect(single.progress.pacePerDay, isNull);
      expect(overview.goals.single.progress.pacePerDay, isNull);
    });
    test('measures the logs of its linked tasks over its span', () async {
      goals.goals.add(testGoal('goal', tasks: ['study', 'reading']));
      logs.logs.addAll([
        studyLog('first', LocalDate(2027, 1, 5), hours: 2),
        studyLog('now', LocalDate(2027, 1, 18), taskId: 'reading', hours: 3),
      ]);

      final standing = await load.execute(GoalId('goal'));

      expect(standing.goal.id, GoalId('goal'));
      expect(standing.progress.current!.actual, 3 * 3600);
      expect(standing.progress.history.map((p) => p.actual), [7200, 0]);
      expect(logs.logRequests, [
        ('reading,study', LocalDateRange(_start, _weekEnd)),
      ]);
      expect(logs.setupRequests, [
        {'study', 'reading'},
      ]);
      expect(tasks.requests, isEmpty);
    });

    test('a fixed goal spans its own dates, or has no last date', () async {
      goals.goals.addAll([
        testGoal(
          'ending',
          cadence: GoalCadence.fixed,
          end: LocalDate(2027, 12, 31),
        ),
        testGoal('open', cadence: GoalCadence.fixed),
      ]);

      await load.execute(GoalId('ending'));
      await load.execute(GoalId('open'));

      expect(logs.logRequests.map((r) => r.$2), [
        LocalDateRange(_start, LocalDate(2027, 12, 31)),
        LocalDateRange(_start, _lastDate),
      ]);
    });

    test('a goal that has not started spans its first period', () async {
      goals.goals.add(
        testGoal(
          'goal',
          cadence: GoalCadence.month,
          start: LocalDate(2027, 3, 10),
        ),
      );

      final standing = await load.execute(GoalId('goal'));

      expect(standing.progress.current, isNull);
      expect(
        logs.logRequests.single.$2,
        LocalDateRange(LocalDate(2027, 3, 10), LocalDate(2027, 3, 31)),
      );
    });

    test('a metric goal loads the full history of each task', () async {
      final reading = builtinTaskTypes().singleWhere((t) => t.name == 'Book');
      logs.setups['book'] = TrackingSetup(
        type: reading,
        values: const {'totalPages': 300},
      );
      ActivityLog page(String id, DateTime at, int number) => ActivityLog(
        id: id,
        taskId: 'book',
        recordedAt: at,
        type: reading,
        values: {'currentPage': number},
      );
      // Pages read this week follow from the page reached long before.
      logs.logs.addAll([
        page('old', DateTime.utc(2026, 5, 1, 12), 100),
        page('new', DateTime.utc(2027, 1, 19, 12), 130),
      ]);
      goals.goals.add(
        testGoal(
          'pages',
          kind: GoalMeasureKind.metric,
          metric: 'currentPage',
          tasks: ['book'],
          target: 50,
        ),
      );

      final standing = await load.execute(GoalId('pages'));

      expect(standing.progress.current!.actual, 30);
      expect(logs.logRequests, [('book', null)]);
    });

    test('an occurrence goal loads occurrences over its span only', () async {
      goals.goals.add(
        testGoal('done', kind: GoalMeasureKind.occurrences, target: 3),
      );
      tasks.completed.add((
        taskId: TaskId('study'),
        effectiveDate: LocalDate(2027, 1, 18),
      ));

      final standing = await load.execute(GoalId('done'));

      expect(standing.progress.current!.actual, 1);
      expect(tasks.requests, [('study', LocalDateRange(_start, _weekEnd))]);
      expect(logs.logRequests, isEmpty);
      expect(logs.setupRequests, [
        {'study'},
      ]);
    });

    test('a time goal learns that a task no longer records time', () async {
      logs.setups['study'] = TrackingSetup(type: generalTaskType());
      goals.goals.add(testGoal('goal'));

      final standing = await load.execute(GoalId('goal'));

      expect(standing.progress.notices, [
        (taskId: TaskId('study'), kind: GoalNoticeKind.taskNoLongerRecordsTime),
      ]);
    });
  });

  group('all goals', () {
    test('loads each log once and totals shared activity once', () async {
      logs.setups['study'] = TrackingSetup(type: studyType());
      goals.goals.addAll([
        testGoal('weekly'),
        testGoal('shared', tasks: ['study', 'reading'], start: _start),
        testGoal(
          'monthly',
          cadence: GoalCadence.month,
          start: LocalDate(2026, 12, 1),
          tasks: ['writing'],
        ),
        testGoal(
          'minutes',
          kind: GoalMeasureKind.metric,
          metric: 'duration',
          tasks: ['reading'],
          target: 100,
        ),
        testGoal('old', state: GoalState.archived, tasks: ['gone']),
      ]);
      logs.logs.addAll([
        studyLog('a', LocalDate(2027, 1, 18), hours: 2),
        studyLog('b', LocalDate(2027, 1, 19), taskId: 'reading'),
        studyLog('c', LocalDate(2026, 12, 2), taskId: 'writing'),
      ]);

      final overview = await load.executeAll();

      expect(overview.goals.map((g) => g.goal.id.value), [
        'weekly',
        'shared',
        'monthly',
        'minutes',
      ]);
      expect(overview.goals.map((g) => g.progress.current!.actual), [
        7200,
        10800,
        0,
        3600,
      ]);
      final weeklyTime = overview.totals.first;
      expect(weeklyTime.actual, 10800);
      expect(weeklyTime.target, 72000);
      expect(weeklyTime.overlaps, isTrue);
      expect(overview.totals, hasLength(3));
      expect(logs.logRequests, [
        ('reading', null),
        (
          'study,writing',
          LocalDateRange(LocalDate(2026, 12, 1), LocalDate(2027, 1, 31)),
        ),
      ]);
      expect(logs.setupRequests, [
        {'study', 'reading', 'writing'},
      ]);
    });

    test('loads each occurrence once across occurrence goals', () async {
      goals.goals.addAll([
        testGoal('weekly', kind: GoalMeasureKind.occurrences, target: 3),
        testGoal('other', kind: GoalMeasureKind.occurrences, target: 3),
        testGoal(
          'yearly',
          kind: GoalMeasureKind.occurrences,
          cadence: GoalCadence.year,
          start: LocalDate(2026, 6, 1),
          target: 100,
        ),
      ]);
      tasks.completed.add((
        taskId: TaskId('study'),
        effectiveDate: LocalDate(2027, 1, 18),
      ));

      final overview = await load.executeAll();

      expect(overview.totals.map((t) => t.actual), [1, 1]);
      expect(tasks.requests, [
        (
          'study',
          LocalDateRange(LocalDate(2026, 6, 1), LocalDate(2027, 12, 31)),
        ),
      ]);
    });

    test('measures archived goals only up to the archive date', () async {
      goals.goals.add(
        testGoal(
          'old',
          state: GoalState.archived,
          archivedOn: LocalDate(2027, 1, 6),
        ),
      );
      logs.logs.addAll([
        studyLog('before', LocalDate(2027, 1, 5), hours: 1),
        studyLog('after', LocalDate(2027, 1, 7), hours: 2),
      ]);

      final standing = await load.execute(GoalId('old'));

      expect(standing.progress.current!.actual, 3600);
      expect(standing.progress.history, isEmpty);
    });

    test('can include archived goals, without measuring them', () async {
      goals.goals.addAll([
        testGoal('weekly'),
        testGoal('old', state: GoalState.archived, tasks: ['gone']),
      ]);

      expect((await load.executeAll()).archived, isEmpty);
      logs.logRequests.clear();
      logs.setupRequests.clear();
      final overview = await load.executeAll(includeArchived: true);

      expect(overview.archived.map((g) => g.id.value), ['old']);
      expect(overview.goals.map((g) => g.goal.id.value), ['weekly']);
      expect(overview.totals.single.target, 36000);
      expect(logs.setupRequests, [
        {'study'},
      ]);
      expect(logs.logRequests.map((r) => r.$1), ['study']);
    });

    test('reads nothing more without goals or linked tasks', () async {
      expect((await load.executeAll()).goals, isEmpty);
      goals.goals.add(testGoal('empty', tasks: []));

      final overview = await load.executeAll();

      expect(overview.goals.single.progress.current!.actual, 0);
      expect(logs.logRequests, isEmpty);
      expect(logs.setupRequests, isEmpty);
      expect(tasks.requests, isEmpty);
    });
  });

  group('failures', () {
    Matcher fails(String code) =>
        throwsA(isA<GoalFailure>().having((e) => e.code, 'code', code));

    test('an unknown goal is not found', () async {
      await expectLater(load.execute(GoalId('missing')), fails('notFound'));
    });

    test('unreadable logs make storage unavailable', () async {
      goals.goals.add(testGoal('goal'));
      logs.failure = const TrackingFailure('validation');

      await expectLater(load.executeAll(), fails('storageUnavailable'));
    });

    test('unreadable occurrences make storage unavailable', () async {
      goals.goals.add(testGoal('goal', kind: GoalMeasureKind.occurrences));
      tasks.failNext = TaskFailure(TaskFailureCode.storageUnavailable);

      await expectLater(load.executeAll(), fails('storageUnavailable'));
    });
  });

  test('editing or deleting a log changes the next result', () async {
    final directory = await Directory('../.scratches').createTemp('progress-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
    final db = sqlite3.open(path);
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('study','Study','2027-01-01')",
    );
    db.close();
    final tracking = TrackingRepository(TrackingDatabase(path));
    final stored = GoalRepository(
      GoalDatabase(path),
      newId: () => 'id',
      clock: () => _now,
    );
    final occurrences = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(tracking.dispose);
    addTearDown(stored.dispose);
    addTearDown(occurrences.dispose);
    await tracking.saveType(
      TaskType(
        id: 'timed',
        name: 'Timed',
        icon: 'book',
        fields: [studyType().sessionDurationField!],
      ),
    );
    final type = (await tracking.loadTypes()).singleWhere(
      (t) => t.id == 'timed',
    );
    final setup = sqlite3.open(path);
    setup.execute('UPDATE tasks SET tracking_setup=?', [
      jsonEncode(encodeTrackingSetup(TrackingSetup(type: type))),
    ]);
    setup.close();
    await stored.saveGoal(testGoal('goal'));
    final progress = LoadGoalProgress(
      stored,
      tracking,
      occurrences,
      clock: () => _now,
      startOfDay: utcStartOfDay,
    );
    Future<double> actual() async =>
        (await progress.execute(GoalId('goal'))).progress.current!.actual!;
    Future<void> save(num seconds, {int? expected}) => tracking.saveLog(
      ActivityLog(
        id: 'log',
        taskId: 'study',
        recordedAt: DateTime.utc(2027, 1, 19, 9),
        type: type,
        values: {'duration': seconds},
        revision: expected ?? 0,
      ),
      taskRevision: 0,
      expected: expected,
      now: _now,
    );

    await save(3600);
    expect(await actual(), 3600);

    await save(1800, expected: 0);
    expect(await actual(), 1800);

    await tracking.deleteLog((await tracking.loadLogs({'study'})).single, 0);
    expect(await actual(), 0);
  });

  test('exceeding a target leaves its task and occurrences unchanged '
      '(AC-GOL-017)', () async {
    final directory = await Directory('../.scratches').createTemp('exceeded-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    db.execute(
      "INSERT INTO tasks(id,title,start_date) VALUES ('study','Study','2027-01-01')",
    );
    db.execute(
      'INSERT INTO task_occurrences(id,task_id,scheduled_date,effective_date) '
      "VALUES ('o1','study','2027-01-19','2027-01-19')",
    );
    List<Object?> snapshot() => [
      for (final table in ['tasks', 'task_occurrences'])
        [
          for (final row in db.select('SELECT * FROM $table ORDER BY id'))
            Map<String, Object?>.from(row),
        ],
    ];
    final before = snapshot();

    final tracking = TrackingRepository(TrackingDatabase(path));
    final stored = GoalRepository(
      GoalDatabase(path),
      newId: () => 'id',
      clock: () => _now,
    );
    final occurrences = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(tracking.dispose);
    addTearDown(stored.dispose);
    addTearDown(occurrences.dispose);
    await stored.saveGoal(testGoal('goal', target: 3600));
    logs = FakeLogs()
      ..logs.add(studyLog('log', LocalDate(2027, 1, 19), hours: 2));
    final progress = await LoadGoalProgress(
      stored,
      logs,
      occurrences,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    ).execute(GoalId('goal'));

    expect(progress.progress.current!.percent, 200);
    expect(progress.progress.current!.result, GoalResult.exceeded);
    expect(snapshot(), before);
  });
}
