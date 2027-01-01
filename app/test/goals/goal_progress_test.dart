import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:flutter_test/flutter_test.dart';

// 2027-01-03 is a Sunday, the first day of a goal week.
final _sunday = LocalDate(2027, 1, 3);
final _wednesday = _sunday.addDays(3);
final _saturday = _sunday.addDays(6);

LocalDate _week(int index, [int day = 0]) => _sunday.addDays(index * 7 + day);

var _ids = 0;

ActivityLog _log(
  LocalDate date, {
  String task = 'english',
  int minutes = 30,
  TaskType? type,
  Map<String, Object?>? values,
}) => ActivityLog(
  id: 'log${_ids++}',
  taskId: task,
  // Device-local wall time, so it holds in any device time zone.
  recordedAt: DateTime(date.year, date.month, date.day, 12),
  type: type ?? _study,
  values: values ?? {'duration': minutes * 60},
);

final _study = TaskType(
  id: 'study',
  name: 'Study',
  icon: 'study',
  fields: [
    TrackingField(
      id: 'duration',
      label: 'Duration',
      kind: FieldKind.duration,
      scope: FieldScope.log,
      unit: 'seconds',
    ),
    TrackingField(
      id: 'words',
      label: 'Words',
      kind: FieldKind.number,
      scope: FieldScope.log,
      unit: 'words',
    ),
    TrackingField(
      id: 'chapters',
      label: 'Chapters',
      kind: FieldKind.number,
      scope: FieldScope.log,
      unit: 'words',
      whole: true,
    ),
  ],
);

Goal _goal({
  String id = 'goal',
  GoalMeasureKind kind = GoalMeasureKind.time,
  GoalCadence cadence = GoalCadence.week,
  LocalDate? startDate,
  LocalDate? endDate,
  GoalState state = GoalState.active,
  LocalDate? archivedOn,
  List<String> tasks = const ['english'],
  String metricId = 'words',
  String unit = 'words',
  num target = 150 * 60,
  List<GoalTarget>? targets,
  List<GoalBreak> breaks = const [],
}) {
  final metric = kind == GoalMeasureKind.metric;
  final start = startDate ?? _sunday;
  return Goal(
    id: GoalId(id),
    title: 'Goal',
    measure: GoalMeasure(kind, unit: metric ? unit : null),
    cadence: cadence,
    startDate: start,
    endDate: endDate,
    state: state,
    archivedOn: archivedOn,
    tasks: [
      for (final t in tasks)
        GoalTaskLink(TaskId(t), metricId: metric ? metricId : null),
    ],
    targets: targets ?? [GoalTarget(start, target.toDouble())],
    breaks: breaks,
  );
}

GoalBreak _break(LocalDate from, LocalDate until, [String id = 'break']) =>
    GoalBreak(id: id, kind: GoalBreakKind.manual, from: from, until: until);

GoalBreak _pause(LocalDate from, [LocalDate? until]) =>
    GoalBreak(id: 'pause', kind: GoalBreakKind.pause, from: from, until: until);

void main() {
  test('closed rate compares at 80 and 79 and omits empty periods', () {
    GoalActivity activity(int completed) => GoalActivity(
      slots: [
        for (var i = 0; i < 100; i++)
          (
            taskId: TaskId('task-$i'),
            scheduledDate: _sunday,
            effectiveDate: _sunday,
            completed: i < completed,
            deleted: false,
          ),
      ],
    );
    final goal = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      tasks: [for (var i = 0; i < 100; i++) 'task-$i'],
    );
    final met = goalProgress(goal, activity(80), _week(1));
    final missed = goalProgress(goal, activity(79), _week(1));
    final empty = goalProgress(goal, const GoalActivity(), _week(1));
    expect(
      (met.history.single.actual, met.history.single.result),
      (80, GoalResult.met),
    );
    expect(
      (missed.history.single.actual, missed.history.single.result),
      (79, GoalResult.notMet),
    );
    expect(
      (
        empty.history.single.actual,
        empty.history.single.result,
        empty.consistency,
      ),
      (null, null, null),
    );
    expect(met.consistency!.met, 1);
    expect(missed.consistency!.met, 0);
    expect(goalTotals([goal], activity(80), _week(1)), isEmpty);
  });

  test('rate starts at goal start and stops at archive and past dates', () {
    final goal = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      startDate: _week(0, 2),
    );
    final activity = GoalActivity(
      slots: [
        for (var i = 0; i < 7; i++)
          (
            taskId: TaskId('english'),
            scheduledDate: _week(0, i),
            effectiveDate: _week(0, i),
            completed: i == 2,
            deleted: false,
          ),
      ],
    );
    final past = goalProgress(
      goal,
      activity,
      _week(0, 3),
      dayOver: true,
    ).current!;
    expect((past.planned, past.completed, past.actual), (2, 1, 50));
    final archived = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      startDate: _week(0, 2),
      state: GoalState.archived,
      archivedOn: _week(0, 3),
    );
    final result = goalProgress(archived, activity, _week(1)).current!;
    expect(
      (result.planned, result.completed, result.actual, result.result),
      (2, 1, 50, GoalResult.notMet),
    );
  });

  test('a fully broken rate period is excluded from consistency', () {
    final goal = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      breaks: [_break(_sunday, _saturday)],
    );
    final result = goalProgress(goal, const GoalActivity(), _week(1));
    expect(result.history.single.result, GoalResult.onBreak);
    expect(result.consistency, isNull);
  });

  test('a rate goal archived today counts only through today', () {
    final goal = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      state: GoalState.archived,
      archivedOn: _wednesday,
    );
    final activity = GoalActivity(
      slots: [
        (
          taskId: TaskId('english'),
          scheduledDate: _sunday,
          effectiveDate: _sunday,
          completed: true,
          deleted: false,
        ),
        (
          taskId: TaskId('english'),
          scheduledDate: _saturday,
          effectiveDate: _saturday,
          completed: false,
          deleted: false,
        ),
      ],
    );
    final result = goalProgress(goal, activity, _wednesday).current!;
    expect(
      (result.planned, result.completed, result.result),
      (1, 1, GoalResult.inProgress),
    );
  });
  test('rate excludes break dates and future dates', () {
    final goal = _goal(
      kind: GoalMeasureKind.completionRate,
      target: 80,
      breaks: [_break(_week(0, 1), _week(0, 1))],
    );
    final activity = GoalActivity(
      slots: [
        for (var i = 0; i < 5; i++)
          (
            taskId: TaskId('english'),
            scheduledDate: _week(0, i),
            effectiveDate: _week(0, i),
            completed: i == 0,
            deleted: false,
          ),
      ],
    );
    final result = goalProgress(goal, activity, _week(0, 2)).current!;
    expect(result.planned, 2);
    expect(result.completed, 1);
    expect(result.actual, 50);
    expect(result.result, GoalResult.inProgress);
    expect(
      goalProgress(goal, activity, _week(1)).history.single.result,
      GoalResult.notMet,
    );
  });
  test(
    'completion rate uses elapsed planned occurrences and closes at target',
    () {
      final goal = _goal(kind: GoalMeasureKind.completionRate, target: 80);
      final activity = GoalActivity(
        slots: [
          for (var i = 0; i < 5; i++)
            (
              taskId: TaskId('english'),
              scheduledDate: _week(0, i),
              effectiveDate: _week(0, i),
              completed: i < 4,
              deleted: false,
            ),
        ],
      );
      final current = goalProgress(goal, activity, _saturday).current!;
      expect(current.actual, 80);
      expect(current.result, GoalResult.inProgress);
      expect(current.planned, 5);
      expect(current.completed, 4);
      final closed = goalProgress(
        goal,
        activity,
        _saturday,
        dayOver: true,
      ).current!;
      expect(closed.result, GoalResult.met);
      expect(
        goalProgress(
          goal,
          const GoalActivity(),
          _saturday,
          dayOver: true,
        ).current!.actual,
        isNull,
      );
    },
  );
  test(
    'a day over closes the current period without duplicating it in history',
    () {
      final goal = _goal();
      final during = goalProgress(goal, const GoalActivity(), _saturday);
      final closed = goalProgress(
        goal,
        const GoalActivity(),
        _saturday,
        dayOver: true,
      );
      expect(during.current!.result, GoalResult.inProgress);
      expect(during.pacePerDay, isNotNull);
      expect(closed.current!.result, GoalResult.notMet);
      expect(closed.pacePerDay, isNull);
      expect(closed.pacePerWeek, isNull);
      expect(closed.history, isEmpty);
      expect(closed.consistency, isNull);
    },
  );

  test('a fixed period ending before or at the end of the day has no pace', () {
    final goal = _goal(cadence: GoalCadence.fixed, endDate: _saturday);
    for (final progress in [
      goalProgress(goal, const GoalActivity(), _saturday, dayOver: true),
      goalProgress(goal, const GoalActivity(), _saturday.addDays(1)),
    ]) {
      expect(progress.current!.result, GoalResult.notMet);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
    }
  });

  test(
    'a closed calendar period stays current and is excluded from history',
    () {
      final progress = goalProgress(
        _goal(),
        const GoalActivity(),
        _week(2, 6),
        dayOver: true,
      );
      expect(progress.current!.start, _week(2));
      expect(progress.history.map((period) => period.start), [
        _week(0),
        _week(1),
      ]);
      expect(
        progress.history.any(
          (period) => period.start == progress.current!.start,
        ),
        isFalse,
      );
    },
  );

  test('a closed yearly period has neither daily nor weekly pace', () {
    final date = LocalDate(2027, 12, 31);
    final progress = goalProgress(
      _goal(cadence: GoalCadence.year, startDate: LocalDate(2027, 1, 1)),
      const GoalActivity(),
      date,
      dayOver: true,
    );
    expect(progress.current!.result, GoalResult.notMet);
    expect(progress.pacePerDay, isNull);
    expect(progress.pacePerWeek, isNull);
  });

  test('a past day before a goal starts has no current period', () {
    final goal = _goal(startDate: _wednesday.addDays(1));
    final progress = goalProgress(
      goal,
      const GoalActivity(),
      _wednesday,
      dayOver: true,
    );
    expect(progress.current, isNull);
    expect(progress.history, isEmpty);
  });

  test('limits and missing readings do not produce misleading progress', () {
    Goal make(GoalMeasure measure, {String? sourceTypeId}) => Goal(
      id: GoalId('new'),
      title: 'New',
      measure: measure,
      cadence: GoalCadence.week,
      startDate: _sunday,
      sourceTypeId: sourceTypeId,
      tasks: sourceTypeId == null && measure.kind != GoalMeasureKind.level
          ? [GoalTaskLink(TaskId('english'))]
          : [],
      targets: [GoalTarget(_sunday, 1)],
    );
    final limit = make(
      const GoalMeasure(
        GoalMeasureKind.sessions,
        direction: GoalDirection.atMost,
      ),
    );
    for (final (count, result) in [
      (0, GoalResult.met),
      (1, GoalResult.met),
      (2, GoalResult.notMet),
    ]) {
      final activity = GoalActivity(
        logs: [for (var i = 0; i < count; i++) _log(_wednesday)],
      );
      final open = goalProgress(limit, activity, _wednesday);
      expect(open.current!.result, GoalResult.inProgress);
      expect(open.pacePerDay, isNull);
      expect(open.expected, isNull);
      expect(open.current!.remaining, count > 0 ? 0 : 1);
      final closed = goalProgress(limit, activity, _week(1));
      expect(closed.history.single.result, result);
      expect(closed.consistency!.eligible, 1);
    }
    final rate = make(const GoalMeasure(GoalMeasureKind.completionRate));
    final level = make(
      const GoalMeasure(
        GoalMeasureKind.level,
        unit: 'kg',
        reading: GoalReading.latest,
      ),
    );
    final byType = make(
      const GoalMeasure(
        GoalMeasureKind.sessions,
        direction: GoalDirection.atMost,
      ),
      sourceTypeId: 'study',
    );
    for (final goal in [rate, level, byType]) {
      final open = goalProgress(goal, const GoalActivity(), _wednesday);
      expect(open.current!.actual, isNull);
      expect(open.current!.result, GoalResult.inProgress);
      expect(open.current!.remaining, isNull);
      expect(open.current!.percent, isNull);
      expect(open.variance, isNull);
      expect(open.expected, isNull);
      expect(open.pacePerDay, isNull);
      final closed = goalProgress(goal, const GoalActivity(), _week(2));
      expect(closed.history.map((p) => p.result), everyElement(isNull));
      expect(closed.consistency, isNull);
    }
    expect(
      goalTotals(
        [limit, rate, level, byType],
        const GoalActivity(),
        _wednesday,
      ),
      isEmpty,
    );
    expect(
      goalTotals(
        [
          make(
            const GoalMeasure(GoalMeasureKind.sessions),
            sourceTypeId: 'study',
          ),
        ],
        const GoalActivity(),
        _wednesday,
      ),
      isEmpty,
    );
    final finished = make(const GoalMeasure(GoalMeasureKind.finishedTasks));
    expect(
      goalTotals([finished], const GoalActivity(), _wednesday).single.measure,
      GoalMeasureKind.finishedTasks,
    );
  });
  test('fixed limits and levels do not show expected progress or pace', () {
    for (final measure in [
      const GoalMeasure(
        GoalMeasureKind.sessions,
        direction: GoalDirection.atMost,
      ),
      const GoalMeasure(GoalMeasureKind.completionRate),
      const GoalMeasure(
        GoalMeasureKind.level,
        unit: 'kg',
        reading: GoalReading.best,
      ),
    ]) {
      final goal = Goal(
        id: GoalId('fixed'),
        title: 'Fixed',
        measure: measure,
        cadence: GoalCadence.fixed,
        startDate: _sunday,
        endDate: _week(2),
        tasks: measure.kind == GoalMeasureKind.level
            ? [GoalTaskLink(TaskId('english'), metricId: 'weight')]
            : [GoalTaskLink(TaskId('english'))],
        targets: [GoalTarget(_sunday, 5)],
      );
      final progress = goalProgress(goal, const GoalActivity(), _wednesday);
      expect(progress.expected, isNull);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
      expect(progress.variance, isNull);
    }
    final level = GoalPeriodResult(
      start: _sunday,
      end: _saturday,
      target: 10,
      actual: 8,
      result: GoalResult.inProgress,
      isLevel: true,
    );
    expect(level.percent, isNull);
  });
  test(
    'limits close without exceeding and missing readings have no result',
    () {
      Goal goal(GoalMeasure measure) => Goal(
        id: GoalId('new'),
        title: 'New',
        measure: measure,
        cadence: GoalCadence.week,
        startDate: _sunday,
        tasks: [GoalTaskLink(TaskId('english'))],
        targets: [GoalTarget(_sunday, 1)],
      );
      final limit = goal(
        const GoalMeasure(
          GoalMeasureKind.sessions,
          direction: GoalDirection.atMost,
        ),
      );
      final open = goalProgress(
        limit,
        const GoalActivity(),
        _wednesday,
      ).current!;
      expect(open.result, GoalResult.inProgress);
      expect(
        goalProgress(
          limit,
          const GoalActivity(),
          _week(1),
        ).history.single.result,
        GoalResult.met,
      );
      final rate = goal(const GoalMeasure(GoalMeasureKind.completionRate));
      final progress = goalProgress(rate, const GoalActivity(), _week(1));
      expect(progress.history.single.actual, isNull);
      expect(progress.history.single.result, isNull);
      expect(progress.consistency, isNull);
      expect(
        goalTotals([limit, rate], const GoalActivity(), _wednesday),
        isEmpty,
      );
    },
  );
  test('saved readings still add up and show a notice', () {
    final type = TaskType(
      id: 'weight',
      name: 'Weight',
      icon: 'task',
      fields: [
        TrackingField(
          id: 'weight',
          label: 'Weight',
          kind: FieldKind.number,
          scope: FieldScope.log,
          unit: 'kg',
          summary: MetricSummary.latest,
        ),
      ],
    );
    final goal = _goal(
      kind: GoalMeasureKind.metric,
      metricId: 'weight',
      unit: 'kg',
      target: 78,
    );
    final activity = GoalActivity(
      setups: {TaskId('english'): TrackingSetup(type: type)},
      logs: [
        _log(_sunday, type: type, values: {'weight': 80}),
        _log(_wednesday, type: type, values: {'weight': 79}),
      ],
    );
    final progress = goalProgress(goal, activity, _wednesday);
    expect(progress.current!.actual, 159);
    expect(progress.current!.result, GoalResult.exceeded);
    expect(
      progress.notices.map((n) => n.kind),
      contains(GoalNoticeKind.addsReadings),
    );
  });

  test('an exercise weight without logs has no reading notice', () {
    final gym = builtinTaskTypes().singleWhere((t) => t.name == 'Gym');
    final goal = _goal(
      kind: GoalMeasureKind.metric,
      metricId: 'sets:Squat:kg:weight',
      unit: 'kg',
    );
    final progress = goalProgress(
      goal,
      GoalActivity(setups: {TaskId('english'): TrackingSetup(type: gym)}),
      _wednesday,
    );
    expect(
      progress.notices.map((n) => n.kind),
      isNot(contains(GoalNoticeKind.addsReadings)),
    );
  });

  group('current period', () {
    test('shows actual, remaining, percentage and daily pace', () {
      final progress = goalProgress(
        _goal(),
        GoalActivity(
          logs: [_log(_sunday), _log(_sunday.addDays(1), minutes: 60)],
        ),
        _wednesday,
      );
      final current = progress.current!;
      expect(current.start, _sunday);
      expect(current.end, _saturday);
      expect(current.target, 150 * 60);
      expect(current.actual, 90 * 60);
      expect(current.remaining, 60 * 60);
      expect(current.percent, 60);
      expect(current.result, GoalResult.inProgress);
      // Wednesday to Saturday.
      expect(progress.pacePerDay, 15 * 60);
      expect(progress.pacePerWeek, isNull);
      expect(progress.history, isEmpty);
    });

    test('shows more than 100 % as exceeded, without pace', () {
      final progress = goalProgress(
        _goal(target: 60 * 60),
        GoalActivity(logs: [_log(_sunday, minutes: 120)]),
        _wednesday,
      );
      expect(progress.current!.percent, 200);
      expect(progress.current!.remaining, 0);
      expect(progress.current!.result, GoalResult.exceeded);
      expect(progress.pacePerDay, isNull);
    });

    test('is met when the target is reached exactly, without pace', () {
      final progress = goalProgress(
        _goal(cadence: GoalCadence.year, target: 30 * 60),
        GoalActivity(logs: [_log(_sunday)]),
        _wednesday,
      );
      expect(progress.current!.result, GoalResult.met);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
    });

    test('is met when decimal values add up to the target', () {
      final progress = goalProgress(
        _goal(kind: GoalMeasureKind.metric, target: 0.8),
        GoalActivity(
          logs: [
            _log(_sunday, values: {'words': 0.7}),
            _log(_sunday, values: {'words': 0.1}),
          ],
        ),
        _wednesday,
      );
      expect(progress.current!.result, GoalResult.met);
      expect(progress.current!.remaining, 0);
      expect(progress.current!.percent, 100);
    });

    test('requires the full target in a first period started mid-way', () {
      final progress = goalProgress(
        _goal(startDate: _wednesday.addDays(1)),
        const GoalActivity(),
        _wednesday,
      );
      expect(progress.current!.start, _sunday);
      expect(progress.current!.target, 150 * 60);
      // Only Thursday to Saturday can still count.
      expect(progress.pacePerDay, 50 * 60);
    });

    test('does not exist before the first period', () {
      final progress = goalProgress(
        _goal(startDate: _week(2)),
        const GoalActivity(),
        _wednesday,
      );
      expect(progress.current, isNull);
      expect(progress.history, isEmpty);
      expect(progress.pacePerDay, isNull);
    });
  });

  group('history and consistency', () {
    test('shows a closed week without activity as not met with zero', () {
      final progress = goalProgress(_goal(), const GoalActivity(), _week(1));
      final closed = progress.history.single;
      expect(closed.start, _sunday);
      expect(closed.actual, 0);
      expect(closed.percent, 0);
      expect(closed.result, GoalResult.notMet);
      expect(progress.consistency!.met, 0);
      expect(progress.consistency!.eligible, 1);
    });

    test('shows a covered week as a break and leaves it out', () {
      final progress = goalProgress(
        _goal(
          breaks: [
            // Two adjoining breaks cover the second week together.
            _break(_week(1), _week(1, 2), 'a'),
            _break(_week(1, 3), _week(1, 6), 'b'),
          ],
        ),
        GoalActivity(logs: [_log(_sunday, minutes: 150)]),
        _week(2),
      );
      expect(progress.history.map((p) => p.result), [
        GoalResult.met,
        GoalResult.onBreak,
      ]);
      expect(progress.consistency!.met, 1);
      expect(progress.consistency!.eligible, 1);
      expect(progress.consistency!.rate, 1);
    });

    test('keeps the full target for a partly covered week', () {
      final progress = goalProgress(
        _goal(breaks: [_break(_sunday, _sunday.addDays(1))]),
        const GoalActivity(),
        _week(1),
      );
      expect(progress.history.single.target, 150 * 60);
      expect(progress.history.single.result, GoalResult.notMet);
    });

    test('counts met and exceeded weeks, but not the current one', () {
      final progress = goalProgress(
        _goal(),
        GoalActivity(
          logs: [
            _log(_week(0), minutes: 150),
            _log(_week(1), minutes: 200),
            _log(_week(3), minutes: 150),
          ],
        ),
        _week(3),
      );
      expect(progress.current!.result, GoalResult.met);
      expect(progress.consistency!.met, 2);
      expect(progress.consistency!.eligible, 3);
    });

    test('has no consistency without a closed eligible period', () {
      expect(
        goalProgress(_goal(), const GoalActivity(), _wednesday).consistency,
        isNull,
      );
      final onBreak = goalProgress(
        _goal(breaks: [_break(_sunday, _saturday)]),
        const GoalActivity(),
        _week(1),
      );
      expect(onBreak.consistency, isNull);
    });

    test('shows the paused weeks as breaks after resuming', () {
      final progress = goalProgress(
        _goal(breaks: [_pause(_week(0, 3), _week(3, 2))]),
        const GoalActivity(),
        _week(3, 3),
      );
      expect(progress.history.map((p) => p.result), [
        GoalResult.notMet,
        GoalResult.onBreak,
        GoalResult.onBreak,
      ]);
      expect(progress.current!.result, GoalResult.inProgress);
    });

    test('shows the current week of an open pause as a break', () {
      final progress = goalProgress(
        _goal(state: GoalState.paused, breaks: [_pause(_wednesday)]),
        const GoalActivity(),
        _week(1, 1),
      );
      expect(progress.current!.result, GoalResult.onBreak);
      expect(progress.pacePerDay, isNull);
    });

    test('leaves break days out of the remaining days', () {
      final progress = goalProgress(
        _goal(breaks: [_break(_saturday.addDays(-1), _saturday)]),
        const GoalActivity(),
        _wednesday,
      );
      // Wednesday and Thursday.
      expect(progress.pacePerDay, 75 * 60);
    });
  });

  group('target revisions', () {
    test('applies a change from the start of its week only', () {
      final goal = _goal().reviseTarget(180 * 60, _week(2, 3));
      final progress = goalProgress(goal, const GoalActivity(), _week(2, 3));
      expect(progress.history.map((p) => p.target), [150 * 60, 150 * 60]);
      expect(progress.current!.target, 180 * 60);
    });

    test('keeps a missed week not met when the target is lowered', () {
      final goal = _goal().reviseTarget(30 * 60, _week(1));
      final progress = goalProgress(
        goal,
        GoalActivity(logs: [_log(_sunday)]),
        _week(1),
      );
      expect(progress.history.single.result, GoalResult.notMet);
    });

    test('gives periods before the first revision no target', () {
      final progress = goalProgress(
        _goal(targets: [GoalTarget(_week(2), 150 * 60)]),
        GoalActivity(logs: [_log(_sunday)]),
        _week(3),
      );
      final early = progress.history.first;
      expect(early.actual, 30 * 60);
      expect(early.target, isNull);
      expect(early.remaining, isNull);
      expect(early.percent, isNull);
      expect(early.result, isNull);
      expect(progress.consistency!.eligible, 1);
    });

    test('has no pace in a current period without a target', () {
      final progress = goalProgress(
        _goal(targets: [GoalTarget(_week(2), 150 * 60)]),
        const GoalActivity(),
        _wednesday,
      );
      expect(progress.current!.result, GoalResult.inProgress);
      expect(progress.current!.percent, isNull);
      expect(progress.pacePerDay, isNull);
    });
  });

  group('fixed goals', () {
    final first = LocalDate(2027, 1, 1), last = LocalDate(2027, 12, 31);
    final june30 = LocalDate(2027, 6, 30);
    Goal annual({LocalDate? endDate, List<GoalBreak> breaks = const []}) =>
        _goal(
          cadence: GoalCadence.fixed,
          startDate: first,
          endDate: endDate,
          target: 828 * 3600,
          breaks: breaks,
        );
    final breaks = [
      _break(LocalDate(2027, 2, 7), LocalDate(2027, 2, 13), 'a'),
      _break(LocalDate(2027, 12, 19), LocalDate(2027, 12, 25), 'b'),
    ];

    test('expects progress over eligible days and shows both paces', () {
      final progress = goalProgress(
        annual(endDate: last, breaks: breaks),
        GoalActivity(logs: [_log(LocalDate(2027, 3, 1), minutes: 6000)]),
        june30,
      );
      // 180 days before 30 June, 7 of them on a break, of 365 - 14.
      final expected = 828 * 3600 * 173 / 351;
      expect(progress.expected, closeTo(expected, 1e-6));
      expect(progress.variance, closeTo(6000 * 60 - expected, 1e-6));
      // 185 days from 30 June, 7 of them on a break.
      final perDay = (828 * 3600 - 6000 * 60) / 178;
      expect(progress.pacePerDay, closeTo(perDay, 1e-6));
      expect(progress.pacePerWeek, closeTo(perDay * 7, 1e-6));
      expect(progress.consistency, isNull);
      expect(progress.history, isEmpty);
    });

    test('has no expected or required pace without an end date', () {
      final progress = goalProgress(
        annual(),
        GoalActivity(logs: [_log(LocalDate(2028, 3, 1))]),
        LocalDate(2028, 6, 1),
      );
      expect(progress.current!.end, isNull);
      expect(progress.current!.actual, 30 * 60);
      expect(progress.current!.result, GoalResult.inProgress);
      expect(progress.expected, isNull);
      expect(progress.variance, isNull);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
    });

    test('shows the final result without pace after the end date', () {
      final progress = goalProgress(
        annual(endDate: last),
        const GoalActivity(),
        LocalDate(2028, 1, 1),
      );
      expect(progress.current!.result, GoalResult.notMet);
      expect(progress.expected, 828 * 3600);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
    });

    test('still has a pace on the end date', () {
      final progress = goalProgress(
        annual(endDate: last),
        const GoalActivity(),
        last,
      );
      expect(progress.current!.result, GoalResult.inProgress);
      expect(progress.pacePerDay, 828 * 3600);
    });

    test('does not exist before the start date', () {
      final progress = goalProgress(
        annual(endDate: last),
        const GoalActivity(),
        first.addDays(-1),
      );
      expect(progress.current, isNull);
      expect(progress.expected, isNull);
    });

    test('is a break when breaks cover every day', () {
      final progress = goalProgress(
        annual(breaks: [_pause(first)]),
        const GoalActivity(),
        june30,
      );
      expect(progress.current!.result, GoalResult.onBreak);
    });

    test('shows the pace per week only beyond eight weeks', () {
      GoalProgress lasting(int days) => goalProgress(
        annual(endDate: first.addDays(days - 1)),
        const GoalActivity(),
        first,
      );
      expect(lasting(56).pacePerWeek, isNull);
      expect(lasting(57).pacePerWeek, isNotNull);
    });
  });

  group('archived goals', () {
    final archivedOn = _wednesday;
    Goal archived() => _goal(
      state: GoalState.archived,
      archivedOn: archivedOn,
      target: 100 * 60,
    );

    test('stop at the archive date, ignoring later activity', () {
      final progress = goalProgress(
        archived(),
        GoalActivity(
          logs: [
            _log(_sunday, minutes: 30),
            _log(archivedOn, minutes: 20),
            _log(archivedOn.addDays(1), minutes: 40),
            _log(_week(1), minutes: 60),
          ],
        ),
        _week(3),
      );

      expect(progress.history, isEmpty);
      expect(progress.current!.start, _sunday);
      expect(progress.current!.actual, 50 * 60);
      expect(progress.current!.result, GoalResult.notMet);
      expect(progress.pacePerDay, isNull);
      expect(progress.pacePerWeek, isNull);
    });

    test('keep the history before the archived period', () {
      final progress = goalProgress(
        _goal(
          state: GoalState.archived,
          archivedOn: _week(2, 3),
          target: 100 * 60,
        ),
        GoalActivity(logs: [_log(_week(1), minutes: 100)]),
        _week(6),
      );

      expect(progress.history.length, 2);
      expect(progress.history[1].result, GoalResult.met);
      expect(progress.current!.start, _week(2));
    });
  });

  group('pace', () {
    test('shows the pace per week for yearly goals', () {
      final progress = goalProgress(
        _goal(cadence: GoalCadence.year, target: 3600),
        const GoalActivity(),
        LocalDate(2027, 12, 18),
      );
      expect(progress.pacePerDay, closeTo(3600 / 14, 1e-9));
      expect(progress.pacePerWeek, closeTo(1800, 1e-9));
    });

    test('expects progress over the eligible days of a yearly goal', () {
      final first = LocalDate(2027, 1, 1);
      final progress = goalProgress(
        _goal(
          cadence: GoalCadence.year,
          startDate: first,
          target: 3650 * 60,
          breaks: [_break(LocalDate(2027, 1, 1), LocalDate(2027, 1, 10))],
        ),
        GoalActivity(logs: [_log(LocalDate(2027, 3, 1), minutes: 600)]),
        LocalDate(2027, 7, 1),
      );
      // 181 days before 1 July, 10 of them on a break, of 365 - 10.
      final expected = 3650 * 60 * 171 / 355;
      expect(progress.expected, closeTo(expected, 1e-6));
      expect(progress.variance, closeTo(600 * 60 - expected, 1e-6));
    });

    test('expects progress only from the start date of a yearly goal', () {
      final progress = goalProgress(
        _goal(
          cadence: GoalCadence.year,
          startDate: LocalDate(2027, 7, 1),
          target: 184 * 60,
        ),
        const GoalActivity(),
        LocalDate(2027, 10, 1),
      );
      // 92 of the 184 days from 1 July to 31 December have passed.
      expect(progress.expected, closeTo(92 * 60, 1e-6));
    });

    test('rounds counts up', () {
      for (final kind in [
        GoalMeasureKind.sessions,
        GoalMeasureKind.activeDays,
        GoalMeasureKind.occurrences,
      ]) {
        final progress = goalProgress(
          _goal(kind: kind, cadence: GoalCadence.year, target: 100),
          const GoalActivity(),
          LocalDate(2027, 12, 29),
        );
        expect(progress.pacePerDay, 34);
        expect(progress.pacePerWeek, 234);
      }
    });

    test('rounds up only metrics recorded in whole units', () {
      double pace(String metricId) => goalProgress(
        _goal(kind: GoalMeasureKind.metric, metricId: metricId, target: 10),
        GoalActivity(setups: {TaskId('english'): TrackingSetup(type: _study)}),
        _wednesday,
      ).pacePerDay!;
      expect(pace('chapters'), 3);
      expect(pace('words'), 2.5);
    });
  });

  group('notices', () {
    final general = {TaskId('english'): TrackingSetup()};
    final study = {TaskId('english'): TrackingSetup(type: _study)};

    test('names a task that no longer records time', () {
      final progress = goalProgress(
        _goal(),
        GoalActivity(setups: general, logs: [_log(_sunday)]),
        _wednesday,
      );
      expect(progress.current!.actual, 30 * 60);
      expect(progress.notices, [
        (
          taskId: TaskId('english'),
          kind: GoalNoticeKind.taskNoLongerRecordsTime,
        ),
      ]);
    });

    test('names a task whose metric is no longer recorded', () {
      final goal = _goal(kind: GoalMeasureKind.metric, metricId: 'retired');
      final progress = goalProgress(
        goal,
        GoalActivity(setups: study),
        _wednesday,
      );
      expect(progress.notices, [
        (
          taskId: TaskId('english'),
          kind: GoalNoticeKind.metricNoLongerRecorded,
        ),
      ]);
    });

    test('is silent while tasks still record the measure', () {
      for (final goal in [
        _goal(),
        _goal(kind: GoalMeasureKind.metric),
        _goal(kind: GoalMeasureKind.metric, metricId: 'words:Squat:reps'),
        _goal(kind: GoalMeasureKind.sessions, target: 3),
      ]) {
        final progress = goalProgress(
          goal,
          GoalActivity(
            setups: goal.measure.kind == GoalMeasureKind.sessions
                ? general
                : study,
          ),
          _wednesday,
        );
        expect(progress.notices, isEmpty);
      }
    });
  });

  group('totals', () {
    test('sums the targets of goals with separate tasks', () {
      final minutes = [150, 180, 150, 150, 150, 150, 150];
      final total = goalTotals(
        [
          for (final (i, m) in minutes.indexed)
            _goal(id: 'g$i', tasks: ['t$i'], target: m * 60),
        ],
        const GoalActivity(),
        _wednesday,
      ).single;
      expect(total.cadence, GoalCadence.week);
      expect(total.measure, GoalMeasureKind.time);
      expect(total.target, 1080 * 60);
      expect(total.actual, 0);
      expect(total.overlaps, isFalse);
    });

    test('counts a shared log once and flags the overlap', () {
      final goals = [
        _goal(id: 'english'),
        _goal(id: 'learning', tasks: ['english', 'math'], target: 300 * 60),
      ];
      final total = goalTotals(
        goals,
        GoalActivity(logs: [_log(_sunday, minutes: 60)]),
        _wednesday,
      ).single;
      expect(total.target, 450 * 60);
      expect(total.actual, 60 * 60);
      expect(total.overlaps, isTrue);
    });

    test('counts what any goal counts once across spans and breaks', () {
      final activity = GoalActivity(
        logs: [for (var i = 0; i < 4; i++) _log(_sunday.addDays(i))],
        occurrences: [
          // Two occurrences of one task on one date are two completions.
          for (final day in [0, 0, 1, 2, 3])
            (taskId: TaskId('english'), effectiveDate: _sunday.addDays(day)),
        ],
        setups: {TaskId('english'): TrackingSetup(type: _study)},
      );
      for (final (kind, expected) in [
        (GoalMeasureKind.time, 3 * 30 * 60),
        (GoalMeasureKind.sessions, 3),
        (GoalMeasureKind.activeDays, 3),
        (GoalMeasureKind.occurrences, 4),
      ]) {
        final total = goalTotals(
          [
            // Sunday and Monday.
            _goal(
              id: 'a',
              kind: kind,
              target: 10,
              breaks: [_break(_sunday.addDays(2), _saturday)],
            ),
            // Monday and Wednesday: it starts Monday and skips Tuesday.
            _goal(
              id: 'b',
              kind: kind,
              target: 10,
              startDate: _sunday.addDays(1),
              breaks: [_break(_sunday.addDays(2), _sunday.addDays(2))],
            ),
          ],
          activity,
          _wednesday,
        ).single;
        expect(total.actual, expected, reason: kind.name);
      }
    });

    test('counts a shared metric value once', () {
      final activity = GoalActivity(
        logs: [
          _log(_sunday, values: {'words': 5, 'chapters': 2}),
          _log(_sunday, values: {'words': 5}),
        ],
      );
      Goal words(String id, [String metricId = 'words']) =>
          _goal(id: id, kind: GoalMeasureKind.metric, metricId: metricId);
      double actual(List<Goal> goals) =>
          goalTotals(goals, activity, _wednesday).single.actual;
      expect(actual([words('a'), words('b')]), 10);
      expect(actual([words('a'), words('b', 'chapters')]), 12);
    });

    test('totals each cadence, measure and unit separately', () {
      final totals = goalTotals(
        [
          _goal(id: 'a'),
          _goal(id: 'b', cadence: GoalCadence.month),
          _goal(id: 'c', kind: GoalMeasureKind.sessions, target: 3),
          _goal(id: 'd', kind: GoalMeasureKind.metric, target: 3),
          _goal(id: 'e', kind: GoalMeasureKind.metric, unit: '', target: 3),
        ],
        const GoalActivity(),
        _wednesday,
      );
      expect(totals.map((t) => (t.cadence, t.measure, t.unit, t.overlaps)), [
        (GoalCadence.week, GoalMeasureKind.time, null, false),
        (GoalCadence.month, GoalMeasureKind.time, null, false),
        (GoalCadence.week, GoalMeasureKind.sessions, null, false),
        (GoalCadence.week, GoalMeasureKind.metric, 'words', false),
        (GoalCadence.week, GoalMeasureKind.metric, '', false),
      ]);
    });

    test('leaves out paused, archived and not yet started goals', () {
      final totals = goalTotals(
        [
          _goal(id: 'a'),
          _goal(id: 'b', state: GoalState.paused, breaks: [_pause(_wednesday)]),
          _goal(id: 'c', state: GoalState.archived),
          _goal(id: 'd', startDate: _week(2)),
        ],
        const GoalActivity(),
        _wednesday,
      );
      expect(totals.single.target, 150 * 60);
      expect(totals.single.overlaps, isFalse);
    });

    test('has no target when no goal has one', () {
      final total = goalTotals(
        [
          _goal(targets: [GoalTarget(_week(2), 60)]),
        ],
        const GoalActivity(),
        _wednesday,
      ).single;
      expect(total.target, isNull);
    });
  });
}
