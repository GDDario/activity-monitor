import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/tracking_repository.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/core/widgets/split_view.dart';

import '../helpers/fake_goal_sources.dart';

import 'today_app.dart';

TaskType get _book => builtinTaskTypes().singleWhere((t) => t.icon == 'book');

ActivityLog _log(String id, int day, int page, {String notes = ''}) =>
    ActivityLog(
      id: id,
      taskId: 'Read',
      recordedAt: DateTime(2026, 11, day, 9),
      type: _book,
      values: {
        'currentPage': page,
        if (notes.isNotEmpty) 'sessionNotes': notes,
      },
    );

/// Today with a filterable list whose second task has a reading history.
TodayApp _app({bool finished = false}) {
  final app = TodayApp()..weeklyGoal = true;
  const ana = [TaskParticipant('a', 'Ana')];
  app.add('Walk', minute: 660, participants: ana);
  app.add('Read', minute: 720, participants: ana);
  app.add('Alone', minute: 780);
  app.goals.goals.add(
    testGoal(
      'Read more',
      start: LocalDate(2026, 11, 16),
      tasks: const ['Read'],
    ),
  );
  app.details['Read'] = TrackingDetail(
    id: 'Read',
    title: 'Read two chapters',
    revision: 0,
    setup: TrackingSetup(
      type: _book,
      values: {'totalPages': 320, 'startingPage': 1},
      mainMetric: 'currentPage',
      finishDate: LocalDate(2027, 1, 6),
      closures: [if (finished) TrackingClosure(LocalDate(2026, 11, 1), null)],
    ),
    logs: [
      _log('first', 14, 40),
      _log('second', 16, 62, notes: 'Hard to put down.'),
    ],
  );
  return app;
}

Finder get _back => find.byTooltip('Back');
Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.bySubtype<ButtonStyleButton>(),
);
Finder _inSidebar(String label) => find.descendant(
  of: find.byType(DesktopSidebar),
  matching: find.text(label),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Filters Today by Ana, selects the second task and opens its details.
Future<void> _open(WidgetTester tester, TodayApp app, {Size? size}) async {
  await app.pump(tester, size: size ?? const Size(1280, 720));
  await _tap(tester, find.widgetWithText(FilterChip, 'Ana'));
  await _tap(tester, find.text('Read').first);
  await _tap(tester, find.text('Open progress and history'));
}

/// The reading task as something outside its page leaves it.
TrackingDetail _changed(
  TodayApp app, {
  required String title,
  int revision = 0,
  List<ActivityLog> added = const [],
}) {
  final d = app.details['Read']!;
  return TrackingDetail(
    id: d.id,
    title: title,
    revision: revision,
    setup: d.setup,
    logs: [...d.logs, ...added],
  );
}

void main() {
  testWidgets('follows changes made elsewhere while it is open', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);
    expect(find.text('Hard to put down.'), findsOneWidget);

    // The second change comes while the first is being read.
    final first = Completer<void>();
    app.heldDetails = first;
    app.changeDetails(_changed(app, title: 'Read three chapters'));
    await tester.pump();
    app.changeDetails(
      _changed(
        app,
        title: 'Read four chapters',
        added: [_log('third', 17, 90, notes: 'Halfway.')],
      ),
    );
    app.heldDetails = null;
    await tester.pump();
    // What was there stays while reading.
    expect(find.text('Read two chapters'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    first.complete();
    await tester.pumpAndSettle();

    expect(find.text('Read four chapters'), findsOneWidget);
    expect(find.text('Halfway.'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a change elsewhere waits for an open log editor', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);
    await _tap(tester, _button('Record progress'));
    await tester.enterText(find.byType(TextField).last, 'Draft note');

    app.changeDetails(_changed(app, title: 'Read three chapters', revision: 1));
    await tester.pumpAndSettle();
    expect(find.text('Draft note'), findsOneWidget);
    // Behind the editor, still what it was opened from.
    expect(find.text('Read two chapters'), findsOneWidget);

    await _tap(tester, find.byTooltip('Close'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Discard'));
    expect(find.text('Read three chapters'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a step checked elsewhere shows and Mark done still works', (
    tester,
  ) async {
    final app = TodayApp()..add('Cook', subtasks: ['Pick', 'Buy']);
    await app.pump(tester);
    await _tap(tester, find.text('Open progress and history'));
    expect(find.text('0 of 2 done'), findsOneWidget);

    // As the focus screen does, over this page.
    final id = OccurrenceId('occ-Cook');
    final occurrence = app.tasks.occurrences[id]!;
    app.tasks.occurrences[id] = occurrence.copyWith(
      subtaskStates: {SubtaskId('Cook-0'): true},
      revision: occurrence.revision + 1,
    );
    app.tasks.announce(TaskChange(taskIds: const {}, dates: const {}));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 done'), findsOneWidget);

    await _tap(tester, _button('Mark done'));
    expect(app.tasks.occurrences[id]!.completed, isTrue);
    expect(_back, findsNothing);
    await app.close(tester);
  });

  testWidgets('without figures the page starts with its history, and the side '
      'actions line up with their headings', (tester) async {
    final app = TodayApp()..add('Cook');
    app.details['Cook'] = TrackingDetail(
      id: 'Cook',
      title: 'Cook',
      revision: 0,
      setup: TrackingSetup(),
      logs: [],
    );
    await app.pump(tester);
    await _tap(tester, find.text('Open progress and history'));

    final setup = tester.getRect(find.text('Task setup'));
    final history = tester.getRect(find.text('Activity history'));
    // The list starts 4 px higher than the side column.
    expect(history.top, closeTo(setup.top, 4));
    for (final action in [Icons.add_link, Icons.flag_outlined]) {
      final icon = find.descendant(
        of: find.byType(SplitView),
        matching: find.byIcon(action),
      );
      expect(tester.getRect(icon).left, closeTo(setup.left, 1));
    }
    await app.close(tester);
  });

  testWidgets('opening twice in a row opens it once', (tester) async {
    final app = _app();
    await app.pump(tester);
    final loading = Completer<void>();
    app.heldDetails = loading;
    await tester.ensureVisible(find.text('Open progress and history'));
    await tester.pump();

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Open progress and history'));
      await tester.pump();
    }
    loading.complete();
    await tester.pumpAndSettle();
    expect(app.opened, hasLength(1));
    await _tap(tester, _back);
    expect(_back, findsNothing);

    // Once it is open, or closed again, it can be opened again.
    await _tap(tester, find.text('Open progress and history'));
    expect(_back, findsOneWidget);
    await app.close(tester);
  });

  testWidgets('is a page with its way back and actions in the header', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);

    expect(find.byType(Dialog), findsNothing);
    expect(_back, findsOneWidget);
    expect(find.text('Read two chapters'), findsOneWidget);
    expect(
      find.text('Book, Daily Habit. Today, 12:00 PM to 12:30 PM'),
      findsNothing,
    );
    expect(find.textContaining('Today, 12:00 PM to 12:30 PM'), findsOneWidget);
    for (final label in ['Edit', 'Mark done', 'Start focus']) {
      expect(_button(label), findsOneWidget, reason: label);
    }
    expect(
      find.ancestor(
        of: find.text('Record progress'),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );
    expect(find.text('Ctrl N'), findsNothing);
    expect(
      tester.getSemantics(_inSidebar('Today')),
      isSemantics(isSelected: true),
    );
    await app.close(tester);
  });

  testWidgets('lists the history in a table that edits and deletes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = _app();
    await _open(tester, app);

    for (final column in ['Date', 'Current page', 'Session notes']) {
      expect(
        find.ancestor(
          of: find.text(column),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.role == SemanticsRole.columnHeader,
          ),
        ),
        findsOneWidget,
        reason: column,
      );
    }
    expect(find.text('Hard to put down.'), findsOneWidget);

    await _tap(tester, find.byTooltip('Edit activity').first);
    expect(find.byType(Dialog), findsOneWidget);
    await _tap(tester, find.byTooltip('Close'));

    await _tap(tester, find.byTooltip('Delete activity').first);
    expect(find.text('Delete this activity?'), findsOneWidget);
    await _tap(tester, find.text('Delete activity'));
    expect(app.deletedLogs, ['second']);
    expect(find.text('Hard to put down.'), findsNothing);
    await app.close(tester);
    semantics.dispose();
  });

  testWidgets('puts setup and goals beside the progress when both fit', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);

    final setup = find.text('Task setup');
    final history = find.text('Activity history');
    expect(
      tester.getTopLeft(setup).dx,
      greaterThan(tester.getTopRight(history).dx),
    );
    expect(find.text('Total pages'), findsOneWidget);
    expect(find.text('320'), findsOneWidget);
    expect(find.text('Ana'), findsWidgets);
    expect(find.text('Contributes to'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-goal-Read more')), findsOneWidget);

    // Narrower than a pane allows: the same content in one column.
    tester.view.physicalSize = const Size(900, 700);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(setup).dy,
      greaterThan(tester.getTopLeft(history).dy),
    );
    expect(tester.takeException(), isNull);
    await app.close(tester);
  });

  testWidgets('going back keeps the filter and the selection', (tester) async {
    final app = _app();
    await _open(tester, app);

    await _tap(tester, _back);

    expect(_back, findsNothing);
    expect(find.text('Alone'), findsNothing);
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Ana'))
          .selected,
      isTrue,
    );
    // The pane still shows the second task.
    await _tap(tester, find.text('Open progress and history'));
    expect(find.text('Read two chapters'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('any sidebar destination leaves the page', (tester) async {
    final app = _app();
    await _open(tester, app);

    await _tap(tester, _inSidebar('Today'));
    expect(_back, findsNothing);
    expect(app.path(tester), '/');

    await _tap(tester, find.text('Open progress and history'));
    await _tap(tester, _inSidebar('Calendar'));
    expect(_back, findsNothing);
    expect(app.path(tester), '/calendar');
    await app.close(tester);
  });

  testWidgets('Ctrl+N and Escape do nothing on the page', (tester) async {
    final app = _app();
    await _open(tester, app);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(_back, findsOneWidget);
    await app.close(tester);
  });

  testWidgets('finishing the task asks and returns to the list', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);

    await _tap(tester, find.text('Finish task'));
    expect(find.text('Finish this task?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Finish task'));

    expect(app.lifecycles, [('Read', true)]);
    expect(_back, findsNothing);
    await app.close(tester);
  });

  testWidgets('marking the occurrence done returns to the list', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);

    await _tap(tester, _button('Mark done'));

    expect(_back, findsNothing);
    expect(
      app.tasks.occurrences.values
          .singleWhere((o) => o.taskId.value == 'Read')
          .completed,
      isTrue,
    );
    await app.close(tester);
  });

  testWidgets('opened from finished tasks, going back returns there', (
    tester,
  ) async {
    final app = _app(finished: true);
    await app.pump(tester);
    await _tap(tester, _inSidebar('Finished tasks'));
    await _tap(tester, _button('Open details'));
    expect(_back, findsOneWidget);
    expect(_button('Edit'), findsNothing);

    await _tap(tester, _back);

    expect(_back, findsNothing);
    expect(_button('Open details'), findsOneWidget);

    // A destination leaves the page it was opened from, too.
    await _tap(tester, _button('Open details'));
    await _tap(tester, _inSidebar('Today'));
    expect(_back, findsNothing);
    expect(_button('Open details'), findsNothing);
    await app.close(tester);
  });

  testWidgets('narrowed, it stays a page and keeps an open draft', (
    tester,
  ) async {
    final app = _app();
    await _open(tester, app);
    await _tap(tester, _button('Record progress'));
    await tester.enterText(find.byType(TextField).last, 'Draft note');

    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();

    expect(find.text('Draft note'), findsOneWidget);
    await _tap(tester, find.byTooltip('Close'));
    await _tap(tester, find.widgetWithText(TextButton, 'Discard'));
    expect(_back, findsOneWidget);
    expect(find.text('Read two chapters'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
    await _tap(tester, _back);
    expect(find.text('Read two chapters'), findsNothing);
    await app.close(tester);
  });
}
