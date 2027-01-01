import 'package:app/domain/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);
final _today = LocalDate(2027, 1, 20);
final _study = TaskId('study');

TrackingSetup _pagesIn(String unit) => TrackingSetup(
  type: TaskType(
    id: 'custom-$unit',
    name: 'Reading',
    icon: 'book',
    fields: [
      TrackingField(
        id: 'pages-$unit',
        label: 'Pages',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: unit,
      ),
    ],
  ),
);

late FakeGoals _goals;
late FakeLogs _logs;
var _ids = 0;

Future<GoalEditorViewModel> _open([String? id]) async {
  final model = GoalEditorViewModel(
    _goals,
    _logs,
    goalId: id == null ? null : GoalId(id),
    newId: () => 'new-${++_ids}',
    clock: () => _now,
    startOfDay: utcStartOfDay,
  );
  addTearDown(model.dispose);
  await model.load();
  return model;
}

/// A new weekly time goal ready to be saved.
Future<GoalEditorViewModel> _filled() async {
  final model = await _open();
  model
    ..setTitle('English')
    ..setHours('2')
    ..setMinutes('30')
    ..toggleTask(_study, true);
  return model;
}

GoalTaskOption _option(GoalEditorViewModel model, String id) =>
    model.options.singleWhere((o) => o.id == TaskId(id));

List<(String, double)> _targets(Goal goal) => [
  for (final t in goal.targets) ('${t.effectiveFrom}', t.target),
];

void main() {
  setUp(() {
    _ids = 0;
    _goals = FakeGoals();
    _logs = FakeLogs()
      ..setups.addAll({
        'study': TrackingSetup(type: studyType()),
        'walk': TrackingSetup(),
      });
  });

  test(
    'adding a task keeps both tasks and clears an incompatible measure',
    () async {
      final model = await _open();
      model.toggleTask(_study, true);
      model.toggleTask(TaskId('walk'), true);
      expect(model.draft.links.keys, containsAll([_study, TaskId('walk')]));
      expect(model.measureCleared, isTrue);
      expect(model.suggestions.measures, isNot(contains(GoalMeasureKind.time)));
      model.setMeasure(GoalMeasureKind.activeDays);
      expect(model.measureCleared, isFalse);
      expect(model.draft.links.length, 2);
    },
  );

  test('a suggestion fills its choices and leaves the target', () async {
    _logs.setups['book'] = TrackingSetup(type: builtinTaskTypes()[1]);
    final model = await _open();
    model.toggleTask(TaskId('book'), true);
    model.setHours('3');
    final suggestion = model.suggestions.suggestions.first;
    model.chooseSuggestion(suggestion);
    expect(model.draft.measure, GoalMeasureKind.metric);
    expect(model.draft.unit, 'pages');
    expect(model.draft.cadence, GoalCadence.week);
    expect(model.draft.links[TaskId('book')], 'currentPage');
    // Hours typed for another measure are not the target of pages.
    expect(model.draft.hours, '');
    model.setAmount('200');
    model.chooseSuggestion(suggestion);
    expect(model.draft.amount, '200');
    model.setMeasure(GoalMeasureKind.activeDays);
    expect(model.draft.measure, GoalMeasureKind.activeDays);
    expect(model.draft.links.keys, contains(TaskId('book')));
  });

  test('the measure returns when the incompatible task is removed', () async {
    final model = await _open();
    model
      ..toggleTask(_study, true)
      ..setHours('2')
      ..toggleTask(TaskId('walk'), true);
    expect(model.measureCleared, isTrue);
    expect(model.errors['measure'], 'required');
    expect(
      [for (final m in model.unsharedMeasures) m.measure],
      [GoalMeasureKind.time, GoalMeasureKind.metric],
    );
    expect(
      model.unsharedMeasures.first.tasks.single.refusal,
      GoalTaskRefusal.needsDuration,
    );
    // Only the task without numbers is to blame, not the other's units.
    expect(
      model.unsharedMeasures.last.tasks.single.refusal,
      GoalTaskRefusal.noMetric,
    );

    model.toggleTask(TaskId('walk'), false);

    expect(model.measureCleared, isFalse);
    expect(model.draft.measure, GoalMeasureKind.time);
    expect(model.draft.hours, '2');
    expect(model.unsharedMeasures, isEmpty);
  });

  test('a unit only some tasks record is cleared, not replaced', () async {
    TrackingField number(String unit) => TrackingField(
      id: unit,
      label: unit,
      kind: FieldKind.number,
      scope: FieldScope.log,
      unit: unit,
    );
    TrackingSetup records(String id, List<String> units) => TrackingSetup(
      type: TaskType(
        id: id,
        name: id,
        icon: 'task',
        fields: [for (final unit in units) number(unit)],
      ),
    );
    _logs.setups.addAll({
      'run': records('run', ['km', 'laps']),
      'swim': records('swim', ['laps']),
    });
    final model = await _open();
    model
      ..toggleTask(TaskId('run'), true)
      ..setMeasure(GoalMeasureKind.metric)
      ..setUnit('km')
      ..toggleTask(TaskId('swim'), true);

    expect(model.measureCleared, isFalse);
    expect(model.unitCleared, isTrue);
    expect(model.draft.unit, 'km');
    expect(model.units, ['laps']);
    expect(await model.save(suggestedTitle: 'x'), isFalse);
    expect(model.errors['unit'], 'required');

    model.setUnit('laps');

    expect(model.unitCleared, isFalse);
    expect(model.draft.links, {TaskId('run'): 'laps', TaskId('swim'): 'laps'});
  });

  test('a suggested title is stored but not kept in the draft', () async {
    final model = await _open();
    model
      ..toggleTask(_study, true)
      ..setHours('1');
    _goals.saveFailure = const GoalFailure('storageUnavailable');
    expect(await model.save(suggestedTitle: '1 h a week'), isFalse);
    expect(model.draft.title, '');
    _goals.saveFailure = null;

    model.setHours('2');
    expect(await model.save(suggestedTitle: '2 h a week'), isTrue);

    expect(_goals.saves.single.$1.title.value, '2 h a week');
  });

  test('editing a type goal preserves its source and direction', () async {
    _goals.goals.add(
      Goal(
        id: GoalId('type'),
        title: 'Type goal',
        measure: const GoalMeasure(
          GoalMeasureKind.metric,
          unit: 'pages',
          direction: GoalDirection.atMost,
        ),
        cadence: GoalCadence.week,
        startDate: _today,
        sourceTypeId: 'book',
        sourceFieldId: 'pages',
        tasks: [],
        targets: [GoalTarget(_today, 10)],
      ),
    );
    final model = await _open('type');
    model.setTitle('Edited');
    expect(await model.save(), isTrue);
    final saved = _goals.saves.single.$1;
    expect(saved.sourceTypeId, 'book');
    expect(saved.sourceFieldId, 'pages');
    expect(saved.measure.direction, GoalDirection.atMost);
  });

  test('editing a level keeps its reading, direction and metric', () async {
    _goals.goals.add(
      Goal(
        id: GoalId('level'),
        title: 'Level',
        measure: const GoalMeasure(
          GoalMeasureKind.level,
          unit: 'kg',
          reading: GoalReading.best,
          direction: GoalDirection.atMost,
        ),
        cadence: GoalCadence.week,
        startDate: _today,
        tasks: [GoalTaskLink(_study, metricId: 'weight')],
        targets: [GoalTarget(_today, 10)],
      ),
    );
    final model = await _open('level');
    model.setTitle('Edited');
    expect(await model.save(), isTrue);
    final saved = _goals.saves.single.$1;
    expect(saved.measure.reading, GoalReading.best);
    expect(saved.measure.direction, GoalDirection.atMost);
    expect(saved.measure.unit, 'kg');
    expect(saved.tasks.single.metricId, 'weight');
  });

  group('creating', () {
    test(
      'a completion rate target accepts decimals from one to one hundred',
      () async {
        final model = await _filled();
        model.setMeasure(GoalMeasureKind.completionRate);
        for (final value in ['0.9', '101']) {
          model.setAmount(value);
          expect(model.errors['target'], 'rateRange');
          expect(await model.save(), isFalse);
        }
        for (final value in ['0', '-1']) {
          model.setAmount(value);
          expect(model.errors['target'], isNotNull);
        }
        for (final value in ['1', '100']) {
          model.setAmount(value);
          expect(model.errors, isEmpty);
        }
        model.setAmount('80,5');
        expect(model.errors, isEmpty);
        expect(await model.save(), isTrue);
        expect(
          _goals.saves.single.$1.measure.kind,
          GoalMeasureKind.completionRate,
        );
        expect(_goals.saves.single.$1.targets.single.target, 80.5);
      },
    );
    test(
      'new linked task stays selected on retry and excludes unchecked drafts',
      () async {
        final model = await _filled();
        TaskDraft draft(String id) =>
            TaskDraft.newTask(date: _today, newId: () => id).copyWith(
              title: id,
              tracking: TrackingSetup(type: studyType()),
            );
        model.stageTask(draft('first'));
        model.stageTask(draft('second'));
        model.toggleTask(TaskId('first'), false);
        expect(_option(model, 'second').selected, isTrue);
        expect(_goals.saves, isEmpty);
        _goals.saveFailure = const GoalFailure('storageUnavailable');
        expect(await model.save(), isFalse);
        _goals.saveFailure = null;
        expect(await model.save(), isTrue);
        expect(_goals.created.single.title, 'second');
        expect(
          _goals.saves.single.$1.tasks.map((t) => t.taskId.value),
          containsAll(['study', 'second']),
        );
      },
    );
    test('saves a weekly time goal starting today', () async {
      final model = await _filled();
      model.setDescription('Practice');

      expect(await model.save(), isTrue);

      final (goal, expected) = _goals.saves.single;
      expect(expected, isNull);
      expect(goal.title.value, 'English');
      expect(goal.description, 'Practice');
      expect(goal.cadence, GoalCadence.week);
      expect(goal.startDate, _today);
      expect(goal.state, GoalState.active);
      expect(goal.tasks.single.taskId, _study);
      expect(_targets(goal), [('2027-01-17', 9000.0)]);
    });

    test(
      'keeps the draft and saves nothing while fields are invalid',
      () async {
        final model = await _open();
        model.setDescription('Kept');

        expect(await model.save(), isFalse);

        expect(model.errors, {
          'title': 'invalid',
          'tasks': 'required',
          'target': 'required',
        });
        expect(model.showErrors, isTrue);
        expect(model.draft.description, 'Kept');
        expect(_goals.saves, isEmpty);
      },
    );

    test('rejects targets that are not positive or not whole', () async {
      final model = await _filled();
      model
        ..setHours('0')
        ..setMinutes('0');
      expect(model.errors['target'], 'invalid');
      model.setMinutes('1.5');
      expect(model.errors['target'], 'invalid');

      model
        ..setMeasure(GoalMeasureKind.sessions)
        ..setAmount('1.5');
      expect(model.errors['target'], 'notWhole');
      model.setAmount('3');
      expect(model.errors, isEmpty);
    });

    test('offers an end date to fixed goals only', () async {
      final model = await _filled();
      model
        ..setCadence(GoalCadence.fixed)
        ..setEndDate(_today);
      expect(model.errors['endDate'], 'notAfterStart');

      model.setCadence(GoalCadence.month);

      expect(model.errors, isEmpty);
      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.endDate, isNull);
    });
  });

  group('compatible tasks', () {
    test(
      'a staged task with readings stays selected and clears the measure',
      () async {
        _logs.setups['weight'] = readingSetup();
        final model = await _open();
        model.setMeasure(GoalMeasureKind.metric);
        expect(model.units, isNot(contains('kg')));
        model.setUnit('kg');
        expect(_option(model, 'weight').refusal, GoalTaskRefusal.onlyReadings);
        final draft = TaskDraft.newTask(
          date: _today,
          newId: () => 'new-weight',
        ).copyWith(title: 'Weight', tracking: readingSetup());
        model.stageTask(draft);
        expect(
          _option(model, 'new-weight').refusal,
          GoalTaskRefusal.onlyReadings,
        );
        expect(_option(model, 'new-weight').selected, isTrue);
        expect(model.measureCleared, isTrue);
      },
    );

    test('a saved reading can be toggled and saved unchanged', () async {
      _logs.setups['study'] = readingSetup();
      _goals.goals.add(readingGoal());
      final model = await _open('reading');
      expect(_option(model, 'study').addsReadings, isTrue);
      expect(_option(model, 'study').metricRetired, isFalse);
      expect(_option(model, 'study').metrics.single.label, 'Weight');
      model.toggleTask(_study, false);
      model.toggleTask(_study, true);
      expect(model.draft.links[_study], 'weight');
      model
        ..setTitle('New title')
        ..setAmount('79')
        ..addBreak();
      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.tasks.single.metricId, 'weight');
    });

    test(
      'a saved exercise weight is retired after its logs are removed',
      () async {
        final gym = builtinTaskTypes().singleWhere((t) => t.name == 'Gym');
        _logs.setups['study'] = TrackingSetup(type: gym);
        _goals.goals.add(
          readingGoal().copyWith(
            tasks: [GoalTaskLink(_study, metricId: 'sets:Squat:kg:weight')],
          ),
        );
        final model = await _open('reading');
        expect(_option(model, 'study').addsReadings, isFalse);
        expect(_option(model, 'study').metricRetired, isTrue);
        expect(_option(model, 'study').metrics, isEmpty);
        expect(await model.save(), isTrue);
      },
    );

    test(
      'a first task without Duration clears a chosen time measure',
      () async {
        final model = await _open();

        expect(_option(model, 'walk').refusal, GoalTaskRefusal.needsDuration);
        expect(_option(model, 'walk').enabled, isTrue);
        model
          ..setMeasure(GoalMeasureKind.time)
          ..toggleTask(TaskId('walk'), true);
        expect(_option(model, 'walk').selected, isTrue);
        expect(model.measureCleared, isTrue);
      },
    );

    test('a first task keeps a target typed before it', () async {
      final model = await _open();
      model
        ..setHours('2')
        ..toggleTask(TaskId('walk'), true);

      expect(model.measureCleared, isTrue);
      expect(model.draft.hours, '2');
    });

    test('a first task replaces a measure nobody chose', () async {
      final model = await _open();
      model
        ..setCadence(GoalCadence.month)
        ..toggleTask(TaskId('walk'), true);

      expect(model.measureCleared, isFalse);
      expect(model.draft.measure, GoalMeasureKind.occurrences);
      expect(model.draft.cadence, GoalCadence.month);
    });

    test('a measure change keeps tasks that cannot provide it', () async {
      final model = await _open();
      model
        ..setMeasure(GoalMeasureKind.sessions)
        ..toggleTask(TaskId('walk'), true)
        ..toggleTask(_study, true)
        ..setMeasure(GoalMeasureKind.time);

      expect(model.draft.links.keys, containsAll([TaskId('walk'), _study]));
      expect(model.errors['tasks'], 'incompatible');
    });

    test(
      'a pages goal refuses a task measured in páginas (AC-GOL-018)',
      () async {
        _logs.setups.addAll({
          'en': _pagesIn('pages'),
          'pt': _pagesIn('páginas'),
        });
        final model = await _open();
        model.setMeasure(GoalMeasureKind.metric);
        // Duration is a numeric field too, recorded in seconds.
        expect(model.units, ['pages', 'páginas', 'seconds']);
        expect(_option(model, 'en').needsUnit, isTrue);
        expect(_option(model, 'en').enabled, isTrue);

        model.setUnit('pages');

        expect(_option(model, 'pt').refusal, GoalTaskRefusal.unitMismatch);
        expect(_option(model, 'pt').otherUnits, ['páginas']);
        expect(_option(model, 'walk').refusal, GoalTaskRefusal.noMetric);
        model
          ..toggleTask(TaskId('en'), true)
          ..setTitle('Pages')
          ..setAmount('12,5');
        expect(await model.save(), isTrue);
        final goal = _goals.saves.single.$1;
        expect(goal.measure.unit, 'pages');
        expect(goal.tasks.single.metricId, 'pages-pages');
        expect(goal.targets.single.target, 12.5);
      },
    );

    test('metrics without unit text can be chosen', () async {
      _logs.setups['plain'] = _pagesIn('');
      final model = await _open();
      model
        ..setMeasure(GoalMeasureKind.metric)
        ..setUnit('')
        ..toggleTask(TaskId('plain'), true)
        ..setTitle('Count')
        ..setAmount('4');

      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.measure.unit, '');
    });

    test('a unit change keeps tasks without a metric in it', () async {
      _logs.setups.addAll({'en': _pagesIn('pages'), 'pt': _pagesIn('páginas')});
      final model = await _open();
      model
        ..setMeasure(GoalMeasureKind.metric)
        ..setUnit('pages')
        ..toggleTask(TaskId('en'), true)
        ..setUnit('páginas');

      expect(model.draft.links.keys, contains(TaskId('en')));
      expect(model.errors['tasks'], 'incompatible');
    });

    group('units of task types (AC-GOL-027)', () {
      setUp(() {
        _logs.setups.clear();
        _logs.taskTypes.addAll(builtinTaskTypes());
      });

      test('are offered before any task exists', () async {
        _logs.taskTypes.add(_pagesIn('km').type);
        final model = await _open();
        model.setMeasure(GoalMeasureKind.metric);

        expect(model.units, ['', 'km', 'pages', 'seconds']);
      });

      test('are not offered by hidden types', () async {
        _logs.taskTypes
          ..removeWhere((t) => t.id == builtinBookTypeId)
          ..add(
            builtinTaskTypes()
                .singleWhere((t) => t.id == builtinBookTypeId)
                .copyWith(hidden: true),
          );
        final model = await _open();
        model.setMeasure(GoalMeasureKind.metric);

        expect(model.units, isNot(contains('pages')));
      });

      test('leave out types whose values only exist once logged', () async {
        final model = await _open();
        model.setMeasure(GoalMeasureKind.metric);

        expect(model.units, isNot(contains('kg')));
        model.setUnit('');
        expect(model.typesToCreate.map((t) => t.name), [
          'Book',
          'Comic',
          'Watching series',
        ]);
      });

      test('name their types while the tasks use other units', () async {
        _logs.setups['study'] = TrackingSetup(type: studyType());
        final model = await _open();
        model
          ..setMeasure(GoalMeasureKind.metric)
          ..setUnit('pages');

        expect(_option(model, 'study').refusal, GoalTaskRefusal.unitMismatch);
        expect(model.typesToCreate.map((t) => t.name), ['Book']);
      });

      test('name their types until a task provides the unit', () async {
        final model = await _open();
        expect(model.typesToCreate, isEmpty);
        model.setMeasure(GoalMeasureKind.metric);
        expect(model.typesToCreate, isEmpty);

        model.setUnit('pages');
        expect(model.typesToCreate.map((t) => t.name), ['Book']);

        _logs.setups['book'] = TrackingSetup(
          type: builtinTaskTypes().singleWhere(
            (t) => t.id == builtinBookTypeId,
          ),
          values: const {'totalPages': 100},
        );
        await model.reload();
        expect(model.draft.unit, 'pages');
        expect(_option(model, 'book').enabled, isTrue);
        expect(model.typesToCreate, isEmpty);
      });
    });

    test('saving checks the tasks as they are then', () async {
      final model = await _filled();
      _logs.setups['study'] = TrackingSetup();

      expect(await model.save(), isFalse);

      expect(model.errors['tasks'], 'incompatible');
      expect(_goals.saves, isEmpty);
    });
  });

  group('editing', () {
    setUp(() {
      _goals.goals.add(
        testGoal('g').copyWith(
          breaks: [
            GoalBreak(
              id: 'pause',
              kind: GoalBreakKind.pause,
              from: LocalDate(2027, 1, 18),
            ),
          ],
          state: GoalState.paused,
        ),
      );
    });

    test('saving keeps targets, state, and pauses it did not change', () async {
      final model = await _open('g');
      expect(model.draft.hours, '10');
      expect(model.draft.minutes, '0');
      expect(model.draft.breaks, isEmpty);
      model.setTitle('Renamed');

      expect(await model.save(), isTrue);

      final (goal, expected) = _goals.saves.single;
      expect(expected, 0);
      expect(goal.state, GoalState.paused);
      expect(goal.breaks.single.id, 'pause');
      expect(goal.breaks.single.until, isNull);
      expect(_targets(goal), [('2027-01-03', 36000.0)]);
    });

    test('a changed target applies from the current period', () async {
      final model = await _open('g');
      model.setHours('12');

      expect(await model.save(), isTrue);

      expect(_targets(_goals.saves.single.$1), [
        ('2027-01-03', 36000.0),
        ('2027-01-17', 43200.0),
      ]);
    });

    test('an earlier start moves the first target back with it', () async {
      final model = await _open('g');
      model.setStartDate(LocalDate(2026, 12, 15));

      expect(await model.save(), isTrue);

      expect(_targets(_goals.saves.single.$1), [('2026-12-13', 36000.0)]);
    });

    test('a longer cadence keeps the latest target of each period', () async {
      _goals.goals[0] = _goals.goals.single.reviseTarget(7200, _today);
      final model = await _open('g');
      expect(model.draft.hours, '2');
      model.setCadence(GoalCadence.month);

      expect(model.errors, isEmpty);
      expect(await model.save(), isTrue);
      expect(_targets(_goals.saves.single.$1), [('2027-01-01', 7200.0)]);
    });

    test('keeps the measure of a stored goal', () async {
      final model = await _open('g');

      model.setMeasure(GoalMeasureKind.sessions);

      expect(model.draft.measure, GoalMeasureKind.time);
    });

    test('keeps a link whose task no longer records the measure', () async {
      _logs.setups['study'] = TrackingSetup();
      final model = await _open('g');
      final option = _option(model, 'study');
      expect(option.selected, isTrue);
      expect(option.enabled, isTrue);
      expect(option.retained, isTrue);
      expect(option.refusal, GoalTaskRefusal.needsDuration);
      model.setTitle('Still linked');

      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.tasks.single.taskId, _study);
    });

    test('keeps a chosen metric that is no longer recorded', () async {
      _goals.goals.add(
        testGoal(
          'm',
          kind: GoalMeasureKind.metric,
          metric: 'retired',
          target: 5,
        ),
      );
      final model = await _open('m');
      expect(_option(model, 'study').metricId, 'retired');
      expect(_option(model, 'study').metricRetired, isTrue);
      model.setTitle('Pages');

      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.tasks.single.metricId, 'retired');
    });

    test('a goal without tasks needs one to be saved', () async {
      _goals.goals.add(testGoal('lost', tasks: []));
      final model = await _open('lost');

      expect(await model.save(), isFalse);

      expect(model.errors, {'tasks': 'required'});
    });

    test('adds, edits, and removes breaks, also past ones', () async {
      final model = await _open('g');
      model.addBreak();
      final added = model.draft.breaks.single;
      expect((added.from, added.until), (_today, _today));
      model.editBreak(added.id, from: LocalDate(2027, 1, 21));
      // A start after the end takes the end with it.
      expect(model.draft.breaks.single.until, LocalDate(2027, 1, 21));
      model.editBreak(added.id, until: LocalDate(2027, 1, 5));
      expect(model.errors, {'breaks.${added.id}': 'endBeforeStart'});
      model.editBreak(added.id, from: LocalDate(2027, 1, 4));
      model.editBreak(added.id, until: LocalDate(2027, 1, 5));

      expect(await model.save(), isTrue);

      final saved = _goals.saves.single.$1.breaks;
      expect([for (final b in saved) b.id], ['pause', added.id]);
      final again = await _open('g');
      again.removeBreak(added.id);
      expect(await again.save(), isTrue);
      expect(_goals.saves.last.$1.breaks.single.id, 'pause');
    });

    test('does not change the target of a fixed goal that has ended', () async {
      _goals.goals.add(
        testGoal(
          'done',
          cadence: GoalCadence.fixed,
          end: LocalDate(2027, 1, 10),
        ),
      );
      final model = await _open('done');
      model.setHours('1');

      expect(await model.save(), isFalse);
      expect(model.errors, {'target': 'closed'});

      model.setEndDate(LocalDate(2027, 2, 1));
      expect(await model.save(), isTrue);
      expect(_targets(_goals.saves.single.$1), [('2027-01-04', 3600.0)]);
    });

    test('cannot change an archived goal', () async {
      _goals.goals.add(testGoal('old', state: GoalState.archived));
      final model = await _open('old');

      expect(model.canEdit, isFalse);
      expect(await model.save(), isFalse);
      expect(_goals.saves, isEmpty);
    });
  });

  group('failures', () {
    test('a stale save keeps the draft until reloaded', () async {
      _goals.goals.add(testGoal('g'));
      final model = await _open('g');
      model.setTitle('Mine');
      _goals.goals[0] = revised(_goals.goals.single, 1, title: 'Theirs');

      expect(await model.save(), isFalse);

      expect(model.failure, 'conflict');
      expect(model.draft.title, 'Mine');
      model.setTitle('Mine again');
      expect(model.failure, 'conflict');

      await model.reload();

      expect(model.failure, isNull);
      expect(model.draft.title, 'Theirs');
      expect(model.dirty, isFalse);
      model.setTitle('Merged');
      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$2, 1);
    });

    test('a failed save can be retried without a second goal', () async {
      final model = await _filled();
      _goals.saveFailure = const GoalFailure('storageUnavailable');

      expect(await model.save(), isFalse);
      expect(model.failure, 'storageUnavailable');
      expect(model.draft.title, 'English');

      _goals.saveFailure = null;
      expect(await model.save(), isTrue);
      expect(_goals.goals.single.id, GoalId('new-1'));
    });

    test('reloading a new goal keeps the draft and drops lost tasks', () async {
      final model = await _filled();
      _logs.setups.remove('study');
      _goals.saveFailure = const GoalFailure('validation', {
        'tasks.0': 'notFound',
      });

      await model.reload();

      expect(model.draft.title, 'English');
      expect(model.draft.links, isEmpty);
    });

    test('reports a goal that cannot be loaded and loads it later', () async {
      _goals.goals.add(testGoal('g'));
      _logs.failure = const TrackingFailure('storageUnavailable');
      final model = await _open('g');
      expect(model.loadFailure, 'storageUnavailable');
      expect(await model.save(), isFalse);

      _logs.failure = null;
      await model.load();

      expect(model.loadFailure, isNull);
      expect(model.draft.title, 'g');
    });

    test('reports a deleted goal', () async {
      final model = await _open('gone');

      expect(model.loadFailure, 'notFound');
    });
  });
}
