import 'package:material_ui/material_ui.dart' hide DayPeriod;
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/dashboard/widgets/desktop_task_pane.dart';

import 'fonts.dart';
import 'today_app.dart';

final _book = builtinTaskTypes().singleWhere((t) => t.icon == 'book');

/// A book task with five sessions, the three metrics of its type and long
/// enough notes to show how a row grows.
TodayApp _reading() {
  final app = TodayApp()..weeklyGoal = true;
  app.add('Read two chapters', minute: 1050, period: DayPeriod.evening);
  app.details['Read two chapters'] = TrackingDetail(
    id: 'Read two chapters',
    title: 'Read two chapters',
    revision: 0,
    setup: TrackingSetup(
      type: _book,
      values: {'totalPages': 320, 'startingPage': 121},
      mainMetric: 'currentPage',
    ),
    logs: [
      for (final (day, page) in [
        (8, 136),
        (10, 158),
        (12, 178),
        (14, 194),
        (16, 212),
      ])
        ActivityLog(
          id: '$day',
          taskId: 'Read two chapters',
          recordedAt: DateTime(2026, 11, day, 18),
          type: _book,
          values: {
            'currentPage': page,
            'duration': 2700,
            if (day == 16) 'sessionNotes': 'Part three begins.',
          },
        ),
    ],
  );
  return app;
}

Future<void> _details(WidgetTester tester, TodayApp app) async {
  await app.pump(tester);
  await tester.tap(find.text('Open progress and history'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the week summary is on the first line at 1280', (tester) async {
    final app = TodayApp()
      ..weeklyGoal = true
      ..add('Plan the week ahead', minute: 630);
    await app.pump(tester);

    expect(
      tester.getTopLeft(find.text('This week')).dy,
      closeTo(tester.getTopLeft(find.text('With companions')).dy, 1),
    );
    expect(
      tester.getTopLeft(find.text('This week')).dy,
      lessThan(tester.getBottomLeft(find.text('Rhythm of the day')).dy + 12),
    );
    await app.close(tester);
  });

  testWidgets('quick add is typed at body size', (tester) async {
    final app = TodayApp();
    await app.pump(tester);

    final field = find.byType(TextField);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).style.fontSize,
      15,
    );
    expect(tester.widget<TextField>(field).decoration!.hintStyle?.fontSize, 15);
    await app.close(tester);
  });

  testWidgets('the last pane actions align with its text', (tester) async {
    final app = TodayApp()..add('Walk', minute: 630);
    await app.pump(tester);

    Finder pane(String text) => find.descendant(
      of: find.byType(DesktopTaskPane),
      matching: find.text(text),
    );
    final left = tester.getTopLeft(pane('Walk')).dx;
    for (final action in ['Open progress and history', 'Delete task']) {
      expect(tester.getTopLeft(pane(action)).dx, closeTo(left, 1));
    }
    await app.close(tester);
  });

  testWidgets('a low priority is named as the editor names it', (tester) async {
    final app = TodayApp()..add('Walk');
    await app.pump(tester);

    expect(
      find.descendant(
        of: find.byType(DesktopTaskPane),
        matching: find.text('Low'),
      ),
      findsOneWidget,
    );
    expect(find.text('None'), findsNothing);
    await app.close(tester);
  });

  testWidgets('the history starts within a 1280 by 720 window', (tester) async {
    final app = _reading();
    await _details(tester, app);

    for (final text in ['Activity history', 'Date']) {
      expect(tester.getBottomLeft(find.text(text)).dy, lessThan(720));
    }
    expect(
      tester.getBottomLeft(find.byTooltip('Edit activity').first).dy,
      lessThanOrEqualTo(720),
    );
    // Its columns fit without scrolling sideways.
    final sideways = tester.state<ScrollableState>(
      find
          .ancestor(of: find.text('Date'), matching: find.byType(Scrollable))
          .first,
    );
    expect(sideways.position.axis, Axis.horizontal);
    expect(sideways.position.maxScrollExtent, 0);
    // The main metric leads, and one without values takes no chart room.
    final history = tester.getTopLeft(find.text('Activity history')).dy;
    expect(
      tester.getTopLeft(find.text('Pages read').first).dy,
      lessThan(history),
    );
    expect(
      tester.getTopLeft(find.text('Reread pages')).dy,
      greaterThan(history),
    );
    expect(tester.takeException(), isNull);
    await app.close(tester);
  });

  testWidgets('durations read as hours and minutes on the page', (
    tester,
  ) async {
    final app = _reading();
    await _details(tester, app);

    // Each session, and the total of the five.
    expect(find.text('45 min'), findsWidgets);
    expect(find.text('3 h 45 min'), findsOneWidget);
    expect(find.textContaining('seconds'), findsNothing);
    expect(find.text('13500'), findsNothing);
    await app.close(tester);
  });

  testWidgets('durations read as hours and minutes for a finished task', (
    tester,
  ) async {
    final app = _reading();
    final d = app.details['Read two chapters']!;
    app.details['Read two chapters'] = TrackingDetail(
      id: d.id,
      title: d.title,
      revision: 0,
      setup: TrackingSetup(
        type: _book,
        values: d.setup.values,
        mainMetric: 'duration',
        target: 36000,
        closures: [TrackingClosure(LocalDate(2026, 11, 17), null)],
      ),
      logs: d.logs,
    );
    await app.pump(tester);
    await tester.tap(find.text('Finished tasks'));
    await tester.pumpAndSettle();

    expect(find.text('3 h 45 min / 10 h'), findsOneWidget);
    expect(find.text('Duration: 45 min'), findsWidgets);
    await app.close(tester);
  });
}
