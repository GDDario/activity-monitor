import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 18);

final _weekStart = LocalDate(2027, 1, 17);
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);
const _page = builtinBookCurrentPageFieldId;

Goal _typeGoal(
  String id,
  GoalMeasureKind kind, {
  TaskType? type,
  String? field,
  String? unit,
  double target = 1000000,
}) => Goal(
  id: GoalId(id),
  title: id,
  measure: GoalMeasure(kind, unit: unit),
  cadence: GoalCadence.week,
  startDate: _weekStart,
  tasks: const [],
  sourceTypeId: (type ?? _book).id,
  sourceFieldId: field,
  targets: [
    GoalTarget(
      _weekStart,
      kind == GoalMeasureKind.completionRate ? 80 : target,
    ),
  ],
);

ActivityLog _log(
  String id,
  String task,
  int day, {
  TaskType? type,
  int? page,
  num hours = 1,
}) => ActivityLog(
  id: id,
  taskId: task,
  recordedAt: DateTime.utc(2027, 1, day, 12),
  type: type ?? _book,
  values: {'duration': hours * 3600, _page: ?page},
);

void main() {
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late LoadGoalProgress load;

  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs()..taskTypes.addAll([_book, studyType()]);
    logs.setups.addAll({
      'novel': TrackingSetup(type: _book),
      'course': TrackingSetup(type: studyType()),
    });
    tasks = FakeCompletions();
    load = LoadGoalProgress(
      goals,
      logs,
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    );
  });

  Future<GoalStanding> standing(Goal goal) async {
    goals.goals.add(goal);
    return load.execute(goal.id);
  }

  void plan(String task, int day, {bool completed = true}) {
    final id = OccurrenceId('$task-$day');
    final date = LocalDate(2027, 1, day);
    tasks.occurrences[id] = TaskOccurrence(
      id: id,
      taskId: TaskId(task),
      scheduledDate: date,
      effectiveDate: date,
      completed: completed,
    );
    if (completed) {
      tasks.completed.add((taskId: TaskId(task), effectiveDate: date));
    }
  }

  test('a book created later counts; another type does not', () async {
    goals.goals.add(_typeGoal('time', GoalMeasureKind.time));
    logs.logs.addAll([
      _log('a', 'novel', 18),
      _log('b', 'course', 18, type: studyType(), hours: 5),
    ]);
    var progress = (await load.execute(GoalId('time'))).progress;
    expect(progress.current!.actual, 3600);

    logs.setups['sequel'] = TrackingSetup(type: _book);
    logs.logs.add(_log('c', 'sequel', 19, hours: 2));
    progress = (await load.execute(GoalId('time'))).progress;

    expect(progress.current!.actual, 3 * 3600);
    expect(progress.sourceType!.id, _book.id);
    expect(progress.contributors, {'novel', 'sequel'});
  });

  test('a task counts by its current type', () async {
    // The course was a book before; its old time no longer counts by type.
    logs.setups['course'] = TrackingSetup(
      type: studyType(),
      history: [TrackingSetup(type: _book)],
    );
    logs.logs.addAll([_log('a', 'course', 18, page: 30)]);

    final time = await standing(_typeGoal('time', GoalMeasureKind.time));
    final pages = await standing(
      _typeGoal('pages', GoalMeasureKind.metric, field: _page, unit: 'pages'),
    );

    expect(time.progress.current!.actual, 0);
    // A number keeps what was recorded under the type.
    expect(pages.progress.current!.actual, 30);
  });

  test('a number ignores values recorded under another type', () async {
    logs.setups['novel'] = TrackingSetup(type: _book);
    logs.logs.addAll([
      _log('a', 'novel', 18, page: 20),
      ActivityLog(
        id: 'b',
        taskId: 'novel',
        recordedAt: DateTime.utc(2027, 1, 19),
        type: TaskType(
          id: 'other',
          name: 'Other',
          icon: 'task',
          fields: [
            TrackingField(
              id: _page,
              label: 'Pages',
              kind: FieldKind.number,
              scope: FieldScope.log,
              unit: 'pages',
            ),
          ],
        ),
        values: const {_page: 500},
      ),
    ]);

    final result = await standing(
      _typeGoal('pages', GoalMeasureKind.metric, field: _page, unit: 'pages'),
    );

    expect(result.progress.current!.actual, 20);
  });

  test('a missing type gives no reading and leaves other goals', () async {
    final gone = TaskType(id: 'gone', name: 'Gone', icon: 'task');
    goals.goals.addAll([
      _typeGoal('gone', GoalMeasureKind.sessions, type: gone),
      _typeGoal('book', GoalMeasureKind.sessions),
    ]);
    logs.logs.add(_log('a', 'novel', 18));

    final overview = await load.executeAll();
    final missing = overview.goals.first.progress;

    expect(missing.sourceProblem, GoalSourceProblem.type);
    expect(missing.current!.actual, isNull);
    expect(missing.current!.result, isNull);
    expect(missing.consistency, isNull);
    expect(missing.pacePerDay, isNull);
    expect(overview.goals.last.progress.current!.actual, 1);
    expect(overview.totals.single.actual, 1);
    expect(overview.goals.first.goal.sourceTypeId, 'gone');
  });

  test('a hidden type still counts', () async {
    logs.taskTypes
      ..clear()
      ..add(
        TaskType(
          id: _book.id,
          name: _book.name,
          icon: _book.icon,
          builtin: true,
          hidden: true,
          fields: _book.fields,
        ),
      );
    logs.logs.add(_log('a', 'novel', 18));

    final result = await standing(_typeGoal('time', GoalMeasureKind.time));

    expect(result.progress.sourceProblem, isNull);
    expect(result.progress.current!.actual, 3600);
  });

  test('a field nobody can add up is said to be missing', () async {
    final result = await standing(
      _typeGoal('none', GoalMeasureKind.metric, field: 'nope', unit: 'pages'),
    );

    expect(result.progress.sourceProblem, GoalSourceProblem.field);
    expect(result.progress.current!.actual, isNull);
  });

  test('a removed field keeps its values and says so', () async {
    final without = TaskType(
      id: _book.id,
      name: _book.name,
      icon: _book.icon,
      builtin: true,
      fields: [
        for (final f in _book.fields)
          if (f.id != _page) f,
      ],
    );
    logs.taskTypes
      ..clear()
      ..add(without);
    logs.setups['novel'] = TrackingSetup(
      type: without,
      history: [TrackingSetup(type: _book)],
    );
    logs.logs.add(_log('a', 'novel', 18, page: 30));

    final result = await standing(
      _typeGoal('pages', GoalMeasureKind.metric, field: _page, unit: 'pages'),
    );

    expect(result.progress.current!.actual, 30);
    expect(result.progress.sourceNotice, GoalNoticeKind.metricNoLongerRecorded);
  });

  test('a rate counts the occurrences of every task of the type', () async {
    goals.goals.add(_typeGoal('rate', GoalMeasureKind.completionRate));
    plan('novel', 18);
    plan('novel', 19, completed: false);
    plan('course', 19, completed: false);

    final progress = (await load.execute(GoalId('rate'))).progress;

    expect(progress.current!.planned, 2);
    expect(progress.current!.completed, 1);
    expect(progress.contributors, {'novel'});
  });

  test('activity counted by two goals is totalled once', () async {
    goals.goals.addAll([
      _typeGoal('type', GoalMeasureKind.metric, field: _page, unit: 'pages'),
      Goal(
        id: GoalId('link'),
        title: 'link',
        measure: const GoalMeasure(GoalMeasureKind.metric, unit: 'pages'),
        cadence: GoalCadence.week,
        startDate: _weekStart,
        tasks: [GoalTaskLink(TaskId('novel'), metricId: _page)],
        targets: [GoalTarget(_weekStart, 100)],
      ),
    ]);
    logs.logs.addAll([
      _log('a', 'novel', 18, page: 20),
      _log('b', 'novel', 19, page: 50),
    ]);

    final total = (await load.executeAll()).totals.single;

    expect(total.actual, 50);
    expect(total.overlaps, isTrue);
  });

  test("task details list the goals counting the task's type", () async {
    goals.goals.addAll([
      _typeGoal('book', GoalMeasureKind.time),
      _typeGoal('study', GoalMeasureKind.time, type: studyType()),
    ]);
    logs.setups['sequel'] = TrackingSetup(type: _book);
    logs.logs.addAll([
      _log('a', 'novel', 18),
      _log('b', 'sequel', 18, hours: 2),
    ]);

    final contributions = await LoadTaskContributions(
      goals,
      logs,
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    ).execute(TaskId('sequel'));

    expect(contributions.map((c) => (c.goal.id.value, c.contribution)), [
      ('book', 7200),
    ]);
    expect(contributions.single.sourceType!.id, _book.id);
  });

  group('a goal equals the indicator of its type, measure and week', () {
    for (final (kind, measure) in const [
      (GoalMeasureKind.time, IndicatorMeasure.trackedTime),
      (GoalMeasureKind.sessions, IndicatorMeasure.sessions),
      (GoalMeasureKind.activeDays, IndicatorMeasure.activeDays),
      (GoalMeasureKind.occurrences, IndicatorMeasure.completedTasks),
      (GoalMeasureKind.completionRate, IndicatorMeasure.completionRate),
      (GoalMeasureKind.metric, IndicatorMeasure.field),
    ]) {
      test(kind.name, () async {
        // Tasks that changed type in both directions.
        logs.setups.addAll({
          'sequel': TrackingSetup(type: _book),
          'moved': TrackingSetup(
            type: studyType(),
            history: [TrackingSetup(type: _book)],
          ),
          'arrived': TrackingSetup(
            type: _book,
            history: [TrackingSetup(type: studyType())],
          ),
        });
        logs.logs.addAll([
          _log('a', 'novel', 18, page: 20),
          _log('b', 'novel', 19, page: 55, hours: 2),
          _log('c', 'sequel', 19, page: 10),
          _log('d', 'moved', 18, page: 7, hours: 3),
          _log('e', 'arrived', 20, type: studyType(), hours: 4),
          _log('old', 'novel', 12, page: 5),
          _log('f', 'course', 18, type: studyType()),
        ]);
        plan('novel', 18);
        plan('sequel', 18);
        plan('sequel', 19, completed: false);
        plan('course', 19);
        final metric = kind == GoalMeasureKind.metric;
        goals.goals.add(
          _typeGoal(
            'goal',
            kind,
            field: metric ? _page : null,
            unit: metric ? 'pages' : null,
          ),
        );

        final goal = (await load.execute(GoalId('goal'))).progress.current!;
        final reading =
            (await LoadIndicators(
                  logs,
                  tasks,
                  load,
                  clock: () => _now,
                  startOfDay: utcStartOfDay,
                  calculate: (input) async => calculateIndicators(input),
                ).execute([
                  Indicator(
                    id: 'i',
                    measure: measure,
                    source: IndicatorSource.type(_book.id),
                    view: IndicatorView.number,
                    fieldTypeId: metric ? _book.id : null,
                    fieldId: metric ? _page : null,
                  ),
                ], IndicatorPeriod.week))
                .readings
                .single;

        final expected = kind == GoalMeasureKind.completionRate
            ? reading.value! * 100
            : reading.value!;
        expect(goal.actual, closeTo(expected, 1e-9));
        expect(goal.actual, isPositive);
      });
    }
  });

  test('a book type suggests pages, time and active days', () {
    final result = goalSuggestions([goalTypeSource(_book)]);

    expect(result.measures, contains(GoalMeasureKind.time));
    expect(result.measures, isNot(contains(GoalMeasureKind.level)));
    expect(result.suggestions.first.unit, 'pages');
    expect(result.suggestions.first.metrics, {_book.id: _page});
  });

  test('a type without Duration offers no time', () {
    final plain = TaskType(id: 'plain', name: 'Plain', icon: 'task');

    final result = goalSuggestions([goalTypeSource(plain)]);

    expect(result.measures, isNot(contains(GoalMeasureKind.time)));
    expect(result.measures, isNot(contains(GoalMeasureKind.metric)));
  });
}
