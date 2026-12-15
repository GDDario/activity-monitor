import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/view_models/week_goals_card_view_model.dart';

import '../helpers/fake_goal_sources.dart';

void main() {
  late FakeGoals goals;
  late FakeLogs logs;
  late ProgressViewModel progress;
  late WeekGoalsCardViewModel model;
  setUp(() {
    goals = FakeGoals();
    logs = FakeLogs()..logs.add(studyLog('log', LocalDate(2027, 1, 19)));
    progress = ProgressViewModel(
      LoadGoalProgress(
        goals,
        logs,
        FakeCompletions(),
        // 2027-01-20 is a Wednesday.
        clock: () => DateTime.utc(2027, 1, 20, 18),
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      ),
    );
    model = WeekGoalsCardViewModel(progress);
    addTearDown(progress.dispose);
  });

  test('counts met, exceeded, and in-progress weekly goals', () async {
    goals.goals.addAll([
      testGoal('met', target: 3600),
      testGoal('exceeded', target: 60),
      testGoal('behind'),
      testGoal('untouched', tasks: ['other']),
      testGoal('resting').copyWith(
        breaks: [
          GoalBreak(
            id: 'holiday',
            kind: GoalBreakKind.manual,
            from: LocalDate(2027, 1, 17),
            until: LocalDate(2027, 1, 23),
          ),
        ],
      ),
    ]);

    expect(model.summary, isNull);
    await progress.load();

    // A goal on a break is neither met nor in progress.
    expect(model.summary, (met: 2, inProgress: 2, total: 5));
  });

  test('only active weekly goals that have started count', () async {
    goals.goals.addAll([
      testGoal('paused', state: GoalState.paused),
      testGoal('archived', state: GoalState.archived),
      testGoal('monthly', cadence: GoalCadence.month),
      testGoal('later', start: LocalDate(2027, 1, 25)),
    ]);

    await progress.load();
    expect(model.summary, isNull);

    goals.goals.add(testGoal('weekly'));
    await progress.load();
    expect(model.summary, (met: 0, inProgress: 1, total: 1));
  });

  test('offers no outdated summary while goals are unavailable', () async {
    goals.goals.add(testGoal('weekly'));
    await progress.load();

    goals.failure = const GoalFailure('storageUnavailable');
    await progress.load();
    expect(model.summary, isNull);

    goals.failure = null;
    await progress.load();
    expect(model.summary, isNotNull);
  });

  test('follows goal changes until disposed', () async {
    await progress.load();
    var notified = 0;
    model.addListener(() => notified++);

    goals.goals.add(testGoal('weekly'));
    goals.changed.add(GoalId('weekly'));
    await pumpEventQueue();
    expect(notified, isPositive);
    expect(model.summary!.total, 1);

    model.dispose();
    final seen = notified;
    await progress.load();
    expect(notified, seen);
  });
}
