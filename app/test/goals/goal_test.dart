import 'package:app/domain/models/goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/goal_title.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:flutter_test/flutter_test.dart';

// 2027-01-07 is a Thursday; its week starts on Sunday 2027-01-03.
final _thursday = LocalDate(2027, 1, 7);
final _sunday = LocalDate(2027, 1, 3);

Goal _goal({
  String title = 'English',
  String? description,
  GoalMeasure measure = const GoalMeasure(GoalMeasureKind.time),
  GoalCadence cadence = GoalCadence.week,
  LocalDate? startDate,
  LocalDate? endDate,
  GoalState state = GoalState.active,
  int revision = 0,
  List<GoalTaskLink>? tasks,
  List<GoalTarget>? targets,
  List<GoalBreak> breaks = const [],
}) => Goal(
  id: GoalId('goal'),
  title: title,
  description: description,
  measure: measure,
  cadence: cadence,
  startDate: startDate ?? _thursday,
  endDate: endDate,
  state: state,
  revision: revision,
  tasks: tasks ?? [GoalTaskLink(TaskId('task'))],
  targets: targets ?? [GoalTarget(_thursday, 9000)],
  breaks: breaks,
);

Matcher _rejects(String field, String code) => throwsA(
  isA<GoalValidationException>().having(
    (e) => e.fields,
    'fields',
    containsPair(field, code),
  ),
);

GoalBreak _pause(String id, {LocalDate? until}) =>
    GoalBreak(id: id, kind: GoalBreakKind.pause, from: _thursday, until: until);

void main() {
  group('identity and title', () {
    test('rejects an empty goal id', () {
      expect(() => GoalId(''), throwsArgumentError);
      expect(() => GoalId('a\u0000'), throwsArgumentError);
      expect(GoalId('a'), GoalId('a'));
    });

    test('trims the title', () {
      expect(_goal(title: '  English  ').title, GoalTitle('English'));
    });

    test('accepts a title of 200 characters', () {
      expect(_goal(title: 'é' * 200).title.value, 'é' * 200);
    });

    test('rejects a blank title', () {
      expect(() => _goal(title: '   '), _rejects('title', 'invalid'));
    });

    test('rejects a title above 200 characters', () {
      expect(() => _goal(title: 'a' * 201), _rejects('title', 'invalid'));
    });

    test('accepts a description of 10,000 characters', () {
      expect(_goal(description: 'a' * 10000).description, 'a' * 10000);
    });

    test('rejects a description above 10,000 characters', () {
      expect(
        () => _goal(description: 'a' * 10001),
        _rejects('description', 'invalid'),
      );
    });

    test('rejects a negative revision', () {
      expect(() => _goal(revision: -1), _rejects('revision', 'invalid'));
    });
  });

  group('measure', () {
    GoalTaskLink metricLink([String? metricId = 'pages']) =>
        GoalTaskLink(TaskId('task'), metricId: metricId);
    Goal metricGoal({String? unit = 'pages', String? metricId = 'pages'}) =>
        _goal(
          measure: GoalMeasure(GoalMeasureKind.metric, unit: unit),
          tasks: [metricLink(metricId)],
          targets: [GoalTarget(_thursday, 12.5)],
        );

    test('accepts a metric goal with a unit and a metric per task', () {
      final goal = metricGoal();
      expect(goal.measure.unit, 'pages');
      expect(goal.tasks.single.metricId, 'pages');
    });

    test('accepts the empty unit text of a metric without a unit', () {
      expect(metricGoal(unit: '').measure.unit, '');
    });

    test('rejects a metric goal without a unit', () {
      expect(() => metricGoal(unit: null), _rejects('unit', 'required'));
    });

    test('rejects a unit above 32 characters', () {
      expect(() => metricGoal(unit: 'u' * 33), _rejects('unit', 'invalid'));
    });

    test('rejects a unit on another measure', () {
      expect(
        () => _goal(
          measure: const GoalMeasure(GoalMeasureKind.time, unit: 'pages'),
        ),
        _rejects('unit', 'notAllowed'),
      );
    });

    test('rejects a metric goal task without a metric', () {
      expect(
        () => metricGoal(metricId: null),
        _rejects('tasks.0.metric', 'required'),
      );
      expect(
        () => metricGoal(metricId: ' '),
        _rejects('tasks.0.metric', 'required'),
      );
    });

    test('rejects a metric on a task of another measure', () {
      expect(
        () => _goal(tasks: [metricLink()]),
        _rejects('tasks.0.metric', 'notAllowed'),
      );
    });
  });

  group('linked tasks', () {
    // Saving requires a task; a stored goal may have lost all of its tasks.
    test('accepts a goal that has no linked tasks', () {
      expect(_goal(tasks: []).tasks, isEmpty);
    });

    test('accepts a metric goal that has no linked tasks', () {
      final goal = _goal(
        measure: const GoalMeasure(GoalMeasureKind.metric, unit: ''),
        tasks: [],
      );
      expect(goal.tasks, isEmpty);
    });

    test('rejects a task linked twice', () {
      expect(
        () => _goal(
          tasks: [GoalTaskLink(TaskId('a')), GoalTaskLink(TaskId('a'))],
        ),
        _rejects('tasks', 'duplicate'),
      );
    });
  });

  group('cadence and dates', () {
    Goal fixed({LocalDate? endDate}) =>
        _goal(cadence: GoalCadence.fixed, endDate: endDate);

    test('accepts a fixed goal without an end date', () {
      expect(fixed().endDate, isNull);
    });

    test('accepts a fixed goal ending after its start', () {
      final end = _thursday.addDays(1);
      expect(fixed(endDate: end).endDate, end);
    });

    test('rejects a fixed goal ending on its start date', () {
      expect(
        () => fixed(endDate: _thursday),
        _rejects('endDate', 'notAfterStart'),
      );
    });

    test('rejects a fixed goal ending before its start date', () {
      expect(
        () => fixed(endDate: _thursday.addDays(-1)),
        _rejects('endDate', 'notAfterStart'),
      );
    });

    test('rejects an end date on a recurring goal', () {
      expect(
        () => _goal(endDate: _thursday.addDays(30)),
        _rejects('endDate', 'notAllowed'),
      );
    });
  });

  group('targets', () {
    test('rejects a goal without a target', () {
      expect(() => _goal(targets: []), _rejects('targets', 'required'));
    });

    for (final value in [0.0, -1.0, double.infinity, double.nan]) {
      test('rejects the target $value', () {
        expect(
          () => _goal(targets: [GoalTarget(_thursday, value)]),
          _rejects('targets.0', 'invalid'),
        );
      });
    }

    for (final kind in [
      GoalMeasureKind.sessions,
      GoalMeasureKind.activeDays,
      GoalMeasureKind.occurrences,
    ]) {
      test('rejects a fractional ${kind.name} target', () {
        expect(
          () => _goal(
            measure: GoalMeasure(kind),
            targets: [GoalTarget(_thursday, 1.5)],
          ),
          _rejects('targets.0', 'notWhole'),
        );
      });
    }

    for (final (cadence, start) in [
      (GoalCadence.week, _sunday),
      (GoalCadence.month, LocalDate(2027, 1, 1)),
      (GoalCadence.quarter, LocalDate(2027, 1, 1)),
      (GoalCadence.year, LocalDate(2027, 1, 1)),
      (GoalCadence.fixed, _thursday),
    ]) {
      test('applies a ${cadence.name} target from its period start', () {
        final goal = _goal(cadence: cadence);
        expect(goal.targets.single.effectiveFrom, start);
      });
    }

    test('orders revisions by effective date', () {
      final goal = _goal(
        targets: [
          GoalTarget(_thursday.addDays(7), 200),
          GoalTarget(_thursday, 100),
        ],
      );
      expect(goal.targets.map((t) => t.target), [100, 200]);
    });

    test('rejects two targets for the same period', () {
      expect(
        () => _goal(
          targets: [GoalTarget(_sunday, 100), GoalTarget(_thursday, 200)],
        ),
        _rejects('targets', 'duplicate'),
      );
    });

    test('a revision applies from the start of the changed period', () {
      final original = _goal();
      final revised = original.reviseTarget(10800, LocalDate(2027, 1, 20));
      expect(revised.targets.map((t) => (t.effectiveFrom, t.target)), [
        (_sunday, 9000),
        (LocalDate(2027, 1, 17), 10800),
      ]);
      expect(original.targets, hasLength(1));
    });

    test('a second change in one period replaces its revision', () {
      final revised = _goal().reviseTarget(10800, _thursday.addDays(1));
      expect(revised.targets.single.effectiveFrom, _sunday);
      expect(revised.targets.single.target, 10800);
    });

    test('a change before the start date applies to the first period', () {
      final revised = _goal().reviseTarget(10800, LocalDate(2026, 12, 1));
      expect(revised.targets.single.effectiveFrom, _sunday);
      expect(revised.targets.single.target, 10800);
    });

    test('a fixed goal keeps one target from its start date', () {
      final revised = _goal(cadence: GoalCadence.fixed)
          .reviseTarget(10800, _thursday.addDays(90));
      expect(revised.targets.single.effectiveFrom, _thursday);
      expect(revised.targets.single.target, 10800);
    });

    test('a revision keeps every other part of the goal', () {
      final original = _goal(
        description: 'Practice',
        state: GoalState.paused,
        revision: 3,
        breaks: [_pause('p')],
      );
      final revised = original.reviseTarget(10800, _thursday);
      expect(revised.id, original.id);
      expect(revised.title, original.title);
      expect(revised.description, 'Practice');
      expect(revised.measure, original.measure);
      expect(revised.cadence, original.cadence);
      expect(revised.startDate, original.startDate);
      expect(revised.state, GoalState.paused);
      expect(revised.revision, 3);
      expect(revised.tasks, original.tasks);
      expect(revised.breaks, original.breaks);
    });

    test('rejects a revision with an invalid target', () {
      expect(
        () => _goal().reviseTarget(0, _thursday.addDays(7)),
        _rejects('targets.1', 'invalid'),
      );
    });
  });

  group('breaks', () {
    GoalBreak manual(String id, {LocalDate? until}) => GoalBreak(
      id: id,
      kind: GoalBreakKind.manual,
      from: _thursday,
      until: until,
    );

    test('accepts a one-day break and an open pause', () {
      final goal = _goal(
        breaks: [
          manual('b', until: _thursday),
          _pause('p'),
        ],
      );
      expect(goal.breaks, hasLength(2));
    });

    test('rejects a break without an end date', () {
      expect(
        () => _goal(breaks: [manual('b')]),
        _rejects('breaks.0', 'endRequired'),
      );
    });

    test('rejects a break ending before it starts', () {
      expect(
        () => _goal(breaks: [manual('b', until: _sunday)]),
        _rejects('breaks.0', 'endBeforeStart'),
      );
    });

    test('rejects a blank break id', () {
      expect(
        () => _goal(breaks: [manual('', until: _thursday)]),
        _rejects('breaks.0', 'invalid'),
      );
    });

    test('rejects a repeated break id', () {
      expect(
        () => _goal(
          breaks: [
            manual('b', until: _thursday),
            manual('b', until: _thursday),
          ],
        ),
        _rejects('breaks', 'duplicate'),
      );
    });

    test('rejects a second open pause', () {
      expect(
        () => _goal(breaks: [_pause('p'), _pause('q')]),
        _rejects('breaks', 'multipleOpenPauses'),
      );
    });

    test('accepts closed pauses beside an open one', () {
      final goal = _goal(
        breaks: [
          _pause('p', until: _thursday),
          _pause('q'),
        ],
      );
      expect(goal.breaks, hasLength(2));
    });
  });

  group('validation result', () {
    test('reports every invalid field together', () {
      expect(
        () => _goal(
          title: '',
          tasks: [GoalTaskLink(TaskId('a')), GoalTaskLink(TaskId('a'))],
          targets: [],
        ),
        throwsA(
          isA<GoalValidationException>().having((e) => e.fields, 'fields', {
            'title': 'invalid',
            'tasks': 'duplicate',
            'targets': 'required',
          }),
        ),
      );
    });

    test('a valid goal cannot be changed through its collections', () {
      final tasks = [GoalTaskLink(TaskId('task'))];
      final targets = [GoalTarget(_thursday, 9000)];
      final breaks = [_pause('p')];
      final goal = _goal(tasks: tasks, targets: targets, breaks: breaks);
      tasks.clear();
      targets.clear();
      breaks.clear();
      expect(goal.tasks, hasLength(1));
      expect(goal.targets, hasLength(1));
      expect(goal.breaks, hasLength(1));
      expect(() => goal.tasks.clear(), throwsUnsupportedError);
      expect(() => goal.targets.clear(), throwsUnsupportedError);
      expect(() => goal.breaks.clear(), throwsUnsupportedError);
    });
  });
}
