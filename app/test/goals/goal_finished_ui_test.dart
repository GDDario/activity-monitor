import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/task_goals_section.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday.
final _now = DateTime.utc(2027, 1, 20, 15);
final _start = LocalDate(2027, 1, 1);
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);
const _label = 'Finished in this period';

late FakeGoals _goals;
late FakeLogs _logs;
late FakeCompletions _tasks;
late GoalDetailViewModel _model;
final _opened = <TaskId>[];

Goal _goal({bool byType = false}) => Goal(
  id: GoalId('books'),
  title: 'Books',
  measure: const GoalMeasure(GoalMeasureKind.finishedTasks),
  cadence: GoalCadence.year,
  startDate: _start,
  tasks: byType
      ? const []
      : [
          for (final id in ['dune', 'emma', 'ulysses'])
            GoalTaskLink(TaskId(id)),
        ],
  sourceTypeId: byType ? _book.id : null,
  targets: [GoalTarget(_start, 12)],
);

void _finish(String id, LocalDate day) =>
    _logs.setups[id] = TrackingSetup(type: _book).finish(day);

void _reopen(String id) {
  _logs.setups[id] = _logs.setups[id]!.reopen(LocalDate(2027, 1, 20));
  _logs.changed.add(id);
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith((ref) async => _goals),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => _tasks),
      ],
      child: MaterialApp(
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        locale: Locale(pt ? 'pt' : 'en'),
        supportedLocales: const [Locale('en'), Locale('pt')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

LoadGoalProgress _load() => LoadGoalProgress(
  _goals,
  _logs,
  _tasks,
  clock: () => _now,
  startOfDay: utcStartOfDay,
  calculate: calculateInline,
);

Future<void> _openDetails(
  WidgetTester tester, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
  bool pane = false,
}) async {
  _model = GoalDetailViewModel(_load(), GoalId('books'));
  addTearDown(_model.dispose);
  await _model.load();
  await _pump(
    tester,
    pane
        ? Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: _model,
                builder: (_, _) => GoalDetailContent(
                  model: _model,
                  onOpenTask: _opened.add,
                  pane: true,
                ),
              ),
            ),
          )
        : GoalDetailView(model: _model, onOpenTask: _opened.add),
    pt: pt,
    dark: dark,
    size: size,
    scale: scale,
  );
}

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  setUp(() {
    _goals = FakeGoals()..goals.add(_goal());
    _logs = FakeLogs()
      ..taskTypes.add(_book)
      ..titles.addAll({'dune': 'Dune', 'emma': 'Emma', 'ulysses': 'Ulysses'})
      ..setups['ulysses'] = TrackingSetup(type: _book);
    _finish('dune', LocalDate(2027, 1, 5));
    _finish('emma', LocalDate(2027, 1, 12));
    _tasks = FakeCompletions();
    _opened.clear();
  });

  for (final pane in [false, true]) {
    testWidgets('details list the finished tasks, newest first (pane=$pane)', (
      tester,
    ) async {
      await _openDetails(tester, pane: pane);

      expect(find.text(_label), findsOneWidget);
      final newer = find.text('Finished on Jan 12, 2027');
      final older = find.text('Finished on Jan 5, 2027');
      expect(_top(tester, newer), lessThan(_top(tester, older)));
      // The linked tasks keep their own list.
      expect(find.text('Emma'), findsNWidgets(2));
      expect(find.text('Ulysses'), findsOneWidget);

      await tester.tap(newer);
      expect(_opened, [TaskId('emma')]);
    });
  }

  testWidgets('a screen reader hears the day with the task', (tester) async {
    final semantics = tester.ensureSemantics();
    await _openDetails(tester);

    expect(
      find.bySemanticsLabel('Open Emma, Finished on Jan 12, 2027'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a goal over a type lists them in place of contributors', (
    tester,
  ) async {
    _goals.goals[0] = _goal(byType: true);
    await _openDetails(tester);

    expect(find.text('Every Book task'), findsOneWidget);
    expect(find.text('Dune'), findsOneWidget);
    expect(find.text('Emma'), findsOneWidget);
    expect(find.text('Ulysses'), findsNothing);

    _reopen('dune');
    _reopen('emma');
    await tester.pumpAndSettle();

    expect(find.text(_label), findsNothing);
    expect(find.text('Dune'), findsNothing);
    expect(find.text('No task has counted yet.'), findsNothing);
  });

  testWidgets('details follow finishing and reopening', (tester) async {
    await _openDetails(tester);
    expect(find.text('2 of 12 finished tasks'), findsOneWidget);

    _reopen('emma');
    await tester.pumpAndSettle();
    expect(find.text('1 of 12 finished tasks'), findsOneWidget);
    expect(find.text('Finished on Jan 12, 2027'), findsNothing);

    _finish('emma', LocalDate(2027, 1, 20));
    _logs.changed.add('emma');
    await tester.pumpAndSettle();
    expect(find.text('2 of 12 finished tasks'), findsOneWidget);
    expect(find.text('Finished on Jan 20, 2027'), findsOneWidget);
  });

  testWidgets('task details follow finishing and reopening', (tester) async {
    await _pump(
      tester,
      Scaffold(body: TaskGoalsSection(taskId: TaskId('emma'))),
    );
    expect(find.text('This period: 1 finished task'), findsOneWidget);

    _reopen('emma');
    await tester.pumpAndSettle();
    expect(find.text('This period: 0 finished tasks'), findsOneWidget);
  });

  test('One goal reads the finished tasks', () async {
    final load = LoadIndicators(
      _logs,
      _tasks,
      _load(),
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: (input) async => calculateIndicators(input),
    );
    Future<(double?, double?, bool)> read() async {
      final reading = (await load.execute([
        Indicator(
          id: 'one',
          measure: IndicatorMeasure.goal,
          source: const IndicatorSource.goal('books'),
          view: IndicatorView.number,
        ),
      ], IndicatorPeriod.week)).readings.single;
      return (reading.value, reading.whole, reading.wholeNumber);
    }

    expect(await read(), (2, 12, true));
    _reopen('emma');
    expect(await read(), (1, 12, true));
  });

  testWidgets('a new goal offers it, explains it and suggests a title', (
    tester,
  ) async {
    await _pump(
      tester,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => openGoalEditor(context, ref),
          child: const Text('open'),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('open'));
    await tap(find.widgetWithText(CheckboxListTile, 'Dune'));
    await tap(find.byKey(const ValueKey('measure')));
    await tap(find.text('Finished tasks').last);

    expect(
      find.text(
        'A task counts once, when it is finished, '
        'not on each day it is completed.',
      ),
      findsOneWidget,
    );
    expect(find.text('At most'), findsNothing);
    await tap(find.byKey(const ValueKey('cadence')));
    await tap(find.text('Yearly').last);
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '12');
    await tester.pumpAndSettle();

    expect(
      find.text('Left blank, the title is “Finish 12 tasks a year”.'),
      findsOneWidget,
    );
  });

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets('details fit $width pt=$pt dark=$dark', (tester) async {
          await _openDetails(
            tester,
            pt: pt,
            dark: dark,
            size: Size(width, 900),
            scale: width == 320 ? 2 : 1,
            pane: width >= 1280,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
