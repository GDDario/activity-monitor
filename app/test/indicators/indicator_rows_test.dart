import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
import 'package:app/domain/value_objects/time_segment.dart';

import '../helpers/fake_goal_sources.dart';

/// January 2027; the 20th is a Wednesday and the week starts on the 17th.
LocalDate _day(int day) => LocalDate(2027, 1, day);

final _study = studyType();
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);

OccurrenceSlot _slot(
  String task,
  int day, {
  bool completed = false,
  int? effective,
  bool deleted = false,
}) => (
  taskId: TaskId(task),
  scheduledDate: _day(day),
  effectiveDate: _day(effective ?? day),
  completed: completed,
  deleted: deleted,
);

TaskScheduleSnapshot _schedule(
  String id, {
  TaskCadence cadence = TaskCadence.daily,
  int start = 10,
}) => TaskScheduleSnapshot(
  task: Task(
    id: TaskId(id),
    title: TaskTitle(id),
    schedule: TaskSchedule(
      cadence: cadence,
      recurrenceEnabled: cadence != TaskCadence.oneTime,
      startDate: _day(start),
    ),
  ),
);

ActivityLog _read(String id, int day, int page) => ActivityLog(
  id: id,
  taskId: 'novel',
  recordedAt: DateTime.utc(2027, 1, day, 9),
  type: _book,
  values: {'currentPage': page},
);

IndicatorCalculation _input(
  List<Indicator> indicators, {
  int today = 20,
  int currentDay = 20,
  IndicatorPeriod viewed = IndicatorPeriod.week,
  List<GoalStanding> goals = const [],
}) => IndicatorCalculation(
  indicators: indicators,
  viewed: viewed,
  today: _day(today),
  currentDay: _day(currentDay),
  isPast: today < currentDay,
  startOfDay: utcStartOfDay,
  detailed: true,
  goals: goals,
  types: [_study, _book],
  tasks: [
    for (final id in ['algebra', 'physics', 'essay'])
      (id: id, title: id, setup: TrackingSetup(type: _study)),
    (id: 'novel', title: 'novel', setup: TrackingSetup(type: _book)),
  ],
  logs: [
    studyLog('a', _day(11), taskId: 'algebra', hours: 3),
    studyLog('b', _day(18), taskId: 'algebra'),
    studyLog('c', _day(19), taskId: 'algebra'),
    studyLog('d', _day(19), taskId: 'physics', hours: 4),
    // Across midnight: a part of it counts on each day.
    ActivityLog(
      id: 'night',
      taskId: 'essay',
      recordedAt: DateTime.utc(2027, 1, 16, 23),
      type: _study,
      values: const {'duration': 1000},
      segments: [
        TimeSegment(
          DateTime.utc(2027, 1, 16, 23, 30),
          DateTime.utc(2027, 1, 17, 0, 40),
        ),
      ],
    ),
    _read('start', 10, 20),
    _read('then', 18, 45),
    _read('last', 19, 90),
  ],
  slots: [
    for (var i = 0; i < 7; i++) _slot('algebra', 11 + i, completed: i.isEven),
    _slot('algebra', 18, completed: true),
    _slot('algebra', 19),
    _slot('physics', 18, completed: true),
    _slot('physics', 19, deleted: true, completed: true),
    _slot('essay', 12),
    _slot('novel', 14, effective: 21),
  ],
  schedules: [
    _schedule('algebra', start: 11),
    _schedule('essay', cadence: TaskCadence.oneTime, start: 12),
  ],
);

Indicator _indicator(
  IndicatorMeasure measure, [
  IndicatorSource source = const IndicatorSource.everything(),
]) => Indicator(
  id: measure.name,
  measure: measure,
  view: IndicatorView.number,
  source: source,
  fieldTypeId: measure == IndicatorMeasure.field ? builtinBookTypeId : null,
  fieldId: measure == IndicatorMeasure.field
      ? builtinBookCurrentPageFieldId
      : null,
);

/// The number as the rows of [reading] make it.
double? _fromRows(IndicatorReading reading) {
  final rows = reading.rows;
  final occurrences = rows.whereType<IndicatorOccurrenceRow>().toList();
  final tasks = rows.whereType<IndicatorTaskRow>();
  return switch (reading.indicator.measure) {
    IndicatorMeasure.completedTasks ||
    IndicatorMeasure.openTasks ||
    IndicatorMeasure.overdueTasks => occurrences.length.toDouble(),
    IndicatorMeasure.completionRate =>
      occurrences.isEmpty
          ? null
          : occurrences
                    .where((r) => r.state == IndicatorOccurrenceState.done)
                    .length /
                occurrences.length,
    IndicatorMeasure.activeDays => {
      for (final row in tasks) ...row.days,
    }.length.toDouble(),
    IndicatorMeasure.trackedTime ||
    IndicatorMeasure.sessions ||
    IndicatorMeasure.field => tasks.fold(0.0, (sum, r) => sum! + r.amount),
    IndicatorMeasure.goalsReached =>
      rows
          .whereType<IndicatorGoalRow>()
          .where((r) => r.reached)
          .length
          .toDouble(),
    IndicatorMeasure.goal => reading.value,
  };
}

void main() {
  final sources = [
    const IndicatorSource.everything(),
    const IndicatorSource.type(builtinBookTypeId),
    IndicatorSource.type(_study.id),
    const IndicatorSource.task('algebra'),
  ];
  final activity = IndicatorMeasure.values.where(
    (measure) =>
        measure != IndicatorMeasure.field &&
        measure != IndicatorMeasure.goal &&
        measure != IndicatorMeasure.goalsReached,
  );

  for (final period in IndicatorPeriod.values) {
    for (final today in [20, 16]) {
      test('rows add up to the number by ${period.name} on the $today', () {
        final readings = calculateIndicators(
          _input(
            [
              for (final measure in activity)
                for (final source in sources) _indicator(measure, source),
              _indicator(
                IndicatorMeasure.field,
                const IndicatorSource.type(builtinBookTypeId),
              ),
              _indicator(
                IndicatorMeasure.field,
                const IndicatorSource.task('novel'),
              ),
            ],
            today: today,
            viewed: period,
          ),
        );
        for (final reading in readings) {
          final reason =
              '${reading.indicator.measure.name} of '
              '${reading.indicator.source.id}';
          final rows = _fromRows(reading);
          if (reading.value case final value?) {
            expect(rows, closeTo(value, 1e-6), reason: reason);
          } else {
            expect(rows, isNull, reason: reason);
          }
          if (reading.whole case final whole?) {
            expect(reading.rows, hasLength(whole.toInt()), reason: reason);
          }
        }
      });
    }
  }

  test('a ranked number and a list have every row', () {
    final reading = calculateIndicators(
      _input([
        Indicator(
          id: 'list',
          measure: IndicatorMeasure.openTasks,
          view: IndicatorView.list,
          wide: true,
          source: const IndicatorSource.everything(),
        ),
      ], viewed: IndicatorPeriod.month),
    ).single;

    expect(reading.entries, hasLength(5));
    expect(reading.rows.length, reading.value);
    expect(reading.rows.length, greaterThan(5));
  });

  test('occurrence rows are ordered by day with the state of each', () {
    final reading = calculateIndicators(
      _input([_indicator(IndicatorMeasure.completionRate)]),
    ).single;

    expect(
      [
        for (final row in reading.rows.cast<IndicatorOccurrenceRow>())
          (row.title, row.date.day, row.state.name),
      ],
      [
        // Never opened days of the daily task are rows too.
        ('algebra', 17, 'done'),
        ('algebra', 18, 'done'),
        ('physics', 18, 'done'),
        ('algebra', 19, 'planned'),
        ('algebra', 20, 'planned'),
      ],
    );
  });

  test('a missed occurrence is overdue only while overdue tasks count it', () {
    final reading = calculateIndicators(
      _input([_indicator(IndicatorMeasure.completionRate)], today: 16),
    ).single;
    final states = {
      for (final row in reading.rows.cast<IndicatorOccurrenceRow>())
        (row.title, row.date.day): row.state,
    };

    // A later day of the daily task replaced it.
    expect(states[('algebra', 12)], IndicatorOccurrenceState.planned);
    // A one-time task waits however old it is.
    expect(states[('essay', 12)], IndicatorOccurrenceState.overdue);
  });

  test('open rows tell today from the days to come', () {
    final reading = calculateIndicators(
      _input([_indicator(IndicatorMeasure.openTasks)]),
    ).single;
    final rows = reading.rows.cast<IndicatorOccurrenceRow>();

    expect(
      [for (final row in rows) (row.title, row.date.day, row.state.name)],
      [
        ('algebra', 20, 'planned'),
        ('algebra', 21, 'stillToCome'),
        ('novel', 21, 'stillToCome'),
        ('algebra', 22, 'stillToCome'),
        ('algebra', 23, 'stillToCome'),
      ],
    );
    // A postponed occurrence keeps the day its schedule gave it.
    expect(rows.firstWhere((r) => r.title == 'novel').scheduledDate, _day(14));
  });

  test('task rows are largest first, without a limit or an aggregate', () {
    final time = calculateIndicators(
      _input([_indicator(IndicatorMeasure.trackedTime)]),
    ).single;
    final days = calculateIndicators(
      _input([_indicator(IndicatorMeasure.activeDays)]),
    ).single;

    expect(
      [for (final row in time.rows.cast<IndicatorTaskRow>()) row.taskId],
      ['physics', 'algebra', 'essay'],
    );
    final byTask = days.rows.cast<IndicatorTaskRow>().toList();
    expect(byTask.map((r) => r.taskId), [
      'algebra',
      'novel',
      'essay',
      'physics',
    ]);
    expect(byTask.first.days, [_day(18), _day(19)]);
    // The 19th is shared by three tasks and counts once.
    expect(days.value, 3);
    expect(byTask.fold(0.0, (sum, r) => sum + r.amount), greaterThan(3));
  });

  test('goals reached lists every active goal and what counts', () {
    GoalStanding standing(
      String id,
      GoalResult result, {
      GoalMeasureKind kind = GoalMeasureKind.time,
    }) => (
      goal: testGoal(id, kind: kind, start: _day(4), target: 10),
      progress: GoalProgress(
        current: GoalPeriodResult(
          start: _day(17),
          end: _day(23),
          target: 10,
          actual: 10,
          result: result,
        ),
      ),
    );
    final reading = calculateIndicators(
      _input(
        [_indicator(IndicatorMeasure.goalsReached)],
        goals: [
          standing('met', GoalResult.met),
          standing('going', GoalResult.inProgress),
          standing(
            'open rate',
            GoalResult.met,
            kind: GoalMeasureKind.completionRate,
          ),
        ],
      ),
    ).single;

    expect(reading.value, 1);
    expect(_fromRows(reading), 1);
    expect(
      [
        for (final row in reading.rows.cast<IndicatorGoalRow>())
          (row.standing.goal.id.value, row.counted, row.reached),
      ],
      [
        ('met', true, true),
        ('going', true, false),
        ('open rate', false, false),
      ],
    );
  });

  test('a calculation without detail has no rows', () async {
    final tasks = FakeCompletions();
    final result = await _load(tasks, FakeLogs()).execute([
      _indicator(IndicatorMeasure.completionRate),
    ], IndicatorPeriod.week);

    expect(result.readings.single.rows, isEmpty);
  });

  test('loaded details of a past week know what is overdue now', () async {
    final tasks = FakeCompletions();
    final logs = FakeLogs()..setups['algebra'] = TrackingSetup(type: _study);
    tasks.tasks[TaskId('algebra')] = _schedule('algebra', start: 11).task;

    final result = await _load(tasks, logs).execute(
      [_indicator(IndicatorMeasure.completionRate)],
      IndicatorPeriod.week,
      asOf: _day(16),
      detailed: true,
    );

    final rows = result.readings.single.rows.cast<IndicatorOccurrenceRow>();
    expect(rows.map((r) => r.date.day), [11, 12, 13, 14, 15, 16]);
    // The 19th replaced them all, though it is outside the week.
    expect(rows.map((r) => r.state).toSet(), {
      IndicatorOccurrenceState.planned,
    });
  });
}

LoadIndicators _load(FakeCompletions tasks, FakeLogs logs) => LoadIndicators(
  logs,
  tasks,
  LoadGoalProgress(
    FakeGoals(),
    logs,
    tasks,
    clock: () => DateTime.utc(2027, 1, 20, 12),
    startOfDay: utcStartOfDay,
    calculate: calculateInline,
  ),
  clock: () => DateTime.utc(2027, 1, 20, 12),
  startOfDay: utcStartOfDay,
  calculate: (input) async => calculateIndicators(input),
);
