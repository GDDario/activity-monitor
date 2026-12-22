import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';

import '../helpers/fake_goal_sources.dart';

void main() {
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  // 2027-01-20 is a Wednesday.
  late DateTime now;
  late ProgressViewModel model;
  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs();
    tasks = FakeCompletions();
    now = DateTime.utc(2027, 1, 20, 18);
    model = ProgressViewModel(
      LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => now,
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      ),
    );
    addTearDown(model.dispose);
  });

  test('groups goals and their totals by cadence, shortest first', () async {
    goals.goals.addAll([
      testGoal('yearly', cadence: GoalCadence.year),
      testGoal('weekly'),
      testGoal('other', state: GoalState.paused),
      testGoal('old', state: GoalState.archived),
    ]);

    expect(model.groups, isNull);
    final loading = model.load();
    expect(model.loading, isTrue);
    await loading;

    expect(model.loading, isFalse);
    expect(model.unavailable, isFalse);
    expect(model.groups!.map((g) => g.cadence), [
      GoalCadence.week,
      GoalCadence.year,
    ]);
    expect(model.groups!.first.goals.map((g) => g.goal.id.value), [
      'weekly',
      'other',
    ]);
    expect(model.groups!.map((g) => g.totals.single.cadence), [
      GoalCadence.week,
      GoalCadence.year,
    ]);
    expect(model.archived.map((g) => g.id.value), ['old']);
  });

  test('a cadence with only paused goals has no total', () async {
    goals.goals.add(testGoal('paused', state: GoalState.paused));

    await model.load();

    expect(model.groups!.single.totals, isEmpty);
  });

  test('archived goals are shown only on request', () async {
    var notified = 0;
    model.addListener(() => notified++);

    expect(model.showArchived, isFalse);
    model.toggleArchived();

    expect(model.showArchived, isTrue);
    expect(notified, 1);
  });

  test('reloads after goal, log, and occurrence changes', () async {
    await model.load();

    goals.goals.add(testGoal('goal'));
    goals.changed.add(GoalId('goal'));
    await pumpEventQueue();
    expect(model.groups!.single.goals.single.progress.current!.actual, 0);

    logs.logs.add(studyLog('log', LocalDate(2027, 1, 19)));
    logs.changed.add('study');
    await pumpEventQueue();
    expect(model.groups!.single.goals.single.progress.current!.actual, 3600);

    goals.goals.add(testGoal('done', kind: GoalMeasureKind.occurrences));
    await model.load();
    goals.goals.removeLast();
    tasks.changeOccurrences();
    await pumpEventQueue();
    expect(model.groups!.single.goals, hasLength(1));
  });

  test('a failed load is reported and can be retried', () async {
    goals.failure = const GoalFailure('storageUnavailable');

    await model.load();

    expect(model.unavailable, isTrue);
    expect(model.groups, isNull);
    expect(model.loading, isFalse);

    goals.failure = null;
    await model.load();

    expect(model.unavailable, isFalse);
    expect(model.groups, isEmpty);
  });

  test('keeps the last results when a reload fails', () async {
    goals.goals.add(testGoal('goal'));
    await model.load();
    tasks.failNext = TaskFailure(TaskFailureCode.storageUnavailable);
    goals.goals.add(testGoal('done', kind: GoalMeasureKind.occurrences));

    await model.load();

    expect(model.unavailable, isTrue);
    expect(model.groups!.single.goals.single.goal.id.value, 'goal');
  });

  test('reloads when the app is resumed', () async {
    await model.load();
    goals.goals.add(testGoal('goal'));

    model.setResumed(false);
    model.setResumed(true);
    await pumpEventQueue();

    expect(model.groups!.single.goals, hasLength(1));
  });

  testWidgets('moves to the new period after midnight', (tester) async {
    now = DateTime(2027, 1, 23, 23, 59);
    goals.goals.add(testGoal('goal'));
    final timed = ProgressViewModel(
      LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => now,
        calculate: calculateInline,
      ),
    );
    await timed.load();
    expect(
      timed.groups!.single.goals.single.progress.current!.start,
      LocalDate(2027, 1, 17),
    );

    now = DateTime(2027, 1, 24, 0, 0, 1);
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await tester.pump();

    expect(
      timed.groups!.single.goals.single.progress.current!.start,
      LocalDate(2027, 1, 24),
    );
    timed.dispose();
  });
}
