import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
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
    expect(
      await model.useTemplate(panelTemplate('overview'), 'Overview'),
      isNull,
    );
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
  test('navigates past weeks across years and returns to now', () async {
    now = DateTime(2027, 1, 4, 12);
    panels.items.add(panel('a'));
    await model.load();
    model.previousPeriod();
    await pumpEventQueue();
    expect(model.viewedSpan!.range.start, LocalDate(2026, 12, 27));
    expect(model.viewedSpan!.range.end, LocalDate(2027, 1, 2));
    model.nextPeriod();
    await pumpEventQueue();
    expect(model.asOf, isNull);
    expect(model.viewedSpan!.range.start, LocalDate(2027, 1, 3));
  });

  for (final (period, clock, expected) in [
    (IndicatorPeriod.day, DateTime(2027, 1, 1, 12), LocalDate(2026, 12, 31)),
    (IndicatorPeriod.week, DateTime(2027, 1, 4, 12), LocalDate(2027, 1, 2)),
    (IndicatorPeriod.month, DateTime(2027, 1, 15, 12), LocalDate(2026, 12, 31)),
    (
      IndicatorPeriod.quarter,
      DateTime(2027, 1, 15, 12),
      LocalDate(2026, 12, 31),
    ),
    (IndicatorPeriod.year, DateTime(2027, 1, 15, 12), LocalDate(2026, 12, 31)),
    (IndicatorPeriod.month, DateTime(2024, 3, 31, 12), LocalDate(2024, 2, 29)),
  ]) {
    test(
      '$period navigates from $clock to $expected and back to now',
      () async {
        now = clock;
        panels.items.add(panel('a'));
        await model.load();
        model.selectPeriod(period);
        await pumpEventQueue();
        model.previousPeriod();
        await pumpEventQueue();
        expect(model.asOf, expected);
        expect(model.viewedSpan!.range.end, expected);
        model.nextPeriod();
        await pumpEventQueue();
        expect(model.asOf, isNull);
      },
    );
  }

  test('customizing a past panel starts with readings for now', () async {
    panels.items.add(panel('a'));
    await model.load();
    model.previousPeriod();
    await pumpEventQueue();
    final editor = await model.editPanelCurrent(model.selectedPanel!);
    expect(editor.readings.values.single.span.isPast, isFalse);
    expect(model.asOf, isNotNull);
    editor.dispose();
  });

  test(
    'indicator preview uses now while a past period remains selected',
    () async {
      panels.items.add(panel('a'));
      await model.load();
      model.previousPeriod();
      await pumpEventQueue();
      final past = model.asOf;
      final editor = model.editIndicator(
        panelPeriod: IndicatorPeriod.week,
        viewed: IndicatorPeriod.week,
        original: panels.items.first.indicators.first,
      );
      await editor.load();
      expect(editor.preview?.span.isPast, isFalse);
      expect(model.asOf, past);
      editor.dispose();
    },
  );

  test('editing old activity refreshes the viewed past value', () async {
    panels.items.add(panel('a'));
    logs.setups['study'] = TrackingSetup(type: studyType());
    await model.load();
    model.previousPeriod();
    await pumpEventQueue();
    expect(model.readings!.single.value, 0);
    logs.logs.add(studyLog('old', model.asOf!));
    logs.changed.add('study');
    await pumpEventQueue();
    expect(model.readings!.single.value, 3600);
  });

  test('completion refreshes outstanding values in an open panel', () async {
    final id = TaskId('study');
    final date = LocalDate(2027, 1, 19);
    final type = studyType();
    logs.taskTypes.add(type);
    logs.setups[id.value] = TrackingSetup(type: type);
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle('Study'),
      schedule: TaskSchedule(
        cadence: TaskCadence.oneTime,
        recurrenceEnabled: false,
        startDate: date,
      ),
    );
    final occurrence = TaskOccurrence(
      id: OccurrenceId('one'),
      taskId: id,
      scheduledDate: date,
      effectiveDate: date,
    );
    tasks.occurrences[occurrence.id] = occurrence;
    panels.items.add(
      IndicatorPanel(
        id: 'outstanding',
        name: 'Outstanding',
        period: IndicatorPeriod.week,
        indicators: [
          for (final measure in [
            IndicatorMeasure.openTasks,
            IndicatorMeasure.overdueTasks,
          ])
            Indicator(
              id: measure.name,
              measure: measure,
              view: IndicatorView.number,
              source: const IndicatorSource.everything(),
            ),
        ],
      ),
    );
    await model.load();
    expect(model.readings!.map((r) => r.value), [0, 1]);
    tasks.occurrences[occurrence.id] = occurrence.copyWith(completed: true);
    tasks.changeOccurrences();
    await pumpEventQueue();
    expect(model.readings!.map((r) => r.value), [0, 0]);
    tasks.occurrences[occurrence.id] = occurrence.copyWith(
      effectiveDate: LocalDate(2027, 1, 20),
    );
    tasks.changeOccurrences();
    await pumpEventQueue();
    expect(model.readings!.map((r) => r.value), [1, 0]);
    tasks.occurrences[occurrence.id] = occurrence.copyWith(
      effectiveDate: LocalDate(2027, 1, 20),
      completed: true,
    );
    tasks.changeOccurrences();
    await pumpEventQueue();
    expect(model.readings!.map((r) => r.value), [0, 0]);
  });

  testWidgets('midnight moves open tasks to overdue in a past panel', (
    tester,
  ) async {
    final id = TaskId('study');
    final date = LocalDate(2027, 1, 20);
    final type = studyType();
    logs.taskTypes.add(type);
    logs.setups[id.value] = TrackingSetup(type: type);
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle('Study'),
      schedule: TaskSchedule(
        cadence: TaskCadence.oneTime,
        recurrenceEnabled: false,
        startDate: date,
      ),
    );
    final occurrence = TaskOccurrence(
      id: OccurrenceId('one'),
      taskId: id,
      scheduledDate: date,
      effectiveDate: date,
    );
    tasks.occurrences[occurrence.id] = occurrence;
    panels.items.add(
      IndicatorPanel(
        id: 'p',
        name: 'Panel',
        period: IndicatorPeriod.week,
        indicators: [
          for (final measure in [
            IndicatorMeasure.openTasks,
            IndicatorMeasure.overdueTasks,
          ])
            Indicator(
              id: measure.name,
              measure: measure,
              source: const IndicatorSource.everything(),
              view: IndicatorView.number,
            ),
        ],
      ),
    );
    await model.load();
    model.previousPeriod();
    await tester.pump();
    await tester.pump();
    expect(model.readings!.map((reading) => reading.value), [1, 0]);
    final selected = model.asOf;
    now = DateTime(2027, 1, 21);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(model.asOf, selected);
    expect(model.readings!.map((reading) => reading.value), [0, 1]);
    model.setResumed(false);
  });

  test('changing the period kind or panel clears the past selection', () async {
    panels.items.addAll([panel('a'), panel('b')]);
    await model.load();
    model.previousPeriod();
    await pumpEventQueue();
    model.selectPeriod(IndicatorPeriod.month);
    expect(model.asOf, isNull);
    await pumpEventQueue();
    model.previousPeriod();
    await pumpEventQueue();
    model.selectPanel('b');
    expect(model.asOf, isNull);
    await pumpEventQueue();
    model.selectPanel('a');
    expect(model.asOf, isNull);
  });

  test('reopening the application starts at now', () async {
    panels.items.add(panel('a'));
    await model.load();
    model.previousPeriod();
    await pumpEventQueue();
    final reopened = IndicatorsViewModel(
      panels,
      model.loader,
      newId: () => 'new',
    );
    await reopened.load();
    expect(reopened.asOf, isNull);
    expect(reopened.viewedSpan!.range, isNot(model.viewedSpan!.range));
    reopened.dispose();
  });
  test(
    'a past period survives activity changes and resume after midnight',
    () async {
      final dates = <LocalDate>[];
      calculate = (input) async {
        dates.add(input.today);
        return calculateIndicators(input);
      };
      panels.items.add(panel('a'));
      await model.load();
      model.previousPeriod();
      await pumpEventQueue();
      final past = model.asOf;
      logs.changed.add('study');
      await pumpEventQueue();
      now = now.add(const Duration(days: 1));
      model.setResumed(false);
      model.setResumed(true);
      await pumpEventQueue();
      expect(model.asOf, past);
      expect(dates.last, past);
    },
  );
  testWidgets('midnight refreshes a past period without moving it', (
    tester,
  ) async {
    panels.items.add(panel('a'));
    await model.load();
    model.previousPeriod();
    await tester.pump();
    await tester.pump();
    final past = model.asOf;
    now = DateTime(2027, 1, 21);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(model.asOf, past);
    expect(model.readings!.single.span.elapsed.end, past);
    // Stops the timer of the next midnight.
    model.setResumed(false);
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
      await model.useTemplate(panelTemplate('overview'), 'Overview'),
      'storageUnavailable',
    );
  });

  test('creating a panel triggers one refresh', () async {
    await model.load();
    panels.loads = 0;
    await model.useTemplate(panelTemplate('overview'), 'Overview');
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

  for (final replacement in ['panel', 'period', 'revision', 'date']) {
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
        case 'date':
          model.previousPeriod();
      }
      await pumpEventQueue();
      final replacementReadings = model.readings;
      expect(replacementReadings, isNotNull);
      late.complete(calculateIndicators(old));
      await first;
      expect(model.readings, same(replacementReadings));
    });
  }

  test(
    'dates continue to match readings while a different period loads',
    () async {
      panels.items.add(panel('a'));
      await model.load();
      final oldSpan = model.readings!.single.span.range;
      final pending = Completer<List<IndicatorReading>>();
      final started = Completer<IndicatorCalculation>();
      calculate = (input) {
        started.complete(input);
        return pending.future;
      };
      model.previousPeriod();
      final input = await started.future;
      expect(model.viewedSpan!.range, oldSpan);
      expect(model.readings!.single.span.range, oldSpan);
      pending.complete(calculateIndicators(input));
      await pumpEventQueue();
      expect(model.viewedSpan!.range, model.readings!.single.span.range);
      expect(model.viewedSpan!.range, isNot(oldSpan));
    },
  );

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
      final removal = await model.removeIndicator('a-time');
      expect(removal.error, isNull);
      expect(removal.receipt, isNotNull);
      await pumpEventQueue();
      expect(model.selectedPanel!.indicators, isEmpty);
      expect(model.readings, isEmpty);
    },
  );

  test(
    'undo restores the removed indicator without changing selection',
    () async {
      panels.items.addAll([panel('a'), panel('b')]);
      await model.load();
      final removal = await model.removeIndicator('a-time');
      model.selectPanel('b');
      await pumpEventQueue();
      expect(await model.undoRemoval(removal.receipt!), isNull);
      expect(model.selectedPanel!.id, 'b');
      expect(panels.items.first.indicators.single.id, 'a-time');
    },
  );

  test('undo refuses a panel changed after removal', () async {
    panels.items.add(panel('a'));
    await model.load();
    final removal = await model.removeIndicator('a-time');
    final current = panels.items.single;
    await panels.savePanel(
      IndicatorPanel(
        id: 'a',
        name: 'Newer',
        period: current.period,
        indicators: current.indicators,
      ),
      expected: current.revision,
    );
    expect(await model.undoRemoval(removal.receipt!), 'conflict');
    expect(panels.items.single.name, 'Newer');
    expect(panels.items.single.indicators, isEmpty);
  });

  test('undo refuses a deleted panel', () async {
    panels.items.add(panel('a'));
    await model.load();
    final removal = await model.removeIndicator('a-time');
    await panels.deletePanel('a', panels.items.single.revision);
    expect(await model.undoRemoval(removal.receipt!), 'notFound');
    expect(panels.items, isEmpty);
  });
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
