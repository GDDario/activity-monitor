import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/value_objects/subtask_id.dart';

import 'focus_app.dart';

final _ring = find.byType(CircularProgressIndicator);
final _back = find.widgetWithText(TextButton, 'Back, keep session');
final _record = find.text('Record progress');
final _end = find.widgetWithText(TextButton, 'End session');
final _title = find.text('Plan the week');

void main() {
  testWidgets('the header names the way back and the two session actions', (
    tester,
  ) async {
    await FocusApp().open(tester);
    final back = tester.getRect(_back);
    final record = tester.getRect(_record);
    final end = tester.getRect(_end);
    expect(back.left, lessThan(48));
    expect(end.right, greaterThan(1280 - 48));
    expect(record.right, lessThan(end.left));
    expect(record.center.dy, closeTo(back.center.dy, 1));
    expect(back.bottom, lessThan(tester.getRect(_ring).top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the timer and the task sit side by side, centered', (
    tester,
  ) async {
    await FocusApp().open(tester);
    final ring = tester.getRect(_ring);
    final title = tester.getRect(_title);
    final step = tester.getRect(find.byType(CheckboxListTile));
    expect(ring.width, 420);
    expect(title.left, greaterThan(ring.right));
    expect(find.text(focusNotes), findsOneWidget);
    expect(step.width, 380);
    expect(ring.left, closeTo(1280 - step.right, 1));
    // The whole session fits the window.
    expect(tester.getRect(find.text('Begin focus')).bottom, lessThan(720));
  });

  testWidgets('the dial is filled without a circle primitive', (tester) async {
    await FocusApp().open(tester);
    final fill = find.byKey(const ValueKey('dial-fill'));
    expect(tester.getSize(fill), const Size.square(420));
    expect(
      tester.renderObject(fill),
      paints..path(
        includes: const [Offset(210, 210), Offset(210, 2), Offset(2, 210)],
        excludes: const [Offset(20, 20), Offset(400, 20), Offset(400, 400)],
      ),
    );
    expect(tester.renderObject(fill), isNot(paints..circle()));
  });

  testWidgets('they stack when they do not fit', (tester) async {
    await FocusApp().open(tester, size: const Size(840, 600));
    expect(
      tester.getRect(_title).top,
      greaterThan(tester.getRect(_ring).bottom),
    );
    expect(tester.getRect(find.text('Begin focus')).bottom, lessThan(600));
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a session for a task alone has no notes or steps', (
    tester,
  ) async {
    await FocusApp().open(tester, taskOnly: true);
    expect(_title, findsOneWidget);
    expect(find.text('Steps'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(
      tester.getRect(_title).left,
      greaterThan(tester.getRect(_ring).right),
    );
  });

  testWidgets('running, paused, break and steps work as before', (
    tester,
  ) async {
    final focus = FocusApp();
    await focus.open(tester);
    await tester.tap(find.text('Begin focus'));
    await tester.pump();
    focus.now = focus.now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);
    expect(find.text('SESSION ACTIVE'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION PAUSED'), findsOneWidget);
    await tester.tap(find.text('Break 5'));
    await tester.pumpAndSettle();
    expect(find.text('SHORT BREAK'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(focus.harness.checked, [(SubtaskId('review'), true)]);
  });

  testWidgets('crossing 840 px keeps the session and the open editor', (
    tester,
  ) async {
    final focus = FocusApp();
    await focus.open(tester);
    await tester.tap(find.text('Begin focus'));
    await tester.pump();
    await tester.tap(_record);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'draft');
    for (final size in const [Size(800, 900), Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('draft'), findsOneWidget);
      expect(focus.model.session!.isRunning, isTrue);
      expect(tester.takeException(), isNull);
    }
    expect(focus.recorded, 1);
  });

  testWidgets('Back keeps the session and End session removes it', (
    tester,
  ) async {
    final focus = FocusApp();
    await focus.open(tester);
    await tester.tap(_back);
    await tester.pumpAndSettle();
    expect(focus.model.session, isNotNull);
    expect(_title, findsNothing);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(_end);
    await tester.pumpAndSettle();
    expect(focus.model.session, isNull);
    expect(_title, findsNothing);
  });

  testWidgets('an ended session says so', (tester) async {
    await FocusApp().open(tester, start: false);
    expect(find.text('This session has ended.'), findsOneWidget);
    expect(find.byType(CloseButton), findsOneWidget);
  });
}
