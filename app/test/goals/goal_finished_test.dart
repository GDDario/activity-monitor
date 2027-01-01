import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-17 is a Sunday; 2027-01-20 the Wednesday of that week.
final _sunday = LocalDate(2027, 1, 17);
final _today = LocalDate(2027, 1, 20);
final _newYear = LocalDate(2027, 1, 1);
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);

TrackingSetup _finished(LocalDate day, {TaskType? type}) =>
    TrackingSetup(type: type ?? _book).finish(day);

Goal _goal({
  String id = 'books',
  GoalCadence cadence = GoalCadence.year,
  LocalDate? start,
  LocalDate? end,
  List<String> tasks = const ['novel', 'comic', 'essay'],
  String? type,
  double target = 12,
  List<GoalBreak> breaks = const [],
}) => Goal(
  id: GoalId(id),
  title: id,
  measure: const GoalMeasure(GoalMeasureKind.finishedTasks),
  cadence: cadence,
  startDate: start ?? _newYear,
  endDate: end,
  tasks: type != null
      ? const []
      : [for (final task in tasks) GoalTaskLink(TaskId(task))],
  sourceTypeId: type,
  targets: [GoalTarget(start ?? _newYear, target)],
  breaks: breaks,
);

GoalActivity _activity(Map<String, TrackingSetup> setups) => GoalActivity(
  setups: {for (final e in setups.entries) TaskId(e.key): e.value},
  types: {_book.id: _book},
);

GoalProgress _progress(
  Map<String, TrackingSetup> setups, {
  Goal? goal,
  LocalDate? today,
}) => goalProgress(goal ?? _goal(), _activity(setups), today ?? _today);

void main() {
  group('the day a task was finished', () {
    test('is the day it was finished on, while it still is', () {
      final day = LocalDate(2027, 12, 31);
      final open = TrackingSetup(type: _book);
      final finished = open.finish(day);

      expect(open.finishedOn, isNull);
      expect(finished.finishedOn, day);
      expect(finished.reopen(day).finishedOn, isNull);
      expect(finished.reopen(LocalDate(2028, 3, 1)).finishedOn, isNull);
      expect(
        finished
            .reopen(LocalDate(2028, 3, 1))
            .finish(LocalDate(2028, 3, 2))
            .finishedOn,
        LocalDate(2028, 3, 2),
      );
    });
  });

  group('counting', () {
    test('two books show 2 of 12, whatever was logged or completed', () async {
      final goals = FakeGoals()..goals.add(_goal());
      final logs = FakeLogs()
        ..setups.addAll({
          'novel': _finished(LocalDate(2027, 1, 12)),
          'comic': _finished(_today),
          'essay': TrackingSetup(type: _book),
        })
        ..logs.addAll([
          for (var day = 1; day <= 12; day++)
            studyLog('$day', LocalDate(2027, 1, day), taskId: 'essay'),
          studyLog('a', LocalDate(2027, 1, 11), taskId: 'novel'),
          studyLog('b', LocalDate(2027, 1, 12), taskId: 'novel'),
        ]);
      final tasks = FakeCompletions()
        ..completed.add((taskId: TaskId('essay'), effectiveDate: _today));
      final load = LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => DateTime.utc(2027, 1, 20, 12),
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      );

      final progress = (await load.execute(GoalId('books'))).progress;

      expect(progress.current!.actual, 2);
      expect(progress.current!.remaining, 10);
      // Neither history nor completions are needed.
      expect(logs.logRequests, isEmpty);
      expect(tasks.requests, isEmpty);
    });

    test('a book finished on 31 December counts in that year', () {
      final progress = _progress({
        'novel': _finished(LocalDate(2027, 12, 31)),
      }, today: LocalDate(2028, 1, 1));

      expect(progress.history.single.actual, 1);
      expect(progress.current!.actual, 0);
    });

    test('a task finished on a Saturday counts in that week', () {
      final progress = _progress(
        {'novel': _finished(LocalDate(2027, 1, 23))},
        goal: _goal(cadence: GoalCadence.week, start: _sunday),
        today: LocalDate(2027, 1, 24),
      );

      expect(progress.history.single.actual, 1);
      expect(progress.current!.actual, 0);
    });

    test('reopening lowers the count, finishing again counts anew', () {
      final goal = _goal(cadence: GoalCadence.week, start: _sunday);
      final today = LocalDate(2027, 1, 26);
      final finished = _finished(_today);
      final reopened = finished.reopen(LocalDate(2027, 1, 25));

      double? actual(TrackingSetup setup, int week) {
        final progress = _progress({'novel': setup}, goal: goal, today: today);
        return [...progress.history, progress.current!][week].actual;
      }

      expect((actual(finished, 0), actual(finished, 1)), (1, 0));
      expect((actual(reopened, 0), actual(reopened, 1)), (0, 0));
      final again = reopened.finish(today);
      expect((actual(again, 0), actual(again, 1)), (0, 1));
    });

    test('only days inside the span and outside breaks count', () {
      final goal = _goal(
        cadence: GoalCadence.fixed,
        start: LocalDate(2027, 1, 10),
        end: LocalDate(2027, 1, 19),
        breaks: [
          GoalBreak(
            id: 'away',
            kind: GoalBreakKind.manual,
            from: LocalDate(2027, 1, 14),
            until: LocalDate(2027, 1, 15),
          ),
        ],
      );

      final progress = _progress({
        'novel': _finished(LocalDate(2027, 1, 9)),
        'comic': _finished(LocalDate(2027, 1, 14)),
        'essay': _finished(_today),
      }, goal: goal);

      expect(progress.current!.actual, 0);
      expect(progress.finished, isEmpty);
    });

    test('a goal over a type counts later books, not other types', () {
      final goal = _goal(type: _book.id);

      expect(_progress({'novel': _finished(_today)}, goal: goal).finished, {
        TaskId('novel'): _today,
      });
      final progress = _progress({
        'novel': _finished(_today),
        'sequel': _finished(_today),
        'course': _finished(_today, type: studyType()),
      }, goal: goal);
      expect(progress.current!.actual, 2);
    });

    test('a total counts a task of several goals once', () {
      final total = goalTotals(
        [_goal(), _goal(id: 'all', type: _book.id)],
        _activity({'novel': _finished(_today), 'comic': _finished(_today)}),
        _today,
      ).single;

      expect(total.actual, 2);
      expect(total.target, 24);
      expect(total.overlaps, isTrue);
    });

    test('the finished tasks are those of the current period', () {
      final progress = _progress({
        'novel': _finished(LocalDate(2027, 1, 12)),
        'comic': _finished(_today),
      }, goal: _goal(cadence: GoalCadence.week, start: _sunday));

      expect(progress.finished, {TaskId('comic'): _today});
    });
  });

  group('like other counts', () {
    test('is met, exceeded, and consistent', () {
      final progress = _progress(
        {
          'novel': _finished(LocalDate(2027, 1, 12)),
          'comic': _finished(_today),
          'essay': _finished(_today),
        },
        goal: _goal(
          cadence: GoalCadence.week,
          start: LocalDate(2027, 1, 10),
          target: 1,
        ),
      );

      expect(progress.history.single.result, GoalResult.met);
      expect(progress.current!.result, GoalResult.exceeded);
      expect(progress.consistency!.met, 1);
    });

    test('has pace and expected progress in whole tasks', () {
      final progress = _progress({'novel': _finished(_today)});

      // 19 of 365 days have passed: 0.62 of the 12 tasks.
      expect(progress.expected, 0);
      expect(progress.pacePerDay, 1);
      expect(progress.pacePerWeek, 1);
      final later = _progress({}, today: LocalDate(2027, 4, 1));
      expect(later.expected, 2);
      expect(later.variance, -2);
    });
  });

  group('the editor', () {
    test('offers it for any task, without a suggestion or a limit', () {
      final suggestions = goalSuggestions([
        (id: 'walk', setup: TrackingSetup(), metrics: const []),
      ]);

      expect(suggestions.measures, contains(GoalMeasureKind.finishedTasks));
      expect(
        suggestions.suggestions.map((s) => s.measure),
        isNot(contains(GoalMeasureKind.finishedTasks)),
      );
      expect(goalMeasureHasDirection(GoalMeasureKind.finishedTasks), isFalse);
    });

    test('saves at least, over chosen tasks and over a type', () async {
      for (final byType in [false, true]) {
        final goals = FakeGoals();
        final model = GoalEditorViewModel(
          goals,
          FakeLogs()
            ..taskTypes.add(_book)
            ..setups['novel'] = TrackingSetup(type: _book),
          clock: () => DateTime.utc(2027, 1, 20, 12),
          startOfDay: utcStartOfDay,
          newId: () => 'new',
        );
        addTearDown(model.dispose);
        await model.load();
        if (byType) {
          model.setByType(true);
          model.setSourceType(_book.id);
        } else {
          model.toggleTask(TaskId('novel'), true);
        }
        model.setMeasure(GoalMeasureKind.sessions);
        model.setDirection(GoalDirection.atMost);
        model.setMeasure(GoalMeasureKind.finishedTasks);
        model.setCadence(GoalCadence.year);
        model.setAmount('12');

        expect(model.draft.direction, GoalDirection.atLeast);
        expect(
          await model.save(suggestedTitle: 'Finish 12 tasks a year'),
          isTrue,
          reason: 'by type: $byType',
        );
        final saved = goals.goals.single;
        expect(saved.measure.kind, GoalMeasureKind.finishedTasks);
        expect(saved.measure.direction, GoalDirection.atLeast);
        expect(saved.sourceTypeId, byType ? _book.id : null);
      }
    });

    for (final (pt, many, one, explanation) in [
      (
        false,
        'Finish 12 tasks a year',
        'Finish 1 task a year',
        'A task counts once, when it is finished, not on each day it is completed.',
      ),
      (
        true,
        'Finalizar 12 tarefas por ano',
        'Finalizar 1 tarefa por ano',
        'Cada tarefa conta uma vez, ao ser finalizada, e não a cada dia em que é feita.',
      ),
    ]) {
      test('words it (pt=$pt)', () {
        final strings = ProgressStrings(
          pt,
          const DefaultMaterialLocalizations(),
        );
        const kind = GoalMeasureKind.finishedTasks;
        String quantity(String target) =>
            strings.goalQuantity(kind, null, target, GoalCadence.year);

        expect(quantity('12'), many);
        expect(quantity('1'), one);
        expect(strings.measureHelp(kind), explanation);
        expect(
          strings.measure(kind),
          pt ? 'Tarefas finalizadas' : 'Finished tasks',
        );
        expect(strings.total(kind, null), 'Total · ${strings.measure(kind)}');
        expect(
          strings.amount(kind, null, 2, 12),
          pt ? '2 de 12 tarefas finalizadas' : '2 of 12 finished tasks',
        );
        expect(
          strings.amount(kind, null, 1, null),
          pt ? '1 tarefa finalizada' : '1 finished task',
        );
      });
    }
  });
}
