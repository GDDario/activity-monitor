import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';
import 'package:app/ui/progress/view_models/task_goals_view_model.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-03 is a Sunday; 2027-01-06 the Wednesday of that week.
final _sunday = LocalDate(2027, 1, 3);
final _monday = _sunday.addDays(1);
final _wednesday = _sunday.addDays(3);
final _nextWeek = _sunday.addDays(7);
final _task = TaskId('study');
const _bench = 'sets:Bench:kg:weight';

final _gym = builtinTaskTypes().singleWhere((t) => t.name == 'Gym');
final _book = builtinTaskTypes().singleWhere((t) => t.name == 'Book');

ActivityLog _log(
  String id,
  LocalDate date,
  TaskType type,
  Map<String, Object?> values, {
  int hour = 12,
}) => ActivityLog(
  id: id,
  taskId: 'study',
  recordedAt: DateTime.utc(date.year, date.month, date.day, hour),
  type: type,
  values: values,
);

ActivityLog _weighed(String id, LocalDate date, num weight, {int hour = 12}) =>
    _log(id, date, readingSetup().type, {'weight': weight}, hour: hour);

ActivityLog _lifted(String id, LocalDate date, num load) =>
    _log(id, date, _gym, {
      'sets': [
        {'exercise': 'Bench', 'reps': 5, 'weight': load, 'unit': 'kg'},
      ],
    });

Goal _level({
  GoalReading reading = GoalReading.latest,
  GoalDirection direction = GoalDirection.atMost,
  double target = 78,
  String metric = 'weight',
  String unit = 'kg',
  List<GoalBreak> breaks = const [],
}) => Goal(
  id: GoalId('level'),
  title: 'Weight',
  measure: GoalMeasure(
    GoalMeasureKind.level,
    unit: unit,
    reading: reading,
    direction: direction,
  ),
  cadence: GoalCadence.week,
  startDate: _sunday,
  tasks: [GoalTaskLink(_task, metricId: metric)],
  targets: [GoalTarget(_sunday, target)],
  breaks: breaks,
);

GoalProgress _progress(
  Goal goal,
  List<ActivityLog> logs, {
  TrackingSetup? setup,
  LocalDate? today,
}) => goalProgress(
  goal,
  GoalActivity(logs: logs, setups: {_task: setup ?? readingSetup()}),
  today ?? _wednesday,
  startOfDay: utcStartOfDay,
);

void main() {
  group('readings', () {
    test('latest and best at most read 79 after 80 and 79', () {
      final logs = [_weighed('a', _monday, 80), _weighed('b', _wednesday, 79)];
      for (final reading in GoalReading.values) {
        final goal = _level(reading: reading);

        expect(_progress(goal, logs).current!.actual, 79, reason: reading.name);
      }
    });

    test('loads of 50 and 45 are never added', () {
      final logs = [_lifted('a', _monday, 50), _lifted('b', _wednesday, 45)];
      for (final (reading, expected) in [
        (GoalReading.latest, 45.0),
        (GoalReading.best, 50.0),
      ]) {
        final goal = _level(
          reading: reading,
          direction: GoalDirection.atLeast,
          target: 100,
          metric: _bench,
        );

        expect(
          _progress(
            goal,
            logs,
            setup: TrackingSetup(type: _gym),
          ).current!.actual,
          expected,
        );
      }
    });

    test('latest follows the instant, then the log order', () {
      final logs = [
        _weighed('b', _monday, 70, hour: 9),
        _weighed('a', _monday, 71, hour: 9),
        _weighed('c', _sunday, 72),
      ];

      expect(_progress(_level(), logs).current!.actual, 70);
    });

    test('a book level reads the page reached, not the pages read', () {
      final logs = [
        _log('a', _monday, _book, {'currentPage': 40}),
        _log('b', _wednesday, _book, {'currentPage': 90}),
      ];
      final goal = _level(
        direction: GoalDirection.atLeast,
        target: 300,
        metric: 'currentPage',
        unit: '',
      );

      expect(
        _progress(
          goal,
          logs,
          setup: TrackingSetup(type: _book),
        ).current!.actual,
        90,
      );
    });

    test('only readings of the period outside breaks count', () {
      final logs = [
        _weighed('before', _sunday.addDays(-1), 60),
        _weighed('a', _monday, 80),
        _weighed('b', _wednesday, 79),
      ];
      final goal = _level(
        breaks: [
          GoalBreak(
            id: 'rest',
            kind: GoalBreakKind.manual,
            from: _wednesday,
            until: _wednesday,
          ),
        ],
      );

      expect(_progress(goal, logs).current!.actual, 80);
    });
  });

  group('results', () {
    test('at most 78 is met at 78 and not at 79', () {
      for (final reading in GoalReading.values) {
        final goal = _level(reading: reading);
        for (final (value, open, closed) in [
          (78, GoalResult.met, GoalResult.met),
          (79, GoalResult.inProgress, GoalResult.notMet),
          (77, GoalResult.met, GoalResult.met),
        ]) {
          final logs = [_weighed('a', _monday, value)];

          expect(_progress(goal, logs).current!.result, open);
          final history = _progress(goal, logs, today: _nextWeek).history;
          expect(history.single.result, closed);
        }
      }
    });

    test('at least is met at and above the target, never exceeded', () {
      final goal = _level(direction: GoalDirection.atLeast);

      for (final (value, result) in [
        (77, GoalResult.inProgress),
        (78, GoalResult.met),
        (90, GoalResult.met),
      ]) {
        final current = _progress(goal, [
          _weighed('a', _monday, value),
        ]).current!;

        expect(current.result, result);
        expect(current.isLimit, isFalse);
        expect(current.remaining, isNull);
        expect(current.percent, isNull);
        expect(current.barPercent, isNull);
      }
    });

    test('latest is no longer met once a later reading passes it', () {
      final logs = [_weighed('a', _monday, 78), _weighed('b', _wednesday, 79)];

      expect(_progress(_level(), logs).current!.result, GoalResult.inProgress);
      expect(
        _progress(_level(reading: GoalReading.best), logs).current!.result,
        GoalResult.met,
      );
    });

    test('a period without readings has no reading and no closed result', () {
      final open = _progress(_level(), const []);
      expect(open.current!.actual, isNull);
      expect(open.current!.result, GoalResult.inProgress);
      expect(open.pacePerDay, isNull);
      expect(open.expected, isNull);

      final closed = _progress(_level(), const [], today: _nextWeek);
      expect(closed.history.single.actual, isNull);
      expect(closed.history.single.result, isNull);
      expect(closed.consistency, isNull);
    });

    test('a period fully on a break shows the break', () {
      final goal = _level(
        breaks: [
          GoalBreak(
            id: 'rest',
            kind: GoalBreakKind.manual,
            from: _sunday,
            until: _nextWeek.addDays(-1),
          ),
        ],
      );

      final progress = _progress(goal, const [], today: _nextWeek);

      expect(progress.history.single.result, GoalResult.onBreak);
      expect(progress.consistency, isNull);
    });

    test('Goals reached counts an open level', () {
      final goal = _level();
      final reading = calculateIndicators(
        IndicatorCalculation(
          indicators: [
            Indicator(
              id: 'reached',
              measure: IndicatorMeasure.goalsReached,
              source: const IndicatorSource.everything(),
              view: IndicatorView.number,
            ),
          ],
          viewed: IndicatorPeriod.week,
          today: _wednesday,
          startOfDay: utcStartOfDay,
          goals: [
            (
              goal: goal,
              progress: _progress(goal, [_weighed('a', _monday, 78)]),
            ),
          ],
        ),
      ).single;

      expect(reading.value, 1);
      expect(reading.whole, 1);
    });
  });

  group('compatibility', () {
    test('numbers and exercise weights are readings, counts are not', () {
      final metrics = goalLevelMetrics(TrackingSetup(type: _gym), [
        _lifted('a', _monday, 50),
      ]);

      expect(metrics.map((m) => m.id), unorderedEquals(['duration', _bench]));
      expect(goalLevelMetrics(TrackingSetup(), const []), isEmpty);
    });

    test('a level is offered for one chosen task with a number', () {
      GoalSuggestionTask task(String id, TrackingSetup setup) =>
          (id: id, setup: setup, metrics: goalRecordedMetrics(setup, const []));
      final weight = task('a', readingSetup());
      bool offers(List<GoalSuggestionTask> tasks, {bool levels = true}) =>
          goalSuggestions(
            tasks,
            levels: levels,
          ).measures.contains(GoalMeasureKind.level);

      expect(offers([weight]), isTrue);
      expect(offers([weight, task('b', readingSetup())]), isFalse);
      expect(offers([task('c', TrackingSetup())]), isFalse);
      expect(offers(const []), isFalse);
      expect(offers([weight], levels: false), isFalse);
    });
  });

  group('editor', () {
    late FakeGoals goals;
    late FakeLogs logs;

    Future<GoalEditorViewModel> open([String? id]) async {
      var next = 0;
      final model = GoalEditorViewModel(
        goals,
        logs,
        goalId: id == null ? null : GoalId(id),
        newId: () => 'new-${next++}',
        clock: () => DateTime.utc(2027, 1, 6, 12),
        startOfDay: utcStartOfDay,
      );
      addTearDown(model.dispose);
      await model.load();
      return model;
    }

    setUp(() {
      goals = FakeGoals();
      logs = FakeLogs()
        ..setups.addAll({
          'study': readingSetup(),
          'gym': TrackingSetup(type: _gym),
          'plain': TrackingSetup(),
        })
        ..logs.add(
          ActivityLog(
            id: 'lift',
            taskId: 'gym',
            recordedAt: DateTime.utc(2027, 1, 4),
            type: _gym,
            values: _lifted('x', _monday, 50).values,
          ),
        );
    });

    test('saves the number, reading, direction and a decimal target', () async {
      final model = await open();
      model.toggleTask(_task, true);
      model.setMeasure(GoalMeasureKind.level);
      expect(model.draft.links[_task], 'weight');
      expect(model.unit, 'kg');
      model.setReading(GoalReading.best);
      model.setDirection(GoalDirection.atMost);
      model.setAmount('77,5');

      expect(await model.save(suggestedTitle: 'Weight'), isTrue);

      final saved = goals.saves.single.$1;
      expect(saved.measure.kind, GoalMeasureKind.level);
      expect(saved.measure.reading, GoalReading.best);
      expect(saved.measure.direction, GoalDirection.atMost);
      expect(saved.measure.unit, 'kg');
      expect(saved.tasks.single.metricId, 'weight');
      expect(saved.targets.single.target, 77.5);
    });

    test('the unit follows the chosen number and clears its target', () async {
      final model = await open();
      model.toggleTask(TaskId('gym'), true);
      model.setMeasure(GoalMeasureKind.level);
      model.chooseMetric(TaskId('gym'), 'duration');
      model.setAmount('1500');
      expect(model.unit, 'seconds');

      model.chooseMetric(TaskId('gym'), _bench);

      expect(model.unit, 'kg');
      expect(model.draft.amount, isEmpty);
    });

    test('a second task makes a level unusable without dropping it', () async {
      final model = await open();
      model.toggleTask(_task, true);
      model.setMeasure(GoalMeasureKind.level);
      model.setAmount('78');
      model.toggleTask(TaskId('gym'), true);

      expect(model.draft.measure, GoalMeasureKind.level);
      expect(model.measureCleared, isTrue);
      expect(model.levelNeedsOneTask, isTrue);
      expect(await model.save(suggestedTitle: 'Weight'), isFalse);

      model.toggleTask(TaskId('gym'), false);
      expect(model.measureCleared, isFalse);
      expect(model.unit, 'kg');
    });

    test('a task without a number cannot have a level', () async {
      final model = await open();
      model.toggleTask(TaskId('plain'), true);
      model.setMeasure(GoalMeasureKind.level);

      expect(model.measureCleared, isTrue);
      expect(model.unsharedMeasures.last.measure, GoalMeasureKind.level);
      expect(
        model.unsharedMeasures.last.tasks.single.refusal,
        GoalTaskRefusal.noMetric,
      );
    });

    test('a task type cannot have a level', () async {
      logs.taskTypes.add(readingSetup().type);
      final model = await open();
      model.toggleTask(_task, true);
      model.setMeasure(GoalMeasureKind.level);
      model.setByType(true);
      model.setSourceType('weight');

      expect(
        model.suggestions.measures,
        isNot(contains(GoalMeasureKind.level)),
      );
      expect(model.measureCleared, isTrue);
    });

    test('editing keeps the level and refuses a second task', () async {
      goals.goals.add(_level(reading: GoalReading.best));
      final model = await open('level');
      model.setReading(GoalReading.latest);
      model.setDirection(GoalDirection.atLeast);

      final other = model.options.singleWhere((o) => o.id == TaskId('gym'));
      expect(other.refusal, GoalTaskRefusal.oneTaskOnly);
      expect(other.enabled, isFalse);
      model.setTitle('Edited');
      expect(await model.save(), isTrue);

      final saved = goals.saves.single.$1;
      expect(saved.measure.reading, GoalReading.best);
      expect(saved.measure.direction, GoalDirection.atMost);
      expect(saved.tasks.single.metricId, 'weight');
    });

    test('task details do not offer a second task to a level', () async {
      goals.goals.add(_level());
      final model = TaskGoalsViewModel(
        LoadTaskContributions(
          goals,
          logs,
          FakeCompletions(),
          clock: () => DateTime.utc(2027, 1, 6, 12),
          startOfDay: utcStartOfDay,
          calculate: calculateInline,
        ),
        TaskId('gym'),
      );
      addTearDown(model.dispose);
      await model.load();

      expect(model.options.single.refusal, GoalTaskRefusal.oneTaskOnly);
    });
  });
}
