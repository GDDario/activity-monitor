import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_indicator_panels.dart';

void main() {
  late FakeIndicatorPanels panels;
  late IndicatorsViewModel model;
  late FakeGoals goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late DateTime now;
  late IndicatorCalculator calculate;
  var next = 0;

  IndicatorPanel panel(String id, {int revision = 0}) => IndicatorPanel(
    id: id,
    name: id,
    period: IndicatorPeriod.week,
    revision: revision,
    indicators: [
      Indicator(
        id: '$id-time',
        measure: IndicatorMeasure.trackedTime,
        view: IndicatorView.number,
        source: const IndicatorSource.everything(),
      ),
    ],
  );
  setUp(() {
    panels = FakeIndicatorPanels();
    goals = FakeGoals();
    logs = FakeLogs();
    tasks = FakeCompletions();
    now = DateTime(2027, 1, 20, 23, 59, 59);
    DateTime clock() => now;
    calculate = (input) async => calculateIndicators(input);
    model = IndicatorsViewModel(
      panels,
      LoadIndicators(
        logs,
        tasks,
        LoadGoalProgress(
          goals,
          logs,
          tasks,
          clock: clock,
          calculate: calculateInline,
        ),
        clock: clock,
        calculate: (input) => calculate(input),
      ),
      newId: () => '${next++}',
    );
    addTearDown(() async {
      model.dispose();
      await panels.dispose();
      await goals.changed.close();
      await logs.changed.close();
      await tasks.dispose();
    });
  });
  test('using a template saves and selects its independent panel', () async {
    await model.load();
    expect(await model.useTemplate(panelTemplates.first, 'Overview'), isNull);
    await pumpEventQueue();
    expect(model.selectedPanel?.name, 'Overview');
    expect(model.selectedPanel?.indicators, hasLength(7));
  });
  test('viewed periods are remembered independently for each panel', () async {
    panels.items.addAll([
      IndicatorPanel(id: 'a', name: 'A', period: IndicatorPeriod.week),
      IndicatorPanel(id: 'b', name: 'B', period: IndicatorPeriod.month),
    ]);
    await model.load();
    model.selectPeriod(IndicatorPeriod.year);
    model.selectPanel('b');
    await pumpEventQueue();
    expect(model.viewedPeriod, IndicatorPeriod.month);
    model.selectPanel('a');
    expect(model.viewedPeriod, IndicatorPeriod.year);
  });
  test('deleting the selection selects its neighbor', () async {
    panels.items.addAll([
      IndicatorPanel(id: 'a', name: 'A', period: IndicatorPeriod.week),
      IndicatorPanel(id: 'b', name: 'B', period: IndicatorPeriod.week),
    ]);
    await model.load();
    await model.delete();
    await pumpEventQueue();
    expect(model.selectedPanel?.id, 'b');
  });
  test('a failed write reports its code', () async {
    panels.failure = 'storageUnavailable';
    expect(
      await model.useTemplate(panelTemplates.first, 'Overview'),
      'storageUnavailable',
    );
  });

  test('creating a panel triggers one refresh', () async {
    await model.load();
    panels.loads = 0;
    await model.useTemplate(panelTemplates.first, 'Overview');
    await pumpEventQueue();
    expect(panels.loads, 1);
  });

  test('simultaneous task, goal, log and panel changes coalesce', () async {
    await model.load();
    panels.loads = 0;
    tasks.changeOccurrences();
    logs.changed.add('task');
    goals.changed.add(GoalId('goal'));
    panels.changed.add('panel');
    await pumpEventQueue();
    expect(panels.loads, 1);
  });

  for (final replacement in ['panel', 'period', 'revision']) {
    test('a late result cannot overwrite a replacement $replacement', () async {
      panels.items.addAll([panel('a'), panel('b')]);
      final late = Completer<List<IndicatorReading>>();
      final started = Completer<IndicatorCalculation>();
      calculate = (input) {
        started.complete(input);
        return late.future;
      };
      final first = model.load();
      final old = await started.future;
      calculate = (input) async => calculateIndicators(input);
      switch (replacement) {
        case 'panel':
          model.selectPanel('b');
        case 'period':
          model.selectPeriod(IndicatorPeriod.year);
        case 'revision':
          panels.items[0] = panel('a', revision: 1);
          panels.changed.add('a');
      }
      await pumpEventQueue();
      final replacementReadings = model.readings;
      expect(replacementReadings, isNotNull);
      late.complete(calculateIndicators(old));
      await first;
      expect(model.readings, same(replacementReadings));
    });
  }

  test('a failed refresh keeps the last calculation and timestamp', () async {
    panels.items.add(panel('a'));
    await model.load();
    final readings = model.readings;
    final calculated = model.calculatedAt;
    final pending = Completer<List<IndicatorReading>>();
    calculate = (_) => pending.future;
    final refreshing = model.load();
    await pumpEventQueue();
    expect(model.readings, same(readings));
    pending.completeError(const IndicatorFailure('storageUnavailable'));
    await refreshing;
    expect(model.unavailable, isTrue);
    expect(model.readings, same(readings));
    expect(model.calculatedAt, calculated);
  });

  test('a late draft reading cannot overwrite a changed period', () async {
    final original = panel('a');
    final late = Completer<List<IndicatorReading>>();
    final started = Completer<IndicatorCalculation>();
    calculate = (input) {
      started.complete(input);
      return late.future;
    };
    final editor = model.editPanel(original);
    addTearDown(editor.dispose);
    unawaited(editor.refresh());
    final old = await started.future;
    calculate = (input) async => calculateIndicators(input);
    editor.setPeriod(IndicatorPeriod.year);
    await pumpEventQueue();
    final current = editor.readings[original.indicators.single.id];
    expect(current?.span.period, IndicatorPeriod.year);
    late.complete(calculateIndicators(old));
    await pumpEventQueue();
    expect(editor.readings[original.indicators.single.id], same(current));
  });

  test('moving and resizing a draft do not recalculate its readings', () async {
    var calls = 0;
    calculate = (input) async {
      calls++;
      return calculateIndicators(input);
    };
    final draft = model.editPanel(panel('a'));
    addTearDown(draft.dispose);
    await draft.refresh();
    final before = calls;
    final reading = draft.readings.values.single;
    draft.setWide(draft.indicators.single.id, true);
    draft.move(0, 0);
    await pumpEventQueue();
    expect(calls, before);
    expect(draft.readings.values.single, same(reading));
    final previous = draft.readings;
    draft.remove(draft.indicators.single.id);
    expect(draft.readings, isEmpty);
    expect(previous, hasLength(1));
    expect(calls, before);
  });

  testWidgets('the panel recalculates when the next day begins', (
    tester,
  ) async {
    panels.items.add(panel('a'));
    await model.load();
    final yesterday = model.readings!.single.span.elapsed.end;
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    model.setResumed(false);
    expect(model.readings!.single.span.elapsed.end, yesterday.addDays(1));
  });

  testWidgets('background changes do not rearm midnight while paused', (
    tester,
  ) async {
    panels.items.add(panel('a'));
    await model.load();
    model.setResumed(false);
    tasks.changeOccurrences();
    await tester.pump();
    final latest = model.calculatedAt;
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(model.calculatedAt, latest);
  });

  test('resuming recalculates with the current date', () async {
    panels.items.add(panel('a'));
    await model.load();
    model.setResumed(false);
    now = now.add(const Duration(days: 1));
    model.setResumed(true);
    await pumpEventQueue();
    expect(model.calculatedAt, now);
  });

  test('duplicating selects an independent copy with new identities', () async {
    panels.items.add(panel('a'));
    await model.load();
    expect(await model.duplicate('A copy'), isNull);
    await pumpEventQueue();
    final copy = model.selectedPanel!;
    expect(copy.name, 'A copy');
    expect(copy.id, isNot('a'));
    expect(copy.indicators.single.id, isNot('a-time'));
    expect(copy.indicators.single.measure, IndicatorMeasure.trackedTime);
  });

  test('moving changes the order without changing the selection', () async {
    panels.items.addAll([panel('a'), panel('b')]);
    await model.load();
    await model.move(1);
    await pumpEventQueue();
    expect(model.panels!.map((p) => p.id), ['b', 'a']);
    expect(model.selectedPanel!.id, 'a');
  });

  test(
    'removing an indicator persists the panel without that indicator',
    () async {
      panels.items.add(panel('a', revision: 3));
      await model.load();
      expect(await model.removeIndicator('a-time'), isNull);
      await pumpEventQueue();
      expect(model.selectedPanel!.indicators, isEmpty);
      expect(model.readings, isEmpty);
    },
  );

  testWidgets('midnight refreshes even during the first calculation', (
    tester,
  ) async {
    panels.items.add(panel('a'));
    final pending = Completer<List<IndicatorReading>>();
    calculate = (input) {
      calculate = (fresh) async => calculateIndicators(fresh);
      return pending.future;
    };
    final initial = model.load();
    await tester.pump();
    now = now.add(const Duration(seconds: 1));
    try {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(model.readings?.single.span.elapsed.end, LocalDate(2027, 1, 21));
    } finally {
      model.setResumed(false);
      pending.complete([]);
      await initial;
    }
  });

  test('a recorded log updates the open panel without user action', () async {
    panels.items.add(panel('a'));
    logs.setups['study'] = TrackingSetup(type: studyType());
    await model.load();
    expect(model.readings!.single.value, 0);
    logs.logs.add(studyLog('new', LocalDate(2027, 1, 20)));
    logs.changed.add('study');
    await pumpEventQueue();
    expect(model.readings!.single.value, 3600);
  });

  for (final outcome in ['slow', 'failed']) {
    test(
      'a $outcome period change keeps the dates of the values shown',
      () async {
        panels.items.add(panel('a'));
        await model.load();
        final dates = model.viewedSpan!.range;
        final pending = Completer<List<IndicatorReading>>();
        calculate = (input) => outcome == 'slow'
            ? pending.future
            : Future.error(const IndicatorFailure('storageUnavailable'));
        model.selectPeriod(IndicatorPeriod.year);
        await pumpEventQueue();
        expect(
          (model.viewedPeriod, model.viewedSpan?.range),
          (IndicatorPeriod.year, dates),
        );
        pending.complete([]);
      },
    );
  }

  Future<void> changeDefault(IndicatorPeriod period) async {
    final current = panels.items.single;
    panels.items[0] = IndicatorPanel(
      id: current.id,
      name: current.name,
      period: period,
      revision: current.revision + 1,
      indicators: current.indicators,
    );
    panels.changed.add(current.id);
    await pumpEventQueue();
  }

  test('a new default applies after returning to the saved period', () async {
    panels.items.add(panel('a'));
    await model.load();
    model.selectPeriod(IndicatorPeriod.year);
    await pumpEventQueue();
    model.selectPeriod(IndicatorPeriod.week);
    await pumpEventQueue();
    await changeDefault(IndicatorPeriod.month);
    expect(model.viewedPeriod, IndicatorPeriod.month);
  });

  test('a different chosen period survives a new default', () async {
    panels.items.add(panel('a'));
    await model.load();
    model.selectPeriod(IndicatorPeriod.year);
    await pumpEventQueue();
    await changeDefault(IndicatorPeriod.month);
    expect(model.viewedPeriod, IndicatorPeriod.year);
  });
}
