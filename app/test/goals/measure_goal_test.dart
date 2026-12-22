import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:flutter_test/flutter_test.dart';

// 2027-01-03 is a Sunday, the first day of a goal week.
final _sunday = LocalDate(2027, 1, 3);
final _saturday = _sunday.addDays(6);
final _week = LocalDateRange(_sunday, _saturday);
final _nextWeek = LocalDateRange(_sunday.addDays(7), _sunday.addDays(13));
final _year = LocalDateRange(LocalDate(2027, 1, 1), LocalDate(2027, 12, 31));

LocalDateRange _day(LocalDate date) => LocalDateRange(date, date);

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
  ],
);

/// A Book type whose current page may be left out, as in focus-recorded time.
final _book = TaskType(
  id: 'book',
  name: 'Book',
  icon: 'book',
  builtin: true,
  fields: [
    TrackingField(
      id: 'startingPage',
      label: 'Starting page',
      kind: FieldKind.number,
      scope: FieldScope.setup,
    ),
    TrackingField(
      id: 'currentPage',
      label: 'Current page',
      kind: FieldKind.number,
      scope: FieldScope.log,
    ),
  ],
);

// Device-local wall times, so these hold in any device time zone.
DateTime _at(LocalDate date, [int hour = 12, int minute = 0]) =>
    DateTime(date.year, date.month, date.day, hour, minute);

TimeSegment _segment(
  LocalDate date,
  Duration length, [
  int hour = 12,
  int minute = 0,
]) {
  final start = _at(date, hour, minute);
  return TimeSegment(start, start.add(length));
}

var _logs = 0;

ActivityLog _log({
  String task = 'english',
  LocalDate? date,
  num? seconds,
  List<TimeSegment> segments = const [],
  TaskType? type,
  Map<String, Object?> values = const {},
}) => ActivityLog(
  id: 'log${_logs++}',
  taskId: task,
  recordedAt: _at(date ?? _sunday),
  type: type ?? _study,
  values: {'duration': ?seconds, ...values},
  segments: segments,
);

Goal _goal({
  GoalMeasureKind kind = GoalMeasureKind.time,
  GoalCadence cadence = GoalCadence.week,
  LocalDate? startDate,
  LocalDate? endDate,
  List<String> tasks = const ['english'],
  String? metricId,
  List<GoalBreak> breaks = const [],
}) {
  final metric = kind == GoalMeasureKind.metric;
  final start = startDate ?? _sunday;
  return Goal(
    id: GoalId('goal'),
    title: 'Goal',
    measure: GoalMeasure(kind, unit: metric ? 'words' : null),
    cadence: cadence,
    startDate: start,
    endDate: endDate,
    tasks: [for (final t in tasks) GoalTaskLink(TaskId(t), metricId: metricId)],
    targets: [GoalTarget(start, 100)],
    breaks: breaks,
  );
}

CompletedOccurrence _done(LocalDate date, [String task = 'english']) =>
    (taskId: TaskId(task), effectiveDate: date);

void main() {
  group('tracked time', () {
    test('adds the durations of the linked tasks in the period', () {
      final activity = GoalActivity(
        logs: [
          _log(seconds: 1800),
          _log(seconds: 3600, date: _saturday),
          _log(seconds: 60, date: _nextWeek.start),
          _log(seconds: 60, task: 'unlinked'),
        ],
      );
      expect(measureGoal(_goal(), activity, _week), 5400);
    });

    test('gives each period the portion of a segment inside it', () {
      // 23:50 on Saturday to 00:40 on the Sunday that starts the next week.
      final activity = GoalActivity(
        logs: [
          _log(
            seconds: 3000,
            segments: [
              _segment(_saturday, const Duration(minutes: 50), 23, 50),
            ],
          ),
        ],
      );
      expect(measureGoal(_goal(), activity, _week), 600);
      expect(measureGoal(_goal(), activity, _nextWeek), 2400);
    });

    test('keeps a duration split over several dates exact', () {
      // Seven hourly sessions on seven dates, corrected to 100 seconds.
      final activity = GoalActivity(
        logs: [
          _log(
            seconds: 100,
            segments: [
              for (var i = 0; i < 7; i++)
                _segment(_sunday.addDays(i), const Duration(hours: 1)),
            ],
          ),
        ],
      );
      expect(measureGoal(_goal(), activity, _week), 100);
    });

    test('counts overlapping logs of two tasks in full', () {
      final segments = [_segment(_sunday, const Duration(hours: 1))];
      final activity = GoalActivity(
        logs: [
          _log(seconds: 3600, segments: segments),
          _log(task: 'reading', seconds: 3600, segments: segments),
        ],
      );
      final goal = _goal(tasks: ['english', 'reading']);
      expect(measureGoal(goal, activity, _week), 7200);
    });

    test('gives one log in full to every goal linking its task', () {
      final activity = GoalActivity(logs: [_log(seconds: 1800)]);
      final weekly = _goal();
      final yearly = _goal(cadence: GoalCadence.year);
      final learning = _goal(
        cadence: GoalCadence.fixed,
        tasks: ['english', 'reading'],
      );
      expect(measureGoal(weekly, activity, _week), 1800);
      expect(measureGoal(yearly, activity, _year), 1800);
      expect(measureGoal(learning, activity, _year), 1800);
    });
  });

  group('sessions and active days', () {
    final crossing = GoalActivity(
      logs: [
        _log(
          seconds: 3000,
          segments: [_segment(_saturday, const Duration(minutes: 50), 23, 50)],
        ),
      ],
    );

    test('counts a session once, in the period where it starts', () {
      final goal = _goal(kind: GoalMeasureKind.sessions);
      expect(measureGoal(goal, crossing, _week), 1);
      expect(measureGoal(goal, crossing, _nextWeek), 0);
    });

    test('counts logs without time at their session instant', () {
      final activity = GoalActivity(
        logs: [
          _log(type: generalTaskType()),
          _log(type: generalTaskType()),
        ],
      );
      final sessions = _goal(kind: GoalMeasureKind.sessions);
      final days = _goal(kind: GoalMeasureKind.activeDays);
      expect(measureGoal(sessions, activity, _week), 2);
      expect(measureGoal(days, activity, _week), 1);
    });

    test('counts both dates of a session crossing midnight as active', () {
      final goal = _goal(kind: GoalMeasureKind.activeDays);
      expect(measureGoal(goal, crossing, _week), 1);
      expect(measureGoal(goal, crossing, _nextWeek), 1);
      expect(measureGoal(goal, crossing, _year), 2);
    });

    test('counts a date shared by several tasks once', () {
      final activity = GoalActivity(
        logs: [
          _log(seconds: 60),
          _log(task: 'reading', seconds: 60),
        ],
      );
      final goal = _goal(
        kind: GoalMeasureKind.activeDays,
        tasks: ['english', 'reading'],
      );
      expect(measureGoal(goal, activity, _week), 1);
    });

    test('counts segment dates even without a duration value', () {
      final activity = GoalActivity(
        logs: [
          _log(segments: [_segment(_sunday, const Duration(hours: 24), 12)]),
          _log(
            seconds: 0,
            segments: [_segment(_saturday, const Duration(hours: 1))],
          ),
        ],
      );
      final goal = _goal(kind: GoalMeasureKind.activeDays);
      expect(measureGoal(goal, activity, _week), 3);
    });

    test('does not count a date a segment only ends on', () {
      final activity = GoalActivity(
        logs: [
          _log(
            seconds: 3600,
            segments: [_segment(_sunday, const Duration(hours: 1), 23)],
          ),
        ],
      );
      final goal = _goal(kind: GoalMeasureKind.activeDays);
      expect(measureGoal(goal, activity, _week), 1);
    });
  });

  group('completed occurrences', () {
    final goal = _goal(kind: GoalMeasureKind.occurrences);
    final monday = _sunday.addDays(1), tuesday = _sunday.addDays(2);

    test('counts a postponed occurrence on its effective date', () {
      // Scheduled on Monday, postponed to Tuesday, then completed.
      final activity = GoalActivity(occurrences: [_done(tuesday)]);
      expect(measureGoal(goal, activity, _day(monday)), 0);
      expect(measureGoal(goal, activity, _day(tuesday)), 1);
    });

    test('counts each occurrence of the linked tasks only', () {
      final activity = GoalActivity(
        occurrences: [
          _done(monday),
          _done(monday),
          _done(monday, 'unlinked'),
          _done(_nextWeek.start),
        ],
      );
      expect(measureGoal(goal, activity, _week), 2);
    });
  });

  group('numeric metrics', () {
    test('sums the chosen metric where each log starts', () {
      final activity = GoalActivity(
        logs: [
          _log(values: {'words': 5}),
          _log(
            values: {'words': 7},
            segments: [
              _segment(_saturday, const Duration(minutes: 50), 23, 50),
            ],
          ),
          _log(values: {'words': 100}, date: _nextWeek.start),
          _log(values: {'words': 100}, task: 'unlinked'),
        ],
      );
      final goal = _goal(kind: GoalMeasureKind.metric, metricId: 'words');
      expect(measureGoal(goal, activity, _week), 12);
    });

    test('derives pages from the history before the goal span', () {
      final setup = TrackingSetup(type: _book, values: {'startingPage': 10});
      final activity = GoalActivity(
        setups: {TaskId('english'): setup},
        logs: [
          _log(type: _book, values: {'currentPage': 40}, date: _sunday),
          _log(type: _book, values: {'currentPage': 55}, date: _nextWeek.start),
        ],
      );
      final goal = _goal(
        kind: GoalMeasureKind.metric,
        metricId: 'currentPage',
        startDate: _nextWeek.start,
      );
      expect(measureGoal(goal, activity, _nextWeek), 15);
    });

    test('ignores a log without a value for the chosen metric', () {
      final activity = GoalActivity(
        setups: {TaskId('english'): TrackingSetup(type: _book)},
        logs: [
          _log(type: _book, values: {'currentPage': 10}),
          _log(type: _book, date: _sunday.addDays(1)),
          _log(
            type: _book,
            values: {'currentPage': 30},
            date: _sunday.addDays(2),
          ),
        ],
      );
      final goal = _goal(kind: GoalMeasureKind.metric, metricId: 'currentPage');
      expect(measureGoal(goal, activity, _week), 30);
      expect(measureGoal(goal, activity, _day(_sunday.addDays(1))), 0);
    });

    test('is zero when no log has the chosen metric', () {
      final activity = GoalActivity(logs: [_log(seconds: 60)]);
      final goal = _goal(kind: GoalMeasureKind.metric, metricId: 'retired');
      expect(measureGoal(goal, activity, _week), 0);
    });
  });

  group('goal span and links', () {
    final june = LocalDate(2027, 6, 1), july = LocalDate(2027, 7, 31);
    final dates = [
      LocalDate(2027, 4, 10),
      LocalDate(2027, 5, 31),
      june,
      july,
      LocalDate(2027, 8, 1),
    ];
    final activity = GoalActivity(
      logs: [for (final d in dates) _log(date: d, seconds: 60)],
      occurrences: [for (final d in dates) _done(d)],
    );
    Goal juneToJuly(GoalMeasureKind kind, {List<String>? tasks}) => _goal(
      kind: kind,
      cadence: GoalCadence.fixed,
      startDate: june,
      endDate: july,
      tasks: tasks ?? ['english'],
    );

    test('counts only activity from the start date to the end date', () {
      for (final (kind, expected) in [
        (GoalMeasureKind.time, 120),
        (GoalMeasureKind.sessions, 2),
        (GoalMeasureKind.activeDays, 2),
        (GoalMeasureKind.occurrences, 2),
      ]) {
        expect(measureGoal(juneToJuly(kind), activity, _year), expected);
      }
    });

    test('counts nothing once the task is unlinked', () {
      final goal = juneToJuly(GoalMeasureKind.time, tasks: []);
      expect(measureGoal(goal, activity, _year), 0);
    });

    test('requires activity on or after the start inside the first period', () {
      final activity = GoalActivity(
        logs: [
          _log(seconds: 60),
          _log(seconds: 30, date: _saturday),
        ],
      );
      final goal = _goal(startDate: _sunday.addDays(4));
      expect(measureGoal(goal, activity, _week), 30);
    });

    test('leaves out activity on the days of a break', () {
      final activity = GoalActivity(
        logs: [
          for (var i = 0; i < 4; i++)
            _log(seconds: 60, date: _sunday.addDays(i)),
        ],
      );
      final goal = _goal(
        breaks: [
          GoalBreak(
            id: 'trip',
            kind: GoalBreakKind.manual,
            from: _sunday.addDays(1),
            until: _sunday.addDays(2),
          ),
        ],
      );
      expect(measureGoal(goal, activity, _week), 120);
    });

    test('leaves out activity from the start of an open pause', () {
      final activity = GoalActivity(
        logs: [
          _log(seconds: 60),
          _log(seconds: 60, date: _nextWeek.start),
        ],
      );
      final goal = _goal(
        breaks: [
          GoalBreak(
            id: 'pause',
            kind: GoalBreakKind.pause,
            from: _sunday.addDays(1),
          ),
        ],
      );
      expect(measureGoal(goal, activity, _year), 60);
    });
  });
}
