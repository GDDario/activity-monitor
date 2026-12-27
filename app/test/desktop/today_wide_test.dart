import 'dart:async';

import 'package:material_ui/material_ui.dart' hide DayPeriod;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/ui/dashboard/widgets/desktop_task_pane.dart';
import 'package:app/ui/tasks/widgets/task_row.dart';

import 'today_app.dart';

void main() {
  Finder pane(String text) => find.descendant(
    of: find.byType(DesktopTaskPane),
    matching: find.text(text),
  );
  Finder row(String title) =>
      find.widgetWithText(DesktopTaskRow, title, skipOffstage: false);
  final quickAdd = find.widgetWithText(TextField, 'Add a task for today');

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the summary, rows and pane at 1280 by 720', (
    tester,
  ) async {
    final app = TodayApp()
      ..add(
        'Plan the week ahead',
        minute: 630,
        priority: TaskPriority.high,
        notes: 'Look back first.',
        participants: [const TaskParticipant('ana', 'Ana')],
      )
      ..add('Water the plants')
      ..add('Morning pages', minute: 450, completed: true);
    await app.pump(tester);

    expect(find.text('Rhythm of the day'), findsOneWidget);
    expect(find.text('1 of 3 completed'), findsOneWidget);
    expect(find.text('10:30 AM · Plan the week ahead'), findsOneWidget);
    expect(find.text('1 task'), findsWidgets);
    expect(find.text('Morning Focus'), findsOneWidget);
    expect(find.text('2 tasks'), findsOneWidget);
    expect(quickAdd, findsOneWidget);
    expect(find.byType(Card), findsNothing);
    expect(pane('Plan the week ahead'), findsOneWidget);
    expect(pane('Today, 10:30 AM to 11:00 AM'), findsOneWidget);
    expect(pane('Look back first.'), findsOneWidget);
    expect(pane('Ana'), findsOneWidget);
    expect(pane('High'), findsOneWidget);
    for (final action in [
      'Start focus',
      'Edit',
      'Postpone',
      'Mark done',
      'Open progress and history',
      'Delete task',
    ]) {
      expect(pane(action), findsOneWidget, reason: action);
    }
    final done = tester.widget<Text>(
      find.descendant(
        of: row('Morning pages'),
        matching: find.text('Morning pages'),
      ),
    );
    expect(done.style!.decoration, TextDecoration.lineThrough);
    expect(find.byTooltip('Reopen: Morning pages'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close(tester);
  });

  testWidgets('selecting a row shows it and marks it as selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second');
    await app.pump(tester);

    await tester.tap(
      find.descendant(of: row('Second'), matching: find.text('Second')),
    );
    await tester.pumpAndSettle();

    expect(pane('Second'), findsOneWidget);
    expect(pane('Today, any time'), findsOneWidget);
    expect(
      tester.getSemantics(
        find.descendant(of: row('Second'), matching: find.text('Second')),
      ),
      matchesSemantics(
        label: 'Second\nOne-Time',
        isButton: true,
        isFocusable: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
    await app.close(tester);
  });

  testWidgets('rows are reached and selected with the keyboard', (
    tester,
  ) async {
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second');
    await app.pump(tester);

    Focus.of(
      tester.element(
        find.descendant(of: row('Second'), matching: find.text('Second')),
      ),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(pane('Second'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('quick add saves, selects and counts the task', (tester) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester);

    await submit(tester, 'Call Leo');

    expect(app.tasks.saves, 1);
    expect(pane('Call Leo'), findsOneWidget);
    expect(row('Call Leo'), findsOneWidget);
    expect(find.text('0 of 2 completed'), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.controller.text, isEmpty);
    expect(field.focusNode.hasFocus, isTrue);
    await app.close(tester);
  });

  testWidgets('quick add ignores a blank title', (tester) async {
    final app = TodayApp();
    await app.pump(tester);

    await submit(tester, '   ');

    expect(app.tasks.saves, 0);
    await app.close(tester);
  });

  testWidgets('a failed quick add keeps the text and says so', (tester) async {
    final app = TodayApp()..add('First');
    await app.pump(tester);
    app.tasks.failNext = TaskFailure(TaskFailureCode.storageUnavailable);

    await submit(tester, 'Call Leo');

    expect(app.tasks.tasks, hasLength(1));
    expect(
      find.text('Could not access your tasks. Try again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'Call Leo',
    );
    await app.close(tester);
  });

  testWidgets('quick add under the shared filter says it is hidden', (
    tester,
  ) async {
    final app = TodayApp()
      ..add('Walk', participants: [const TaskParticipant('ana', 'Ana')]);
    await app.pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'Shared'));
    await tester.pumpAndSettle();

    await submit(tester, 'Call Leo');

    expect(app.tasks.saves, 1);
    expect(find.text('Added. The current filter hides it.'), findsOneWidget);
    expect(row('Call Leo'), findsNothing);
    expect(pane('Walk'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a subtask checked in the pane is saved', (tester) async {
    final app = TodayApp()..add('Cook', subtasks: ['Pick the recipe']);
    await app.pump(tester);

    await tester.tap(find.widgetWithText(CheckboxListTile, 'Pick the recipe'));
    await tester.pumpAndSettle();

    final saved = app.tasks.occurrences[OccurrenceId('occ-Cook')]!;
    expect(saved.subtaskStates[SubtaskId('Cook-0')], isTrue);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await app.close(tester);
  });

  for (final (what, target) in [
    ('another subtask', find.widgetWithText(CheckboxListTile, 'Buy')),
    ('Mark done in the pane', find.widgetWithText(OutlinedButton, 'Mark done')),
    ('Mark done in the row', find.byTooltip('Mark done: Cook')),
  ]) {
    testWidgets('$what waits for a checked subtask to be reloaded', (
      tester,
    ) async {
      final app = TodayApp()..add('Cook', subtasks: ['Pick', 'Buy']);
      await app.pump(tester);
      final reading = Completer<void>();
      app.tasks.heldRange = reading;
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Pick'));
      await tester.pump();
      await tester.pump();

      bool enabled() => switch (tester.widget(target)) {
        CheckboxListTile(:final onChanged) => onChanged != null,
        final ButtonStyleButton button => button.enabled,
        _ =>
          tester
                  .widget<IconButton>(
                    find.ancestor(
                      of: target,
                      matching: find.byType(IconButton),
                    ),
                  )
                  .onPressed !=
              null,
      };
      // The task on screen is still the one before the check.
      expect(enabled(), isFalse);
      app.tasks.heldRange = null;
      reading.complete();
      await tester.pumpAndSettle();
      expect(enabled(), isTrue);

      await tester.tap(target);
      await tester.pumpAndSettle();
      final saved = app.tasks.occurrences[OccurrenceId('occ-Cook')]!;
      expect(saved.subtaskStates[SubtaskId('Cook-0')], isTrue);
      expect(
        saved.completed || saved.subtaskStates[SubtaskId('Cook-1')] == true,
        isTrue,
      );
      await app.close(tester);
    });
  }

  testWidgets('a group without times has no column for them', (tester) async {
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second');
    await app.pump(tester, size: const Size(1920, 1080));
    double left(String title) => tester
        .getTopLeft(find.descendant(of: row(title), matching: find.text(title)))
        .dx;
    double boxRight(String title) =>
        tester.getRect(find.byTooltip('Mark done: $title')).right;

    expect(left('Second') - boxRight('Second'), lessThan(24));
    expect(left('First') - boxRight('First'), greaterThan(68));
    await app.close(tester);
  });

  testWidgets('a failed subtask check says so', (tester) async {
    final app = TodayApp()..add('Cook', subtasks: ['Pick the recipe']);
    await app.pump(tester);
    app.tasks.failNext = TaskFailure(TaskFailureCode.staleRevision);

    await tester.tap(find.widgetWithText(CheckboxListTile, 'Pick the recipe'));
    await tester.pumpAndSettle();

    expect(
      pane('This task changed. Reload it before trying again.'),
      findsOneWidget,
    );
    await app.close(tester);
  });

  testWidgets('deleting selects the next task and offers a bounded Undo', (
    tester,
  ) async {
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second', minute: 720);
    await app.pump(tester);

    await tester.ensureVisible(pane('Delete task'));
    await tester.tap(pane('Delete task'));
    await tester.pumpAndSettle();

    expect(row('First'), findsNothing);
    expect(pane('Second'), findsOneWidget);
    expect(find.text('Task deleted'), findsOneWidget);
    final bar = tester.getRect(
      find
          .ancestor(
            of: find.text('Task deleted'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(bar.width, lessThanOrEqualTo(520));
    expect(
      bar.right,
      lessThanOrEqualTo(tester.getRect(find.byType(DesktopTaskPane)).left),
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(row('First'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('postponing moves the task away and selects the next one', (
    tester,
  ) async {
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second', minute: 720);
    await app.pump(tester);

    await tester.tap(pane('Postpone'));
    await tester.pumpAndSettle();

    expect(row('First'), findsNothing);
    expect(pane('Second'), findsOneWidget);
    expect(find.text('Task moved to tomorrow'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('completing from a row offers Reopen and no focus', (
    tester,
  ) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester);

    await tester.tap(find.byTooltip('Mark done: First'));
    await tester.pumpAndSettle();

    expect(app.tasks.occurrences[OccurrenceId('occ-First')]!.completed, isTrue);
    expect(pane('Reopen'), findsOneWidget);
    expect(pane('Start focus'), findsNothing);
    expect(pane('Postpone'), findsNothing);
    await app.close(tester);
  });

  testWidgets('without room a row opens the details and keeps its actions', (
    tester,
  ) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester, size: const Size(840, 600));

    expect(find.byType(DesktopTaskPane), findsNothing);
    await tester.tap(find.byTooltip('Task actions'));
    await tester.pumpAndSettle();
    for (final item in [
      'Start focus',
      'Mark done',
      'Edit task',
      'Postpone to tomorrow',
      'Delete',
    ]) {
      expect(
        find.widgetWithText(PopupMenuItem<String>, item),
        findsOneWidget,
        reason: item,
      );
    }
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(of: row('First'), matching: find.text('First')),
    );
    await tester.pumpAndSettle();
    expect(app.opened, ['First']);
    expect(find.text('First details'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the pane opens the editor and the details of its task', (
    tester,
  ) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester);

    await tester.tap(pane('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pumpAndSettle();

    await tester.ensureVisible(pane('Open progress and history'));
    await tester.tap(pane('Open progress and history'));
    await tester.pumpAndSettle();
    expect(app.opened, ['First']);
    expect(find.text('First details'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the pane starts focus on its task', (tester) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester);

    await tester.tap(pane('Start focus'));
    await tester.pumpAndSettle();

    expect(find.text('DEEP RHYTHM'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('Ctrl+N from quick add keeps what was typed', (tester) async {
    final app = TodayApp();
    await app.pump(tester);
    await tester.enterText(find.byType(TextField), 'Half a title');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Create task'), findsWidgets);
    await tester.tap(find.byTooltip('Close').first);
    await tester.pumpAndSettle();

    expect(find.text('Half a title'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('resizing keeps the selection and the filter', (tester) async {
    final app = TodayApp()
      ..add('First', minute: 660)
      ..add('Second');
    await app.pump(tester);
    await tester.tap(
      find.descendant(of: row('Second'), matching: find.text('Second')),
    );
    await tester.tap(find.widgetWithText(FilterChip, 'Solo'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopTaskPane), findsNothing);
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();

    expect(pane('Second'), findsOneWidget);
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Solo'))
          .selected,
      isTrue,
    );
    await app.close(tester);
  });

  testWidgets('the last row can be scrolled above the Undo bar', (
    tester,
  ) async {
    final app = TodayApp();
    for (var i = 0; i < 12; i++) {
      app.add('Task $i', minute: 480 + i * 30);
    }
    await app.pump(tester);
    await tester.tap(find.byTooltip('Mark done: Task 0'));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Morning Focus'), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(row('Task 11')).bottom,
      lessThan(tester.getRect(find.text('Undo')).top),
    );
    await app.close(tester);
  });

  testWidgets('empty and filtered-empty stay distinct', (tester) async {
    final app = TodayApp();
    await app.pump(tester);
    expect(
      find.text('No tasks for this day. Create a task to begin.'),
      findsOneWidget,
    );
    expect(find.byType(DesktopTaskPane), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, 'Shared'));
    await tester.pumpAndSettle();
    expect(find.text('No tasks match this filter.'), findsOneWidget);
    expect(find.text('Show all activities'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('unavailable storage says so and offers Retry', (tester) async {
    final app = TodayApp()..add('First');
    app.tasks.failNext = TaskFailure(TaskFailureCode.storageUnavailable);
    await app.pump(tester);

    expect(
      find.text('Could not access your tasks. Try again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(row('First'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('new task type notices stay reachable', (tester) async {
    final app = TodayApp()..notice = true;
    await app.pump(tester);

    expect(find.text('New task types are available'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the week summary opens Progress', (tester) async {
    final app = TodayApp()..weeklyGoal = true;
    await app.pump(tester);

    expect(find.text('This week'), findsOneWidget);
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    expect(app.path(tester), '/progress');
    await app.close(tester);
  });
}
