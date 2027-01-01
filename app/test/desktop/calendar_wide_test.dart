import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/ui/tasks/widgets/task_row.dart';

import 'calendar_app.dart';

final _pane = find.byKey(const ValueKey('selected-day'));
Finder _cell(int day, [int month = 11]) =>
    find.byKey(ValueKey('day-2026-$month-$day'));
Finder _in(Finder scope, Object what) => find.descendant(
  of: scope,
  matching: what is String ? find.text(what) : what as Finder,
);
Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(DesktopTaskRow));

void _expectProgressAbove(WidgetTester tester, Finder grid) {
  final progress = find.bySemanticsLabel('Loading calendar…');
  expect(progress, findsOneWidget);
  expect(find.text('Loading calendar…'), findsNothing);
  expect(
    tester.getBottomLeft(progress).dy,
    lessThanOrEqualTo(tester.getTopLeft(grid).dy),
  );
}

void main() {
  testWidgets('reload shows one progress indicator above the wide grid', (
    tester,
  ) async {
    final app = CalendarApp()..add('Entry');
    await app.pump(tester);
    app.held = Completer<void>();
    final load = app.model.load();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 301));
    expect(find.bySemanticsLabel('Loading calendar…'), findsOneWidget);
    expect(find.text('Entry'), findsWidgets);
    app.held!.complete();
    await load;
    await tester.pumpAndSettle();
    await app.close(tester);
  });

  testWidgets('an empty day reloads with one indicator above the grid', (
    tester,
  ) async {
    final app = CalendarApp()..add('Entry');
    await app.pump(tester, selected: DateTime(2026, 11, 18));
    app.held = Completer<void>();
    final load = app.model.load();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 301));
    _expectProgressAbove(tester, _cell(18));
    expect(find.textContaining('No tasks for this day'), findsNothing);
    app.held!.complete();
    await load;
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading calendar…'), findsNothing);
    expect(find.textContaining('No tasks for this day'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the first load shows delayed progress above the grid', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final app = CalendarApp()..add('Entry');
    await app.pump(tester, loaded: false);
    app.held = Completer<void>();
    final load = app.model.load();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 301));
    _expectProgressAbove(tester, _cell(19));
    expect(find.textContaining('No tasks for this day'), findsNothing);
    app.held!.complete();
    await load;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading calendar…'), findsNothing);
    expect(_in(_pane, 'Entry'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the compact grid keeps focus on an empty day', (tester) async {
    final app = CalendarApp()..add('Alpha');
    await app.pump(tester, size: const Size(900, 720));
    FocusNode node() => Focus.of(
      tester.element(
        find.descendant(
          of: find.widgetWithText(TextButton, '20'),
          matching: find.text('20'),
        ),
      ),
    );
    node().requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(app.model.calendar.selected, DateTime(2026, 11, 20));
    expect(node().hasPrimaryFocus, isTrue);
    await app.close(tester);
  });

  testWidgets('header names the period and moves by it', (tester) async {
    final app = CalendarApp();
    await app.pump(tester);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('October 2026'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Today'));
    await tester.pumpAndSettle();
    expect(app.model.calendar.selected, DateTime(2026, 11, 17));
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(app.model.calendar.weekMode, isTrue);
    expect(find.text('Nov 15 – Nov 21, 2026'), findsOneWidget);
    expect(find.byTooltip('Next week'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('Today and its mark follow the day past midnight', (
    tester,
  ) async {
    final app = CalendarApp()..now = DateTime(2026, 11, 17, 23, 59, 30);
    await app.pump(tester);
    expect(_in(_cell(17), find.byKey(const ValueKey('today'))), findsOneWidget);

    app.now = DateTime(2026, 11, 18, 0, 0, 1);
    await tester.tap(find.widgetWithText(TextButton, 'Today'));
    await tester.pump();
    expect(app.model.calendar.selected, DateTime(2026, 11, 18));

    await tester.tap(_cell(25));
    // The minute that ends the day.
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(_in(_cell(17), find.byKey(const ValueKey('today'))), findsNothing);
    expect(_in(_cell(18), find.byKey(const ValueKey('today'))), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('New task and Ctrl+N use the selected day', (tester) async {
    final app = CalendarApp();
    await app.pump(tester);
    await tester.tap(_cell(25));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New task'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(app.created, [LocalDate(2026, 11, 25), LocalDate(2026, 11, 25)]);
    await app.close(tester);
  });

  testWidgets('cells show titles and how many did not fit', (tester) async {
    final app = CalendarApp();
    app.busyDay();
    // Tall enough for two titles with the wide test font.
    await app.pump(tester, size: const Size(1440, 900));
    expect(_in(_cell(19), 'Alpha'), findsOneWidget);
    expect(_in(_cell(19), 'Echo'), findsNothing);
    // Daily habits are condensed, the rest that did not fit are counted.
    expect(_in(_cell(19), 'Stretch'), findsNothing);
    final shown = [
      'Alpha',
      'Bravo',
      'Carol',
      'Delta',
    ].where((t) => _in(_cell(19), t).evaluate().isNotEmpty).length;
    expect(_in(_cell(19), '+${5 - shown} more · 1 daily'), findsOneWidget);
    for (final title in [
      'Alpha',
      'Bravo',
      'Carol',
      'Delta',
      'Echo',
      'Stretch',
    ]) {
      expect(_in(_pane, title), findsOneWidget);
    }
    expect(_in(_pane, '5 pending · 1 done'), findsOneWidget);
    expect(
      tester.widget<Text>(_in(_cell(19), 'Alpha')).style?.decoration,
      TextDecoration.lineThrough,
    );
    // Solo and collaborative markers differ by shape and color.
    Icon marker(String kind) => tester.widget<Icon>(
      _in(_cell(19), find.byKey(ValueKey('marker-$kind'))).first,
    );
    expect(marker('solo').icon, isNot(marker('shared').icon));
    expect(marker('solo').color, isNot(marker('shared').color));
    await app.close(tester);
  });

  testWidgets('habits are listed when filtered to and in a week', (
    tester,
  ) async {
    final app = CalendarApp()..add('Stretch', cadence: TaskCadence.daily);
    await app.pump(tester);
    expect(_in(_cell(19), '1 daily'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Daily Habits'));
    await tester.pumpAndSettle();
    expect(_in(_cell(19), 'Stretch'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'All Tasks'));
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(_in(_cell(19), 'Stretch'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a cell is one target that marks selection and today', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = CalendarApp()
      ..add('Alpha', day: 20)
      ..add('Bravo', day: 20, shared: true);
    await app.pump(tester);
    await tester.tapAt(tester.getBottomRight(_cell(20)) - const Offset(6, 6));
    await tester.pumpAndSettle();
    expect(app.model.calendar.selected, DateTime(2026, 11, 20));
    final node = tester.getSemantics(_cell(20));
    expect(node.label, contains('Friday, November 20, 2026'));
    expect(node.label, contains('Solo / Habit'));
    expect(node.label, contains('Collaborative'));
    expect(node.label, contains('2 tasks'));
    expect(node.flagsCollection.isSelected.toBoolOrNull(), isTrue);
    expect(tester.getSemantics(_cell(17)).label, contains('Today'));
    // More than color: an outline for the selection, a disc for today.
    expect(_in(_cell(20), find.byKey(const ValueKey('selection'))), findsOne);
    expect(
      _in(_cell(17), find.byKey(const ValueKey('selection'))),
      findsNothing,
    );
    expect(_in(_cell(17), find.byKey(const ValueKey('today'))), findsOneWidget);
    // Adjacent dates are selectable.
    await tester.tap(_cell(5, 12));
    await tester.pumpAndSettle();
    expect(app.model.calendar.selected, DateTime(2026, 12, 5));
    expect(tester.getSize(_cell(5, 12)).height, greaterThanOrEqualTo(48));
    semantics.dispose();
    await app.close(tester);
  });

  testWidgets('the pane completes and opens a task and offers its actions', (
    tester,
  ) async {
    final app = CalendarApp()..add('Alpha', minute: 600);
    await app.pump(tester);
    await tester.tap(find.byTooltip('Mark done: Alpha'));
    await tester.pumpAndSettle();
    expect(app.tasks.occurrences[OccurrenceId('occ-Alpha')]!.completed, isTrue);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(_in(_row('Alpha'), find.byTooltip('Task actions')));
    await tester.pumpAndSettle();
    for (final item in [
      'Start focus',
      'Edit task',
      'Postpone to tomorrow',
      'Delete',
    ]) {
      expect(find.text(item), findsOneWidget);
    }
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(_in(_pane, 'Alpha'));
    await tester.pumpAndSettle();
    expect(app.tracking, 1);
    await app.close(tester);
  });

  testWidgets('an entry without a task shows without actions', (tester) async {
    final app = CalendarApp()
      ..loose.add(
        CalendarEntry(
          id: 'x',
          title: 'Imported',
          date: DateTime(2026, 11, 19),
          cadence: CalendarCadence.weekly,
          participantIds: const [],
        ),
      );
    await app.pump(tester);
    expect(_in(_pane, 'Imported'), findsOneWidget);
    expect(_in(_pane, find.byType(IconButton)), findsNothing);
    expect(_in(_cell(19), 'Imported'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('empty, filtered and unavailable days differ', (tester) async {
    final app = CalendarApp()..add('Alpha', day: 20);
    await app.pump(tester);
    expect(
      _in(_pane, 'No tasks for this day. Create a task to begin.'),
      findsOneWidget,
    );
    await tester.tap(_in(_pane, 'Create task'));
    await tester.pumpAndSettle();
    expect(app.created, [LocalDate(2026, 11, 19)]);
    await tester.tap(_cell(20));
    await tester.tap(find.widgetWithText(FilterChip, 'Weekly'));
    await tester.pumpAndSettle();
    expect(
      _in(_pane, 'No entries for this day and these filters.'),
      findsOneWidget,
    );
    await tester.tap(_in(_pane, 'Show all tasks'));
    await tester.pumpAndSettle();
    expect(_in(_pane, 'Alpha'), findsOneWidget);
    app.fails = true;
    await app.model.load();
    await tester.pumpAndSettle();
    expect(
      _in(_pane, 'Calendar data is currently unavailable.'),
      findsOneWidget,
    );
    expect(find.textContaining('pending'), findsNothing);
    app.fails = false;
    await tester.tap(_in(_pane, 'Try again'));
    await tester.pumpAndSettle();
    expect(_in(_pane, 'Alpha'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a grid under 700 px keeps the indicators, day below', (
    tester,
  ) async {
    final app = CalendarApp()..add('Alpha');
    await app.pump(tester, size: const Size(900, 720));
    expect(_cell(19), findsNothing);
    expect(find.byIcon(Icons.circle), findsWidgets);
    expect(find.text('Alpha'), findsOneWidget);
    expect(
      tester.getTopLeft(_pane).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(Card).first).dy),
    );
    await app.close(tester);
  });

  testWidgets('without a pane the day follows the grid of titles', (
    tester,
  ) async {
    final app = CalendarApp()..add('Alpha');
    await app.pump(tester, size: const Size(1100, 720));
    expect(_in(_cell(19), 'Alpha'), findsOneWidget);
    await tester.scrollUntilVisible(
      _in(_pane, 'Alpha'),
      200,
      scrollable: find
          .ancestor(of: _cell(19), matching: find.byType(Scrollable))
          .first,
    );
    await tester.ensureVisible(_in(_pane, 'Alpha'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_pane).dy,
      greaterThanOrEqualTo(
        tester
            .getBottomLeft(
              find.byKey(const ValueKey('day-2026-11-30'), skipOffstage: false),
            )
            .dy,
      ),
    );
    await tester.tap(_in(_pane, 'Alpha'));
    await tester.pumpAndSettle();
    expect(app.tracking, 1);
    await app.close(tester);
  });
}
