import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';

import '../helpers/fake_goal_sources.dart';

void main() {
  final book = builtinTaskTypes().firstWhere(
    (type) => type.id == builtinBookTypeId,
  );
  late FakeLogs tracking;
  late FakeGoals goals;
  late FakeCompletions tasks;
  late IndicatorEditorViewModel editor;
  late IndicatorCalculator calculate;

  setUp(() {
    tracking = FakeLogs()..taskTypes.add(book);
    tracking.setups['book'] = TrackingSetup(type: book);
    goals = FakeGoals()..goals.add(testGoal('Daily reading'));
    tasks = FakeCompletions();
    calculate = (input) async => calculateIndicators(input);
    DateTime clock() => DateTime(2026, 12, 26);
    editor = IndicatorEditorViewModel(
      LoadIndicators(
        tracking,
        tasks,
        LoadGoalProgress(
          goals,
          tracking,
          tasks,
          clock: clock,
          calculate: calculateInline,
        ),
        clock: clock,
        calculate: (input) => calculate(input),
      ),
      id: 'indicator',
      panelPeriod: IndicatorPeriod.week,
      viewedPeriod: IndicatorPeriod.month,
    );
    addTearDown(() async {
      editor.dispose();
      await goals.changed.close();
      await tracking.changed.close();
      await tasks.dispose();
    });
  });

  test('offers outstanding measures and previews a wide list', () async {
    await editor.load();
    for (final measure in [
      IndicatorMeasure.openTasks,
      IndicatorMeasure.overdueTasks,
    ]) {
      editor.setMeasure(
        editor.measures.singleWhere((choice) => choice.measure == measure),
      );
      expect(
        editor.views,
        containsAll([
          IndicatorView.number,
          IndicatorView.ranking,
          IndicatorView.list,
        ]),
      );
      editor.setView(IndicatorView.list);
      await editor.refreshPreview();
      expect(editor.result()!.wide, isTrue);
      expect(editor.preview?.value, 0);
    }
  });

  test('overdue tasks take no period', () async {
    await editor.load();
    IndicatorMeasureChoice choice(IndicatorMeasure measure) =>
        editor.measures.singleWhere((c) => c.measure == measure);
    editor.setPeriod(IndicatorPeriod.month);
    editor.setMeasure(choice(IndicatorMeasure.openTasks));
    expect(editor.periodChoice, isTrue);
    expect(editor.period, IndicatorPeriod.month);
    editor.setMeasure(choice(IndicatorMeasure.overdueTasks));
    expect(editor.periodChoice, isFalse);
    expect(editor.period, isNull);
  });

  test('offers each additive field and its own type and tasks', () async {
    await editor.load();
    final pages = editor.measures.singleWhere(
      (choice) => choice.fieldId == builtinBookCurrentPageFieldId,
    );
    editor.setMeasure(pages);
    expect(editor.sources.map((s) => (s.kind, s.id)), [
      (IndicatorSourceKind.type, builtinBookTypeId),
      (IndicatorSourceKind.task, 'book'),
    ]);
  });

  test('changing the measure keeps choices valid for both', () async {
    await editor.load();
    editor.setSource(const IndicatorSource.task('book'));
    editor.setPeriod(IndicatorPeriod.year);
    editor.setView(IndicatorView.overTime);
    editor.setName('  My reading  ');
    final sessions = editor.measures.singleWhere(
      (m) => m.measure == IndicatorMeasure.sessions,
    );
    editor.setMeasure(sessions);
    final saved = editor.result()!;
    expect(
      (saved.source.id, saved.view, saved.period, saved.wide, saved.name),
      (
        'book',
        IndicatorView.overTime,
        IndicatorPeriod.year,
        true,
        'My reading',
      ),
    );
  });

  test('ranking is unavailable when the source is one task', () async {
    await editor.load();
    editor.setView(IndicatorView.ranking);
    editor.setSource(const IndicatorSource.task('book'));
    expect(editor.views, isNot(contains(IndicatorView.ranking)));
    expect(editor.result()!.view, IndicatorView.number);
  });

  test('bars are unavailable for a day', () async {
    await editor.load();
    editor.setView(IndicatorView.overTime);
    editor.setPeriod(IndicatorPeriod.day);
    expect(editor.views, isNot(contains(IndicatorView.overTime)));
    expect(editor.result()!.view, IndicatorView.number);
  });

  group('one goal over the period', () {
    setUp(() {
      goals.goals.add(
        testGoal(
          'Trip',
          cadence: GoalCadence.fixed,
          end: LocalDate(2027, 2, 1),
        ),
      );
    });

    Future<void> chooseGoal(String id) async {
      await editor.load();
      editor.setMeasure(editor.measures.last);
      editor.setSource(IndicatorSource.goal(id));
    }

    test('is offered for a goal that repeats, also by day', () async {
      await chooseGoal('Daily reading');
      expect(editor.views, {
        IndicatorView.number,
        IndicatorView.overTime,
        IndicatorView.progress,
      });
      editor.setView(IndicatorView.overTime);
      final saved = editor.result()!;
      expect(
        (saved.view, saved.wide, saved.period),
        (IndicatorView.overTime, true, null),
      );
    });

    test('is not offered for a goal with fixed dates', () async {
      await chooseGoal('Trip');
      expect(editor.views, {IndicatorView.number, IndicatorView.progress});
    });

    test('falls back to progress when a fixed goal is chosen', () async {
      await chooseGoal('Daily reading');
      editor.setView(IndicatorView.overTime);
      editor.setSource(const IndicatorSource.goal('Trip'));
      expect(editor.view, IndicatorView.progress);
      expect(editor.result()!.view, IndicatorView.progress);
    });

    test('a saved one of a fixed goal shows progress', () async {
      await editor.load();
      final original = Indicator(
        id: 'indicator',
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('Trip'),
        view: IndicatorView.overTime,
        wide: true,
      );
      editor.reset(original);
      await editor.refreshPreview();
      expect(editor.view, IndicatorView.progress);
      expect(editor.preview!.view, IndicatorView.progress);
      expect(editor.dirty, isFalse);
      expect(editor.result(), same(original));
    });
  });

  test('a completion rate is offered over the period, not a day', () async {
    await editor.load();
    editor.setMeasure(
      editor.measures.singleWhere(
        (m) => m.measure == IndicatorMeasure.completionRate,
      ),
    );
    editor.setView(IndicatorView.overTime);
    final saved = editor.result()!;
    expect((saved.view, saved.wide), (IndicatorView.overTime, true));
    editor.setPeriod(IndicatorPeriod.day);
    expect(editor.views, {IndicatorView.number, IndicatorView.progress});
    expect(editor.view, IndicatorView.number);
  });

  test('One goal starts as progress with a goal source', () async {
    await editor.load();
    editor.setMeasure(editor.measures.last);
    final saved = editor.result()!;
    expect(
      (saved.source.kind, saved.view, saved.period),
      (IndicatorSourceKind.goal, IndicatorView.progress, null),
    );
  });

  test('One goal can be shown as a number and keeps it', () async {
    await editor.load();
    editor.setMeasure(editor.measures.last);
    expect(editor.views, {
      IndicatorView.number,
      IndicatorView.overTime,
      IndicatorView.progress,
    });
    editor.setView(IndicatorView.number);
    final saved = editor.result()!;
    expect(saved.view, IndicatorView.number);
    editor.reset(saved);
    expect(editor.view, IndicatorView.number);
  });

  test('the preview uses the panel viewed period', () async {
    await editor.load();
    expect(editor.preview?.span.period, IndicatorPeriod.month);
  });

  test('an older preview cannot replace a later selection', () async {
    final started = Completer<IndicatorCalculation>();
    final pending = Completer<List<IndicatorReading>>();
    calculate = (input) {
      started.complete(input);
      return pending.future;
    };
    final loading = editor.load();
    final old = await started.future;
    calculate = (input) async => calculateIndicators(input);
    editor.setPeriod(IndicatorPeriod.year);
    await pumpEventQueue();
    pending.complete(calculateIndicators(old));
    await loading;
    expect(editor.preview?.span.period, IndicatorPeriod.year);
  });

  test('a failed preview is unavailable independently of the draft', () async {
    calculate = (_) async => throw StateError('unavailable');
    await editor.load();
    expect(editor.previewUnavailable, isTrue);
    expect(editor.result(), isNotNull);
  });

  test('a missing saved source is kept when editing a name', () async {
    editor.reset(
      Indicator(
        id: 'indicator',
        measure: IndicatorMeasure.trackedTime,
        source: const IndicatorSource.task('gone'),
        view: IndicatorView.number,
      ),
    );
    await editor.load();
    editor.setName('Reading time');
    expect(editor.result()!.source.id, 'gone');
  });
}
