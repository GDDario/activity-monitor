import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/task_goals_view_model.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 18);
final _study = TaskId('study');

/// Two numbers in pages and one in kilometres.
TrackingSetup _pagesSetup() => TrackingSetup(
  type: TaskType(
    id: 'custom',
    name: 'Custom',
    icon: 'task',
    fields: [
      TrackingField(
        id: 'read',
        label: 'Read',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: 'pages',
      ),
      TrackingField(
        id: 'written',
        label: 'Written',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: 'pages',
      ),
      TrackingField(
        id: 'walked',
        label: 'Walked',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: 'km',
      ),
    ],
  ),
);

void main() {
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late TaskGoalsViewModel model;
  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs()..setups['study'] = TrackingSetup(type: studyType());
    tasks = FakeCompletions();
    model = TaskGoalsViewModel(
      LoadTaskContributions(
        goals,
        logs,
        tasks,
        clock: () => _now,
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      ),
      _study,
    );
    addTearDown(() => model.dispose());
  });

  Goal pages(String id, {String unit = 'pages'}) => Goal(
    id: GoalId(id),
    title: id,
    measure: GoalMeasure(GoalMeasureKind.metric, unit: unit),
    cadence: GoalCadence.week,
    startDate: LocalDate(2027, 1, 4),
    tasks: const [],
    targets: [GoalTarget(LocalDate(2027, 1, 4), 100)],
  );

  List<String> linked() => [for (final c in model.linked!) c.goal.id.value];
  GoalLinkOption option(String id) =>
      model.options.singleWhere((o) => o.goal.id.value == id);

  test(
    'type sources are not offered and cannot be linked from a task',
    () async {
      goals.goals.add(
        Goal(
          id: GoalId('type'),
          title: 'Type',
          measure: const GoalMeasure(GoalMeasureKind.time),
          cadence: GoalCadence.week,
          startDate: LocalDate(2027, 1, 4),
          sourceTypeId: 'study',
          tasks: [],
          targets: [GoalTarget(LocalDate(2027, 1, 4), 1)],
        ),
      );
      await model.load();
      expect(model.unavailable, isFalse);
      expect(model.options, isEmpty);
      expect(await model.link(GoalId('type')), isFalse);
      expect(goals.goals.single.tasks, isEmpty);
    },
  );

  test('lists linked goals with this period and offers the others', () async {
    goals.goals.addAll([
      testGoal('mine'),
      testGoal('other', tasks: ['reading']),
      testGoal('gone', state: GoalState.archived, tasks: ['reading']),
      testGoal('old', state: GoalState.archived),
    ]);
    logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 2));

    await model.load();

    expect(linked(), ['mine']);
    expect(model.linked!.single.contribution, 7200);
    // Archived goals are read-only, so they are neither listed nor offered.
    expect(model.options.map((o) => o.goal.id.value), ['other']);
    expect(option('other').refusal, isNull);
  });

  test('links a goal and shows what the task adds to it', () async {
    goals.goals.add(testGoal('other', tasks: ['reading']));
    logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 2));
    await model.load();

    expect(await model.link(GoalId('other')), isTrue);

    expect(goals.goals.single.tasks.map((t) => t.taskId.value), [
      'reading',
      'study',
    ]);
    expect(goals.goals.single.tasks.last.metricId, isNull);
    expect(linked(), ['other']);
    expect(model.linked!.single.contribution, 7200);
    expect(model.options, isEmpty);
  });

  test('says why a task cannot provide a measure and does not link', () async {
    logs.setups['study'] = TrackingSetup(
      type: TaskType(id: 'plain', name: 'Plain', icon: 'task', fields: []),
    );
    goals.goals.addAll([testGoal('timed', tasks: []), pages('numbers')]);
    await model.load();

    expect(option('timed').refusal, GoalTaskRefusal.needsDuration);
    expect(option('numbers').refusal, GoalTaskRefusal.noMetric);
    expect(await model.link(GoalId('timed')), isFalse);
    expect(await model.link(GoalId('numbers')), isFalse);
    expect(goals.goals.expand((g) => g.tasks), isEmpty);
  });

  test('refuses readings and checks the task again before linking', () async {
    goals.goals.add(pages('numbers', unit: 'kg'));
    logs.setups['study'] = readingSetup();
    await model.load();
    expect(option('numbers').refusal, GoalTaskRefusal.onlyReadings);
    expect(await model.link(GoalId('numbers')), isFalse);
    logs.setups['study'] = _pagesSetup();
    goals.goals.add(pages('pages'));
    await model.load();
    expect(option('pages').refusal, isNull);
    logs.setups['study'] = readingSetup();
    expect(await model.link(GoalId('pages')), isFalse);
    expect(goals.goals.expand((g) => g.tasks), isEmpty);
  });

  test('names the other units of a unit mismatch', () async {
    logs.setups['study'] = _pagesSetup();
    goals.goals.add(pages('money', unit: 'BRL'));
    await model.load();

    expect(option('money').refusal, GoalTaskRefusal.unitMismatch);
    expect(option('money').otherUnits, ['km', 'pages']);
  });

  test('links a metric goal with the chosen metric in its unit', () async {
    logs.setups['study'] = _pagesSetup();
    goals.goals.add(pages('numbers'));
    await model.load();

    expect(option('numbers').metrics.map((m) => m.id), ['read', 'written']);
    expect(option('numbers').metricId, 'read');
    model.chooseMetric(GoalId('numbers'), 'walked');
    expect(option('numbers').metricId, 'read');
    model.chooseMetric(GoalId('numbers'), 'written');
    expect(option('numbers').metricId, 'written');

    expect(await model.link(GoalId('numbers')), isTrue);
    expect(goals.goals.single.tasks.single.metricId, 'written');
  });

  test('checks the task again as it is when linking', () async {
    goals.goals.add(testGoal('timed', tasks: []));
    await model.load();
    logs.setups['study'] = TrackingSetup(
      type: TaskType(id: 'plain', name: 'Plain', icon: 'task', fields: []),
    );

    expect(await model.link(GoalId('timed')), isFalse);

    expect(model.failure, 'incompatible');
    expect(goals.goals.single.tasks, isEmpty);
    expect(option('timed').refusal, GoalTaskRefusal.needsDuration);
  });

  test('unlinking the last task keeps the goal', () async {
    goals.goals.add(testGoal('mine'));
    await model.load();

    expect(await model.unlink(GoalId('mine')), isTrue);

    expect(goals.goals.single.tasks, isEmpty);
    expect(model.linked, isEmpty);
    expect(model.options.single.goal.id.value, 'mine');
  });

  test('a goal archived elsewhere stays unchanged', () async {
    goals.goals.add(testGoal('mine'));
    await model.load();
    goals.goals[0] = testGoal('mine', state: GoalState.archived);

    expect(await model.unlink(GoalId('mine')), isFalse);

    expect(model.failure, 'archived');
    expect(goals.goals.single.tasks, hasLength(1));
    expect(model.linked, isEmpty);
  });

  test('a failed link stores nothing and can be repeated', () async {
    goals.goals.add(testGoal('other', tasks: []));
    await model.load();
    goals.saveFailure = const GoalFailure('storageUnavailable');

    expect(await model.link(GoalId('other')), isFalse);
    expect(model.failure, 'storageUnavailable');
    expect(model.busy, isFalse);

    goals.saveFailure = null;
    expect(await model.link(GoalId('other')), isTrue);
    expect(model.failure, isNull);
  });

  test('a newer change to the goal is reported as a conflict', () async {
    goals.goals.add(testGoal('other', tasks: []));
    await model.load();
    goals.saveFailure = const GoalFailure('conflict');

    expect(await model.link(GoalId('other')), isFalse);
    expect(model.failure, 'conflict');
  });

  test('reports unreadable goals and recovers on reload', () async {
    goals.failure = const GoalFailure('storageUnavailable');
    await model.load();
    expect(model.unavailable, isTrue);
    expect(model.linked, isNull);

    goals.failure = null;
    await model.load();
    expect(model.unavailable, isFalse);
    expect(model.linked, isEmpty);
  });

  test('recalculates when activity changes', () async {
    goals.goals.add(testGoal('mine'));
    await model.load();
    logs.logs.add(studyLog('log', LocalDate(2027, 1, 18)));

    logs.changed.add('study');
    await pumpEventQueue();

    expect(model.linked!.single.contribution, 3600);
  });

  test('a task that is gone is unavailable', () async {
    logs.setups.clear();
    await model.load();
    expect(model.unavailable, isTrue);
  });

  test('unreadable activity is reported', () async {
    goals.goals.add(testGoal('mine'));
    logs.failure = const TrackingFailure('storageUnavailable');
    await model.load();
    expect(model.unavailable, isTrue);
  });
}
