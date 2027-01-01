import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 18);

void main() {
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late LoadTaskContributions load;
  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs();
    tasks = FakeCompletions();
    load = LoadTaskContributions(
      goals,
      logs,
      tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
    );
  });

  test("lists the task's goals with its own share of this period", () async {
    goals.goals.addAll([
      testGoal('shared', tasks: ['study', 'reading']),
      testGoal('unrelated', tasks: ['reading']),
      testGoal('paused', state: GoalState.paused, cadence: GoalCadence.month),
      testGoal('archived', state: GoalState.archived),
    ]);
    logs.logs.addAll([
      studyLog('lastWeek', LocalDate(2027, 1, 12), hours: 4),
      studyLog('mine', LocalDate(2027, 1, 18), hours: 2),
      studyLog('theirs', LocalDate(2027, 1, 18), taskId: 'reading', hours: 5),
    ]);

    final contributions = await load.execute(TaskId('study'));

    expect(contributions.map((c) => (c.goal.id.value, c.contribution)), [
      ('shared', 7200),
      ('paused', 21600),
    ]);
    // The goal is returned whole, with all its tasks.
    expect(contributions.first.goal.tasks, hasLength(2));
    expect(logs.logRequests, [
      ('study', LocalDateRange(LocalDate(2027, 1, 4), LocalDate(2027, 1, 31))),
    ]);
  });

  test('counts completed occurrences of the task', () async {
    goals.goals.add(
      testGoal(
        'done',
        kind: GoalMeasureKind.occurrences,
        tasks: ['study', 'reading'],
        target: 3,
      ),
    );
    tasks.completed.addAll([
      (taskId: TaskId('study'), effectiveDate: LocalDate(2027, 1, 18)),
      (taskId: TaskId('reading'), effectiveDate: LocalDate(2027, 1, 18)),
    ]);

    final contributions = await load.execute(TaskId('study'));

    expect(contributions.single.contribution, 1);
  });

  test('a goal that has not started has no contribution yet', () async {
    goals.goals.add(testGoal('later', start: LocalDate(2027, 3, 1)));

    final contributions = await load.execute(TaskId('study'));

    expect(contributions.single.contribution, isNull);
    expect(contributions.single.hasCurrentPeriod, isFalse);
  });

  test('a missing reading is distinguishable from a future period', () async {
    goals.goals.add(
      Goal(
        id: GoalId('rate'),
        title: 'Rate',
        measure: const GoalMeasure(GoalMeasureKind.completionRate),
        cadence: GoalCadence.week,
        startDate: LocalDate(2027, 1, 4),
        tasks: [GoalTaskLink(TaskId('study'))],
        targets: [GoalTarget(LocalDate(2027, 1, 4), 50)],
      ),
    );
    final contribution = (await load.execute(TaskId('study'))).single;
    expect(contribution.contribution, isNull);
    expect(contribution.hasCurrentPeriod, isTrue);
  });

  test('a task without goals reads no activity', () async {
    expect(await load.execute(TaskId('study')), isEmpty);
    expect(logs.logRequests, isEmpty);
    expect(logs.setupRequests, isEmpty);
  });

  test('unreadable logs make storage unavailable', () async {
    goals.goals.add(testGoal('goal'));
    logs.failure = const TrackingFailure('storageUnavailable');

    await expectLater(
      load.execute(TaskId('study')),
      throwsA(
        isA<GoalFailure>().having((e) => e.code, 'code', 'storageUnavailable'),
      ),
    );
  });
}
