import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/indicators/views/indicator_detail_view.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';

import '../desktop/fit_helpers.dart';
import '../desktop/wide_app.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/indicator_activity.dart';

Indicator _indicator(
  String id,
  IndicatorMeasure measure, {
  IndicatorView view = IndicatorView.number,
  IndicatorSource source = const IndicatorSource.everything(),
}) => Indicator(
  id: id,
  measure: measure,
  view: view,
  source: source,
  wide: requiresWideIndicator(view),
);

/// The clock is Tuesday 2026-11-17, in the week of 15 to 21.
WideApp _app(
  List<Indicator> indicators, {
  void Function(ActivityLogs logs, WideApp app)? activity,
}) {
  final logs = ActivityLogs();
  final app = WideApp()..tracking = logs;
  logs
    ..addTask(app.tasks, 'Algebra', days: [16, 17], completed: {16})
    ..addTask(app.tasks, 'Physics', days: [17])
    ..logs.addAll([
      studyLog('a', LocalDate(2026, 11, 16), taskId: 'Algebra'),
      studyLog('b', LocalDate(2026, 11, 17), taskId: 'Physics', hours: 2),
    ]);
  activity?.call(logs, app);
  app.panels.items.add(
    IndicatorPanel(
      id: 'panel',
      name: 'Panel',
      period: IndicatorPeriod.week,
      indicators: indicators,
    ),
  );
  return app;
}

Future<void> _open(
  WidgetTester tester,
  WideApp app, {
  Size size = const Size(1280, 900),
  bool pt = false,
}) async {
  // The sidebar's moving plant would keep pumpAndSettle going.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await app.pump(tester, size: size, pt: pt);
  await app.go(tester, '/indicators');
}

Finder _tile(String id) => find.byKey(ValueKey(id));

/// Taps the tile at its title, away from its controls and entries.
Future<void> _activate(WidgetTester tester, String id) async {
  await tester.ensureVisible(_tile(id));
  await tester.pumpAndSettle();
  await tester.tapAt(tester.getTopLeft(_tile(id)) + const Offset(30, 24));
  await tester.pumpAndSettle();
}

final _details = find.byType(IndicatorDetailView);

Finder _inDetails(Finder matching) =>
    find.descendant(of: _details, matching: matching);

Finder _inTile(String id, Finder matching) =>
    find.descendant(of: _tile(id), matching: matching);

Future<void> _close(WidgetTester tester) async {
  await tester.tap(_inDetails(find.byTooltip('Close')));
  await tester.pumpAndSettle();
}

bool _focused(WidgetTester tester, String id) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return find
      .descendant(
        of: _tile(id),
        matching: find.byElementPredicate((element) => element == context),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  testWidgets('a tile is a button that the keyboard opens and returns to', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final app = _app([
      _indicator('done', IndicatorMeasure.completedTasks),
      _indicator('open', IndicatorMeasure.openTasks),
    ]);
    await _open(tester, app);

    final tile = find.semantics.byPredicate(
      (node) => node.label.startsWith('Completed tasks. 1.'),
    );
    expect(
      tile,
      isSemantics(
        isButton: true,
        isFocusable: true,
        hasTapAction: true,
        hint: 'Opens the tasks behind this number',
      ),
    );

    final state = tester.widget<IndicatorTile>(_tile('done'));
    state.openFocus!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_details, findsOneWidget);
    expect(_inDetails(find.text('Algebra')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_details, findsNothing);
    expect(state.openFocus!.hasPrimaryFocus, isTrue);

    // The menu is the next control, and opens only itself.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focused(tester, 'done'), isTrue);
    expect(state.openFocus!.hasPrimaryFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Remove from panel'), findsOneWidget);
    expect(_details, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    tester.semantics.tap(tile);
    await tester.pumpAndSettle();
    expect(_details, findsOneWidget);
    handle.dispose();
  });

  testWidgets('closing after a click focuses the tile', (tester) async {
    final app = _app([_indicator('done', IndicatorMeasure.completedTasks)]);
    await _open(tester, app);

    await _activate(tester, 'done');
    await _close(tester);

    expect(
      tester.widget<IndicatorTile>(_tile('done')).openFocus!.hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets('the menu opens by pointer without opening the details', (
    tester,
  ) async {
    await _open(
      tester,
      _app([_indicator('done', IndicatorMeasure.completedTasks)]),
    );

    await tapVisible(
      tester,
      _inTile('done', find.byTooltip('Indicator options')),
    );

    expect(find.text('Edit indicator'), findsOneWidget);
    expect(_details, findsNothing);
  });

  for (final (size, full) in [
    (const Size(390, 844), true),
    (const Size(1280, 900), false),
  ]) {
    testWidgets('details ${full ? 'fill a phone' : 'are a dialog'}', (
      tester,
    ) async {
      await _open(
        tester,
        _app([_indicator('time', IndicatorMeasure.trackedTime)]),
        size: size,
      );

      await _activate(tester, 'time');

      final surface = tester.getSize(_inDetails(find.byType(Material)).first);
      expect(surface == size, full);
      expect(_inDetails(find.text('Tracked time')), findsOneWidget);
      expect(_inDetails(find.text('This week')), findsOneWidget);
      expect(_inDetails(find.text('3 h')), findsOneWidget);
      // Largest first, each with what it added.
      expect(
        tester.getTopLeft(_inDetails(find.text('Physics'))).dy,
        lessThan(tester.getTopLeft(_inDetails(find.text('Algebra'))).dy),
      );
      expect(_inDetails(find.text('2 h')), findsOneWidget);
      expect(_inDetails(find.text('1 h')), findsOneWidget);
    });
  }

  testWidgets('active days says that a shared day counts once', (tester) async {
    await _open(
      tester,
      _app([_indicator('days', IndicatorMeasure.activeDays)]),
      pt: true,
    );

    await _activate(tester, 'days');

    expect(
      _inDetails(
        find.text('Um dia compartilhado por várias tarefas conta uma vez.'),
      ),
      findsOneWidget,
    );
    expect(_inDetails(find.text('1 dia')), findsNWidgets(2));
  });

  testWidgets('empty details say what the tile says', (tester) async {
    final app = _app([
      _indicator('late', IndicatorMeasure.overdueTasks),
      _indicator(
        'book',
        IndicatorMeasure.sessions,
        source: const IndicatorSource.type(builtinBookTypeId),
      ),
    ]);
    app.tasks.occurrences.clear();
    app.tasks.tasks.clear();
    await _open(tester, app);

    await _activate(tester, 'late');
    expect(_inDetails(find.text('Nothing is late.')), findsOneWidget);
    await _close(tester);
    await _activate(tester, 'book');
    expect(
      _inDetails(find.text('Nothing recorded in this period.')),
      findsOneWidget,
    );
  });

  testWidgets('completing from the details updates them and the panel', (
    tester,
  ) async {
    final app = _app(
      [_indicator('rate', IndicatorMeasure.completionRate)],
      activity: (logs, app) {
        for (var i = 0; i < 20; i++) {
          logs.addTask(
            app.tasks,
            // Before Physics, which is then out of view.
            'Aim ${10 + i}',
            days: [17],
            completed: {17},
          );
        }
      },
    );
    await _open(tester, app, size: const Size(1280, 720));
    await _activate(tester, 'rate');

    expect(_inDetails(find.text('21 of 23 planned')), findsOneWidget);
    final scrollable = _inDetails(find.byType(Scrollable)).first;
    final physics = _inDetails(find.text('Physics'));
    // Only what is near the view is built.
    expect(physics, findsNothing);
    await tester.scrollUntilVisible(physics, 200, scrollable: scrollable);
    await tester.ensureVisible(physics);
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset, greaterThan(0));

    await tester.tap(physics);
    await tester.pumpAndSettle();
    expect(find.byType(TaskTrackingView), findsOneWidget);
    await tester.tap(find.text('Mark done'));
    await tester.pumpAndSettle();

    expect(find.byType(TaskTrackingView), findsNothing);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, offset);
    // Only Algebra is left to do.
    expect(_inDetails(find.textContaining('Planned')), findsOneWidget);
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(_inDetails(find.text('22 of 23 planned')), findsOneWidget);
    await _close(tester);
    expect(_inTile('rate', find.text('22 of 23 planned')), findsOneWidget);
  });

  testWidgets('a day never opened gets its occurrence to be completed', (
    tester,
  ) async {
    final app = _app([_indicator('open', IndicatorMeasure.openTasks)]);
    // The schedule gives Physics days whose occurrences were never saved.
    app.tasks.occurrences.clear();
    final physics = app.tasks.tasks[TaskId('Physics')]!;
    app.tasks.tasks[physics.id] = Task(
      id: physics.id,
      title: physics.title,
      schedule: TaskSchedule(
        cadence: TaskCadence.daily,
        recurrenceEnabled: true,
        startDate: LocalDate(2026, 11, 21),
      ),
    );
    await _open(tester, app);
    await _activate(tester, 'open');

    await tester.tap(_inDetails(find.text('Physics')));
    await tester.pumpAndSettle();

    expect(find.text('Mark done'), findsOneWidget);
    expect(app.tasks.occurrences, isNotEmpty);
  });

  testWidgets('details follow changes made elsewhere and a past period', (
    tester,
  ) async {
    final app = _app([_indicator('done', IndicatorMeasure.completedTasks)]);
    await _open(tester, app);
    await _activate(tester, 'done');
    expect(_inDetails(find.text('Physics')), findsNothing);

    final physics = app.tasks.occurrences.values.firstWhere(
      (o) => o.taskId.value == 'Physics',
    );
    app.tasks.occurrences[physics.id] = physics.copyWith(completed: true);
    app.tasks.announce(TaskChange(taskIds: const {}, dates: const {}));
    await tester.pumpAndSettle();
    expect(_inDetails(find.text('Physics')), findsOneWidget);

    await _close(tester);
    await tapVisible(tester, find.byTooltip('Previous week'));
    await _activate(tester, 'done');
    expect(
      _inDetails(find.text('Nothing recorded in this period.')),
      findsOneWidget,
    );
  });

  testWidgets('a failed update keeps the rows and offers to try again', (
    tester,
  ) async {
    final app = _app([_indicator('done', IndicatorMeasure.completedTasks)]);
    await _open(tester, app);
    await _activate(tester, 'done');

    app.panels.failure = 'storageUnavailable';
    app.panels.changed.add('panel');
    await tester.pumpAndSettle();

    expect(_inDetails(find.text('Algebra')), findsOneWidget);
    expect(_inDetails(find.text('Try again')), findsOneWidget);
    app.panels.failure = null;
    await tester.tap(_inDetails(find.text('Try again')));
    await tester.pumpAndSettle();
    expect(_inDetails(find.text('Try again')), findsNothing);
  });

  testWidgets('a ranking entry opens its own details', (tester) async {
    final app = _app([
      _indicator(
        'types',
        IndicatorMeasure.trackedTime,
        view: IndicatorView.ranking,
      ),
      _indicator(
        'tasks',
        IndicatorMeasure.trackedTime,
        view: IndicatorView.ranking,
        source: IndicatorSource.type(studyType().id),
      ),
    ]);
    await _open(tester, app);

    await tapVisible(tester, _inTile('types', find.text('Study')));
    expect(_inDetails(find.text('Tracked time, Study')), findsOneWidget);
    expect(_inDetails(find.text('Physics')), findsOneWidget);
    await _close(tester);

    await tapVisible(tester, _inTile('tasks', find.text('Physics')));
    expect(_details, findsNothing);
    expect(find.byType(TaskTrackingView), findsOneWidget);
  });

  testWidgets('Others opens the whole list', (tester) async {
    final app = _app(
      [
        _indicator(
          'tasks',
          IndicatorMeasure.completedTasks,
          view: IndicatorView.ranking,
          source: IndicatorSource.type(studyType().id),
        ),
      ],
      activity: (logs, app) {
        for (var i = 0; i < 6; i++) {
          logs.addTask(app.tasks, 'Task $i', days: [16], completed: {16});
        }
      },
    );
    await _open(tester, app);

    await tapVisible(tester, _inTile('tasks', find.text('Others')));

    expect(_inDetails(find.text('7')), findsOneWidget);
    expect(_inDetails(find.textContaining('Done')), findsNWidgets(7));
  });

  testWidgets('one goal and each goal reached open the goal', (tester) async {
    final app = _app([
      _indicator(
        'goal',
        IndicatorMeasure.goal,
        view: IndicatorView.progress,
        source: const IndicatorSource.goal('weekly'),
      ),
      _indicator('reached', IndicatorMeasure.goalsReached),
    ]);
    app.clockTime = DateTime(2027, 1, 20, 10);
    await _open(tester, app);

    await _activate(tester, 'goal');
    expect(find.byType(GoalDetailView), findsOneWidget);
    expect(_details, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.widget<IndicatorTile>(_tile('goal')).openFocus!.hasPrimaryFocus,
      isTrue,
    );

    await _activate(tester, 'reached');
    await tester.tap(_inDetails(find.text('weekly')));
    await tester.pumpAndSettle();
    expect(find.byType(GoalDetailView), findsOneWidget);
  });

  testWidgets('a missing source, customizing and display mode open nothing', (
    tester,
  ) async {
    final app = _app([
      _indicator(
        'gone',
        IndicatorMeasure.completedTasks,
        source: const IndicatorSource.task('gone'),
      ),
      _indicator('done', IndicatorMeasure.completedTasks),
    ]);
    await _open(tester, app);

    await _activate(tester, 'gone');
    expect(_details, findsNothing);

    await tapVisible(tester, find.byKey(const ValueKey('display-indicators')));
    await tester.tap(find.byType(IndicatorTile).last);
    await tester.pumpAndSettle();
    expect(_details, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tapVisible(tester, buttonLabelled('Customize'));
    await tester.tap(find.byType(IndicatorTile).last);
    await tester.pumpAndSettle();
    expect(_details, findsNothing);
  });
}
