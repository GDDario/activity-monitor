import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-03 is a Sunday; 2027-01-06 the Wednesday of that week.
final _sunday = LocalDate(2027, 1, 3);
final _wednesday = _sunday.addDays(3);
final _nextWeek = _sunday.addDays(7);
const _limit = GoalMeasure(
  GoalMeasureKind.time,
  direction: GoalDirection.atMost,
);

Goal _goal({List<GoalBreak> breaks = const []}) => Goal(
  id: GoalId('series'),
  title: 'Series',
  measure: _limit,
  cadence: GoalCadence.week,
  startDate: _sunday,
  tasks: [GoalTaskLink(TaskId('study'))],
  targets: [GoalTarget(_sunday, 5 * 3600)],
  breaks: breaks,
);

GoalActivity _watched(num hours) => GoalActivity(
  logs: [if (hours > 0) studyLog('log', _wednesday, hours: hours)],
);

GoalProgress _progress(num hours, LocalDate today, {Goal? goal}) =>
    goalProgress(
      goal ?? _goal(),
      _watched(hours),
      today,
      startOfDay: utcStartOfDay,
    );

void main() {
  group('a weekly limit of 5 h', () {
    test('stays in progress below, at and above the limit while open', () {
      for (final (hours, left) in [(3, 2), (5, 0), (6, 0)]) {
        final progress = _progress(hours, _wednesday);
        final current = progress.current!;

        expect(current.result, GoalResult.inProgress);
        expect(current.isLimit, isTrue);
        expect(current.remaining, left * 3600);
        expect(current.percent, isNull);
        expect(current.barPercent, hours * 20);
        expect(progress.pacePerDay, isNull);
        expect(progress.expected, isNull);
      }
    });

    test('is met when the week closes at or below the limit', () {
      for (final (hours, result, met) in [
        (0.0, GoalResult.met, 1),
        (5.0, GoalResult.met, 1),
        (5 + 1 / 60, GoalResult.notMet, 0),
      ]) {
        final progress = _progress(hours, _nextWeek);

        expect(progress.history.single.result, result, reason: '$hours h');
        expect(progress.consistency!.met, met);
        expect(progress.consistency!.eligible, 1);
      }
    });

    test('shows a break, open or closed, outside consistency', () {
      final goal = _goal(
        breaks: [
          GoalBreak(
            id: 'vacation',
            kind: GoalBreakKind.manual,
            from: _sunday,
            until: _sunday.addDays(6),
          ),
        ],
      );

      expect(
        _progress(6, _wednesday, goal: goal).current!.result,
        GoalResult.onBreak,
      );
      final closed = _progress(6, _nextWeek, goal: goal);
      expect(closed.history.single.result, GoalResult.onBreak);
      expect(closed.consistency, isNull);
    });
  });

  group('editor', () {
    final now = DateTime.utc(2027, 1, 20, 15);
    late FakeGoals goals;
    late FakeLogs logs;

    setUp(() {
      goals = FakeGoals();
      logs = FakeLogs()
        ..taskTypes.add(studyType())
        ..setups['study'] = TrackingSetup(type: studyType());
    });

    Future<GoalEditorViewModel> open([String? id]) async {
      var next = 0;
      final model = GoalEditorViewModel(
        goals,
        logs,
        goalId: id == null ? null : GoalId(id),
        newId: () => 'new-${++next}',
        clock: () => now,
        startOfDay: utcStartOfDay,
      );
      addTearDown(model.dispose);
      await model.load();
      return model;
    }

    test('starts at least and saves the chosen limit', () async {
      final model = await open();
      expect(model.draft.direction, GoalDirection.atLeast);
      model
        ..toggleTask(TaskId('study'), true)
        ..setDirection(GoalDirection.atMost)
        ..setTitle('Series')
        ..setHours('5');

      expect(await model.save(), isTrue);
      expect(goals.saves.single.$1.measure.direction, GoalDirection.atMost);
    });

    test('saves a limit over every task of a type', () async {
      final model = await open();
      model
        ..setByType(true)
        ..setSourceType(studyType().id)
        ..setDirection(GoalDirection.atMost)
        ..setTitle('Series')
        ..setHours('5');

      expect(await model.save(), isTrue);
      expect(goals.saves.single.$1.measure.direction, GoalDirection.atMost);
    });

    test('still needs a positive limit', () async {
      final model = await open();
      model
        ..toggleTask(TaskId('study'), true)
        ..setDirection(GoalDirection.atMost)
        ..setTitle('Series')
        ..setHours('0');

      expect(model.errors, {'target': 'invalid'});
    });

    test('keeps the direction only for measures that accept it', () async {
      final model = await open();
      model
        ..toggleTask(TaskId('study'), true)
        ..setDirection(GoalDirection.atMost)
        ..setMeasure(GoalMeasureKind.sessions);
      expect(model.draft.direction, GoalDirection.atMost);

      model.setMeasure(GoalMeasureKind.completionRate);
      expect(model.draft.direction, GoalDirection.atLeast);
      model.setDirection(GoalDirection.atMost);
      expect(model.draft.direction, GoalDirection.atLeast);

      model.setMeasure(GoalMeasureKind.occurrences);
      expect(model.draft.direction, GoalDirection.atLeast);
    });

    test('shows the direction of a saved goal without changing it', () async {
      goals.goals.add(_goal());
      final model = await open('series');
      expect(model.draft.direction, GoalDirection.atMost);

      model.setDirection(GoalDirection.atLeast);

      expect(model.draft.direction, GoalDirection.atMost);
      expect(model.dirty, isFalse);
    });
  });
}
