import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
import 'package:app/domain/value_objects/time_segment.dart';

import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_goal_sources.dart';

LocalDate _day(int day) => LocalDate(2027, 1, day);
final _study = studyType();
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);
final _other = generalTaskType();

TrackedTask _task(String id, {TaskType? type, String? title}) =>
    (id: id, title: title ?? id, setup: TrackingSetup(type: type ?? _study));

OccurrenceSlot _slot(
  int day, {
  int? effective,
  bool deleted = false,
  bool completed = true,
}) => (
  taskId: TaskId('study'),
  scheduledDate: _day(day),
  effectiveDate: _day(effective ?? day),
  deleted: deleted,
  completed: completed,
);

TaskScheduleSnapshot _schedule({TrackingSetup? setup, bool changed = false}) =>
    TaskScheduleSnapshot(
      task: Task(
        id: TaskId('study'),
        title: TaskTitle('Study'),
        tracking: setup,
        schedule: TaskSchedule(
          cadence: changed ? TaskCadence.oneTime : TaskCadence.daily,
          recurrenceEnabled: !changed,
          startDate: _day(3),
          effectiveFrom: changed ? _day(6) : null,
        ),
      ),
      history: [
        if (changed)
          SchedulePeriod(
            TaskSchedule(
              cadence: TaskCadence.daily,
              recurrenceEnabled: true,
              startDate: _day(3),
            ),
            until: _day(6),
          ),
      ],
    );

Indicator _indicator(
  IndicatorMeasure measure, {
  IndicatorView view = IndicatorView.number,
  IndicatorSource source = const IndicatorSource.everything(),
  IndicatorPeriod? period,
  String fieldId = 'currentPage',
}) => Indicator(
  id: measure.name,
  measure: measure,
  view: view,
  source: source,
  period: period,
  wide: view == IndicatorView.ranking || view == IndicatorView.overTime,
  fieldTypeId: measure == IndicatorMeasure.field ? _book.id : null,
  fieldId: measure == IndicatorMeasure.field ? fieldId : null,
);

IndicatorReading _read(
  Indicator indicator, {
  List<TrackedTask>? tasks,
  List<TaskType>? types,
  List<ActivityLog> logs = const [],
  List<OccurrenceSlot> slots = const [],
  List<TaskScheduleSnapshot> schedules = const [],
  LocalDate? today,
  IndicatorPeriod viewed = IndicatorPeriod.week,
  bool isPast = false,
}) => calculateIndicators(
  IndicatorCalculation(
    indicators: [indicator],
    viewed: viewed,
    today: today ?? _day(7),
    isPast: isPast,
    tasks: tasks ?? [_task('study')],
    types: types ?? [_study, _book, _other],
    logs: logs,
    slots: slots,
    schedules: schedules,
    startOfDay: utcStartOfDay,
  ),
).single;

ActivityLog _pages(String id, int day, int page, {TaskType? type}) =>
    ActivityLog(
      id: id,
      taskId: 'study',
      recordedAt: utcStartOfDay(_day(day)),
      type: type ?? _book,
      values: {'currentPage': page},
    );

final _overnight = ActivityLog(
  id: 'overnight',
  taskId: 'study',
  recordedAt: DateTime.utc(2027, 1, 2, 23, 50),
  type: _study,
  segments: [
    TimeSegment(
      DateTime.utc(2027, 1, 2, 23, 50),
      DateTime.utc(2027, 1, 3, 0, 40),
    ),
  ],
  values: {'duration': 3000},
);

void main() {
  for (final (name, slots, planned, completed) in [
    ('three completed', [_slot(3), _slot(4), _slot(5)], 5, 3),
    ('postponed out', [_slot(3, effective: 10), _slot(4)], 4, 1),
    ('postponed in', [_slot(1, effective: 5)], 6, 1),
    ('deleted', [_slot(3, deleted: true), _slot(4)], 4, 1),
    ('never opened', <OccurrenceSlot>[], 5, 0),
  ]) {
    test('goal and indicator count $name alike', () {
      final indicator = _read(
        _indicator(
          IndicatorMeasure.completionRate,
          source: const IndicatorSource.task('study'),
        ),
        slots: slots,
        schedules: [_schedule()],
      );
      final goal = testGoal(
        'rate',
        kind: GoalMeasureKind.completionRate,
        start: _day(3),
        target: 80,
      );
      final period = goalProgress(
        goal,
        GoalActivity(slots: slots, schedules: [_schedule()]),
        _day(7),
      ).current!;
      expect((period.planned, period.completed), (planned, completed));
      expect(period.actual, closeTo(indicator.value! * 100, 1e-9));
      expect(indicator.whole, planned);
      expect(period.result, GoalResult.inProgress);
    });
  }
  test('a lost field is distinct from a lost task', () {
    final reading = _read(
      _indicator(
        IndicatorMeasure.field,
        source: const IndicatorSource.task('study'),
        fieldId: 'old-field',
      ),
    );
    expect(reading.missingSource, IndicatorMissingSource.field);
  });

  test('completed counts early completions by effective date', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completedTasks),
      slots: [
        _slot(2, effective: 9),
        _slot(4, deleted: true),
        _slot(5, completed: false),
      ],
    );
    expect(reading.value, 1);
  });

  test(
    'completed compares only the same elapsed days of the previous week',
    () {
      final reading = _read(
        _indicator(IndicatorMeasure.completedTasks),
        slots: [
          _slot(1),
          (
            taskId: TaskId('study'),
            scheduledDate: LocalDate(2026, 12, 31),
            effectiveDate: LocalDate(2026, 12, 31),
            completed: true,
            deleted: false,
          ),
        ],
      );
      expect(reading.previous, 1);
    },
  );

  test('over time places each completion in its effective date part', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completedTasks, view: IndicatorView.overTime),
      slots: [_slot(3, effective: 6), _slot(8)],
    );
    expect(reading.parts, [0, 0, 0, 1, 0, 1, 0]);
  });

  test('day has a number and comparison when the panel was showing parts', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completedTasks, view: IndicatorView.overTime),
      slots: [_slot(6), _slot(7)],
      viewed: IndicatorPeriod.day,
    );
    expect(
      [reading.view, reading.value, reading.previous, reading.parts],
      [IndicatorView.number, 1.0, 1.0, []],
    );
  });

  test('fixed indicator period overrides the viewed period', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completedTasks, period: IndicatorPeriod.week),
      viewed: IndicatorPeriod.year,
    );
    expect(reading.span.range, LocalDateRange(_day(3), _day(9)));
  });

  test(
    'rate counts three of five elapsed plans and ignores early completion',
    () {
      final reading = _read(
        _indicator(IndicatorMeasure.completionRate),
        slots: [_slot(3), _slot(4), _slot(5), _slot(9)],
        schedules: [_schedule()],
      );
      expect((reading.value, reading.whole), (0.6, 5.0));
    },
  );

  test(
    'rate excludes deleted slots and postponed slots that left the range',
    () {
      final reading = _read(
        _indicator(IndicatorMeasure.completionRate),
        slots: [_slot(3, deleted: true), _slot(4, effective: 10), _slot(5)],
        schedules: [_schedule()],
      );
      expect((reading.value, reading.whole), (1 / 3, 3.0));
    },
  );

  test('rate counts postponed slots on arrival alongside a separate plan', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completionRate),
      slots: [_slot(1, effective: 5)],
      schedules: [_schedule()],
    );
    expect((reading.value, reading.whole), (1 / 6, 6.0));
  });

  test('rate compares the previous elapsed plans and completions', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completionRate),
      slots: [_slot(1), _slot(3)],
      schedules: [_schedule()],
      today: _day(9),
    );
    expect(reading.previous, 1);
  });

  test('rate with nothing planned has its own status', () {
    final reading = _read(_indicator(IndicatorMeasure.completionRate));
    expect(reading.status, IndicatorStatus.nothingPlanned);
  });

  test('rate expands unopened days from the rule in effect on each date', () {
    final reading = _read(
      _indicator(IndicatorMeasure.completionRate),
      schedules: [_schedule(changed: true)],
    );
    expect(reading.whole, 3);
  });

  test('rate expands a finished task only through its last open day', () {
    final setup = TrackingSetup(type: _study).finish(_day(4));
    final reading = _read(
      _indicator(IndicatorMeasure.completionRate),
      tasks: [(id: 'study', title: 'Study', setup: setup)],
      slots: [_slot(3)],
      schedules: [_schedule(setup: setup)],
    );
    expect(reading.whole, 2);
  });

  group('the completion rate over the period', () {
    final rate = _indicator(
      IndicatorMeasure.completionRate,
      view: IndicatorView.overTime,
    );

    test('gives each day its own rate and keeps the rate of the whole', () {
      final reading = _read(
        rate,
        today: _day(5),
        slots: [
          _slot(4),
          _slot(4),
          _slot(4, completed: false),
          _slot(4, completed: false),
          _slot(5),
          _slot(5),
          _slot(5),
        ],
      );
      expect(reading.parts, [null, .5, 1.0, null, null, null, null]);
      expect(reading.partWholes, [0, 4, 3, 0, 0, 0, 0]);
      expect((reading.value, reading.whole), (5 / 7, 7.0));
    });

    test('tells a part at zero from one without plans or still to come', () {
      // The schedule starts on the 3rd and runs past the 7th, today.
      final reading = _read(
        rate,
        schedules: [_schedule()],
        slots: [_slot(4, deleted: true), _slot(9)],
      );
      expect(reading.parts, [0.0, null, 0.0, 0.0, 0.0, null, null]);
      expect(reading.partWholes, [1, 0, 1, 1, 1, 0, 0]);
    });

    test('counts the week holding today only through today', () {
      final reading = _read(
        rate,
        viewed: IndicatorPeriod.quarter,
        today: _day(13),
        schedules: [_schedule()],
        slots: [_slot(3), _slot(10), _slot(11)],
      );
      expect(reading.parts.take(4), [null, 1 / 7, .5, null]);
      expect(reading.partWholes.take(4), [0, 7, 4, 0]);
      expect(reading.parts.skip(3), everyElement(isNull));
    });

    test('gives each month of a year its own rate', () {
      final reading = _read(
        rate,
        viewed: IndicatorPeriod.year,
        today: LocalDate(2027, 2, 10),
        schedules: [_schedule()],
        slots: [_slot(3)],
      );
      expect(reading.parts.take(3), [1 / 29, 0.0, null]);
      expect(reading.partWholes.take(3), [29, 10, 0]);
    });

    test('uses every part of a closed past period', () {
      final reading = _read(
        rate,
        today: _day(9),
        isPast: true,
        schedules: [_schedule()],
      );
      expect(reading.parts, everyElement(0.0));
    });

    test('is a number when viewed by day', () {
      final reading = _read(
        rate,
        viewed: IndicatorPeriod.day,
        slots: [_slot(7)],
      );
      expect((reading.view, reading.value), (IndicatorView.number, 1.0));
    });
  });

  test('tracked time allocates each side of a week boundary', () {
    final reading = _read(
      _indicator(IndicatorMeasure.trackedTime),
      logs: [_overnight],
      today: _day(9),
    );
    expect((reading.value, reading.previous), (2400.0, 600.0));
  });

  test('tracked time has the same microsecond rounding as a goal', () {
    final goal = testGoal('time', start: _day(3));
    final log = ActivityLog(
      id: 'scaled',
      taskId: 'study',
      recordedAt: DateTime.utc(2027, 1, 2),
      type: _study,
      segments: [
        TimeSegment(DateTime.utc(2027, 1, 2, 23), DateTime.utc(2027, 1, 3, 2)),
      ],
      values: {'duration': 10},
    );
    final reading = _read(
      _indicator(IndicatorMeasure.trackedTime),
      logs: [log],
    );
    expect(
      reading.value,
      measureGoal(
        goal,
        GoalActivity(logs: [log]),
        reading.span.range,
        startOfDay: utcStartOfDay,
      ),
    );
  });

  test('sessions counts once in the period where the session starts', () {
    final reading = _read(
      _indicator(IndicatorMeasure.sessions),
      logs: [_overnight, studyLog('late', _day(8))],
      today: _day(9),
    );
    expect((reading.value, reading.previous), (1.0, 1.0));
  });

  test('active days unions segment days and zero-time session dates', () {
    final reading = _read(
      _indicator(IndicatorMeasure.activeDays),
      tasks: [_task('study'), _task('second')],
      logs: [
        _overnight,
        studyLog('same-day', _day(3), taskId: 'second'),
        studyLog('zero', _day(9), hours: 0),
      ],
      today: _day(9),
    );
    expect((reading.value, reading.previous), (2.0, 1.0));
  });

  test('type-filtered time uses the current type, regardless of log type', () {
    final reading = _read(
      _indicator(
        IndicatorMeasure.trackedTime,
        source: IndicatorSource.type(_other.id),
      ),
      tasks: [
        _task('study', type: _other),
        _task('second'),
      ],
      logs: [
        studyLog('keep', _day(5)),
        studyLog('exclude', _day(5), taskId: 'second'),
      ],
    );
    expect(reading.value, 3600);
  });

  test('a single task source excludes other tasks of its current type', () {
    final reading = _read(
      _indicator(
        IndicatorMeasure.sessions,
        source: const IndicatorSource.task('study'),
      ),
      tasks: [_task('study'), _task('second')],
      logs: [
        studyLog('keep', _day(5)),
        studyLog('exclude', _day(5), taskId: 'second'),
      ],
    );
    expect(reading.value, 1);
  });

  test(
    'a field uses successive values of its original type after a type change',
    () {
      final misleading = TaskType(
        id: 'other',
        name: 'Other',
        icon: 'task',
        fields: _book.fields,
      );
      final reading = _read(
        _indicator(
          IndicatorMeasure.field,
          source: IndicatorSource.type(_book.id),
          view: IndicatorView.ranking,
        ),
        tasks: [_task('study', type: misleading)],
        logs: [
          _pages('last', 8, 90),
          _pages('baseline', 1, 40),
          _pages('first', 4, 65),
          _pages('wrong-type', 5, 100, type: misleading),
        ],
        today: _day(9),
      );
      expect(
        (
          reading.value,
          reading.previous,
          reading.unit,
          reading.entries.single.id,
        ),
        (50.0, 40.0, 'pages', 'study'),
      );
    },
  );

  test('a one-task book field uses the task setup baseline', () {
    final setup = TrackingSetup(
      type: _book,
      values: {'startingPage': 40},
    ).changeType(_study);
    final reading = _read(
      _indicator(
        IndicatorMeasure.field,
        source: const IndicatorSource.task('study'),
      ),
      tasks: [(id: 'study', title: 'Study', setup: setup)],
      logs: [_pages('first', 4, 65)],
    );
    expect(reading.value, 25);
  });

  test(
    'a field offered as a total includes values saved under earlier summaries',
    () {
      TrackingField amount(MetricSummary summary) => TrackingField(
        id: 'amount',
        label: 'Amount',
        kind: FieldKind.number,
        scope: FieldScope.log,
        summary: summary,
      );
      final type = TaskType(
        id: 'custom',
        name: 'Custom',
        icon: 'task',
        fields: [amount(MetricSummary.total)],
      );
      final prior = type.copyWith(fields: [amount(MetricSummary.latest)]);
      ActivityLog log(int day, TaskType snapshot, int value) => ActivityLog(
        id: 'amount-$day',
        taskId: 'study',
        recordedAt: utcStartOfDay(_day(day)),
        type: snapshot,
        values: {'amount': value},
      );
      final reading = _read(
        Indicator(
          id: 'amount',
          measure: IndicatorMeasure.field,
          source: IndicatorSource.type(type.id),
          view: IndicatorView.number,
          fieldTypeId: type.id,
          fieldId: 'amount',
        ),
        tasks: [_task('study', type: type)],
        types: [type],
        logs: [log(4, prior, 2), log(7, type, 3)],
      );
      expect(reading.value, 5);
    },
  );

  test('episode fields count each episode once across the full history', () {
    final type = builtinTaskTypes().firstWhere((type) => type.icon == 'tv');
    ActivityLog episodes(int day, List<int> episodes) => ActivityLog(
      id: 'episodes-$day',
      taskId: 'study',
      recordedAt: utcStartOfDay(_day(day)),
      type: type,
      values: {
        'episodes': [
          for (final episode in episodes) {'episode': episode},
        ],
      },
    );
    final reading = _read(
      Indicator(
        id: 'episodes',
        measure: IndicatorMeasure.field,
        source: IndicatorSource.type(type.id),
        view: IndicatorView.number,
        fieldTypeId: type.id,
        fieldId: 'episodes',
      ),
      tasks: [_task('study', type: type)],
      types: [type],
      logs: [
        episodes(1, [1]),
        episodes(4, [1, 2]),
        episodes(5, [2, 3]),
      ],
    );
    expect((reading.value, reading.wholeNumber), (2.0, true));
  });

  test('ranking sorts ties by name and groups everything by current type', () {
    final types = [
      for (final name in ['F', 'D', 'G', 'C', 'A', 'B', 'E', 'Zero'])
        TaskType(id: 'type-$name', name: name, icon: 'task'),
    ];
    final reading = _read(
      _indicator(IndicatorMeasure.sessions, view: IndicatorView.ranking),
      types: types,
      tasks: [
        for (final type in types) _task(type.name, type: type),
        _task('extra', type: types.first),
      ],
      logs: [
        for (final type in types)
          if (type.name != 'Zero')
            studyLog(type.id, _day(7), taskId: type.name),
        studyLog('extra', _day(7), taskId: 'extra'),
      ],
    );
    expect(
      [
        for (final entry in reading.entries)
          (entry.id, entry.title, entry.value),
      ],
      [
        ('type-F', 'F', 2.0),
        ('type-A', 'A', 1.0),
        ('type-B', 'B', 1.0),
        ('type-C', 'C', 1.0),
        ('type-D', 'D', 1.0),
        (null, null, 2.0),
      ],
    );
  });

  test(
    'the editor offers every additive log field and skips the session duration',
    () {
      TrackingField field(
        String id,
        FieldKind kind, {
        MetricSummary summary = MetricSummary.total,
        FieldScope scope = FieldScope.log,
      }) => TrackingField(
        id: id,
        label: id,
        kind: kind,
        scope: scope,
        summary: summary,
      );
      final custom = TaskType(
        id: 'custom',
        name: 'Custom',
        icon: 'task',
        fields: [
          field('session', FieldKind.duration),
          field('other-time', FieldKind.duration),
          field('decimal', FieldKind.number),
          field('average', FieldKind.number, summary: MetricSummary.average),
          field('setup', FieldKind.number, scope: FieldScope.setup),
          field('episodes', FieldKind.episodes),
          field('checklist', FieldKind.checklist),
          field('text', FieldKind.text),
        ],
      );
      expect(
        availableIndicatorFields([_book, custom]).map(
          (option) =>
              (option.type.id, option.field.id, option.label, option.unit),
        ),
        [
          (_book.id, 'currentPage', 'Pages read', 'pages'),
          (_book.id, 'rereadPages', 'Reread pages', ''),
          (custom.id, 'other-time', 'other-time', 'seconds'),
          (custom.id, 'decimal', 'decimal', ''),
          (custom.id, 'episodes', 'episodes', ''),
          (custom.id, 'checklist', 'checklist', ''),
        ],
      );
    },
  );

  test('tracked time gives a daylight-saving day only its 23 hours', () {
    zones.initializeTimeZones();
    final newYork = tz.getLocation('America/New_York');
    DateTime startOfDay(LocalDate d) =>
        tz.TZDateTime(newYork, d.year, d.month, d.day);
    final start = tz.TZDateTime(newYork, 2026, 3, 7, 23);
    final end = tz.TZDateTime(newYork, 2026, 3, 9, 1);
    final reading = calculateIndicators(
      IndicatorCalculation(
        indicators: [
          _indicator(
            IndicatorMeasure.trackedTime,
            view: IndicatorView.overTime,
          ),
        ],
        viewed: IndicatorPeriod.week,
        today: LocalDate(2026, 3, 9),
        startOfDay: startOfDay,
        tasks: [_task('study')],
        types: [_study],
        logs: [
          ActivityLog(
            id: 'long',
            taskId: 'study',
            recordedAt: start,
            type: _study,
            segments: [TimeSegment(start, end)],
            values: {'duration': end.difference(start).inSeconds},
          ),
        ],
      ),
    ).single;
    expect(reading.parts.take(2), [23 * 3600.0, 3600.0]);
  });

  test(
    'a yearly panel over 200 tasks and 10000 logs calculates within one second',
    () {
      final tasks = List.generate(200, (i) => _task('study-$i'));
      final firstDay = _day(1);
      final counted = _study.copyWith(
        fields: [
          ..._study.fields,
          TrackingField(
            id: 'exercises',
            label: 'Exercises',
            kind: FieldKind.number,
            scope: FieldScope.log,
          ),
        ],
      );
      final logs = List.generate(
        10000,
        (i) => ActivityLog(
          id: 'log-$i',
          taskId: tasks[i % tasks.length].id,
          recordedAt: utcStartOfDay(firstDay.addDays(i % 365)),
          type: counted,
          values: const {'duration': 3600, 'exercises': 1},
        ),
      );
      final schedules = [
        for (final task in tasks)
          TaskScheduleSnapshot(
            task: Task(
              id: TaskId(task.id),
              title: TaskTitle(task.title),
              tracking: task.setup,
              schedule: TaskSchedule(
                cadence: TaskCadence.daily,
                recurrenceEnabled: true,
                startDate: firstDay,
              ),
            ),
            history: const [],
          ),
      ];
      final indicators = [
        for (final view in [
          IndicatorView.number,
          IndicatorView.overTime,
          IndicatorView.ranking,
        ])
          for (final measure in [
            IndicatorMeasure.trackedTime,
            IndicatorMeasure.sessions,
          ])
            _indicator(measure, view: view),
        _indicator(IndicatorMeasure.activeDays),
        _indicator(IndicatorMeasure.completionRate),
        Indicator(
          id: 'field',
          measure: IndicatorMeasure.field,
          view: IndicatorView.overTime,
          source: IndicatorSource.type(_study.id),
          wide: true,
          fieldTypeId: _study.id,
          fieldId: 'exercises',
        ),
      ];
      final input = IndicatorCalculation(
        indicators: indicators,
        viewed: IndicatorPeriod.year,
        today: firstDay.addDays(364),
        startOfDay: utcStartOfDay,
        tasks: tasks,
        types: [counted],
        logs: logs,
        schedules: schedules,
      );
      final stopwatch = Stopwatch()..start();
      final readings = calculateIndicators(input);
      stopwatch.stop();
      expect(
        (readings[0].value, readings[7].whole, readings[8].value),
        (36000000, 73000, 10000),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
    },
  );
}
