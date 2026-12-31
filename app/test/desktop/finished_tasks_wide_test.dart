import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/widgets/desktop_sidebar.dart';

import 'tracking_pages_fake.dart';
import 'wide_app.dart';

Finder get _pane => find.byKey(const ValueKey('finished-pane'));
Finder _row(String id) => find.byKey(ValueKey('finished-row-$id'));
Finder _inPane(Finder finder) => find.descendant(of: _pane, matching: finder);
Finder _inRow(String id, Finder finder) =>
    find.descendant(of: _row(id), matching: finder);
Finder _entry(String label) => find.descendant(
  of: find.byType(DesktopSidebar),
  matching: find.text(label),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

TrackingPagesFake _tasks() => TrackingPagesFake()
  ..addFinished('a', 'Atlas', days: [9, 14])
  ..addFinished('b', 'Bestiary');

Future<(WideApp, TrackingPagesFake)> _open(
  WidgetTester tester, {
  TrackingPagesFake? fake,
  Size size = const Size(1280, 720),
}) async {
  fake ??= _tasks();
  final app = WideApp()..tracking = fake;
  await app.pump(tester, size: size);
  await app.go(tester, '/finished-tasks');
  return (app, fake);
}

void main() {
  testWidgets('the pane follows the same changes as the list', (tester) async {
    final (_, fake) = await _open(tester);
    final reading = Completer<void>();
    fake.held = reading;

    fake.addFinished('a', 'Atlas', days: [9, 14, 20]);
    fake.changed.add('a');
    await tester.pump();
    // Nothing flashes while it reads.
    expect(_inPane(find.text('140 / 248')), findsOneWidget);
    expect(_inPane(find.byType(LinearProgressIndicator)), findsNothing);
    reading.complete();
    fake.held = null;
    await tester.pumpAndSettle();

    expect(_inRow('a', find.text('Nov 20, 2026')), findsOneWidget);
    expect(_inPane(find.text('Nov 20, 2026')), findsWidgets);
    expect(_inPane(find.text('200 / 248')), findsOneWidget);
    expect(_inPane(find.text('Current page: 200')), findsOneWidget);
  });

  for (final fails in [false, true]) {
    testWidgets('Reopen confirmed after the window narrowed still happens'
        '${fails ? ', or says why not' : ''}', (tester) async {
      final semantics = tester.ensureSemantics();
      final (_, fake) = await _open(tester);
      fake.conflict = fails;
      await _tap(tester, _inPane(find.text('Reopen task')));

      tester.view.physicalSize = const Size(700, 600);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_pane, findsNothing);
      expect(find.text('Reopen this task?'), findsOneWidget);
      await _tap(tester, find.byType(FilledButton));

      if (fails) {
        expect(_row('a'), findsOneWidget);
        expect(
          find.text('This changed. Reload before trying again.'),
          findsOneWidget,
        );
      } else {
        expect(fake.reopened, ['a']);
        expect(_row('a'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('is a destination listing type and last activity', (
    tester,
  ) async {
    final app = WideApp()..tracking = _tasks();
    await app.pump(tester);

    await _tap(tester, _entry('Finished tasks'));

    expect(app.path, '/finished-tasks');
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Everything you brought to a close'), findsOneWidget);
    expect(_inRow('a', find.text('Book')), findsOneWidget);
    expect(_inRow('a', find.text('Nov 14, 2026')), findsOneWidget);
    expect(_inRow('b', find.text('No activity yet')), findsOneWidget);
    // The first task is selected, with its details beside the list.
    expect(_inPane(find.text('Atlas')), findsOneWidget);
    expect(_inPane(find.text('140 / 248')), findsOneWidget);
    expect(_inPane(find.text('Current page: 140')), findsOneWidget);
    expect(_inPane(find.text('Current page: 90')), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('selecting another task shows it in the pane', (tester) async {
    await _open(tester);

    await _tap(tester, _inRow('b', find.text('Bestiary')));

    expect(_inPane(find.text('Bestiary')), findsOneWidget);
    expect(_inPane(find.text('No activity recorded yet.')), findsOneWidget);
  });

  testWidgets('Reopen asks, then the task leaves and its history is kept', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);

    await _tap(tester, _inPane(find.text('Reopen task')));
    expect(find.text('Reopen this task?'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(fake.reopened, isEmpty);

    await _tap(tester, _inPane(find.text('Reopen task')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Reopen task'));

    expect(fake.reopened, ['a']);
    expect(_row('a'), findsNothing);
    expect(_inPane(find.text('Bestiary')), findsOneWidget);
    expect(fake.details['a']!.logs, hasLength(2));
  });

  testWidgets('a failed reopen keeps the task and says why', (tester) async {
    final (_, fake) = await _open(tester);
    fake.conflict = true;

    await _tap(tester, _inPane(find.text('Reopen task')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Reopen task'));

    expect(_row('a'), findsOneWidget);
    expect(
      _inPane(find.text('This changed. Reload before trying again.')),
      findsOneWidget,
    );
  });

  testWidgets('Open details opens the page and reloads on return', (
    tester,
  ) async {
    final (app, fake) = await _open(tester);

    await _tap(tester, _inPane(find.text('Open details')));
    expect(find.byTooltip('Back'), findsOneWidget);
    fake.addFinished('a', 'Atlas, revised', days: [20]);
    await _tap(tester, find.byTooltip('Back'));

    expect(app.path, '/finished-tasks');
    expect(_inRow('a', find.text('Nov 20, 2026')), findsOneWidget);
    expect(_inPane(find.text('Atlas, revised')), findsOneWidget);
    expect(_inPane(find.text('Current page: 200')), findsOneWidget);
  });

  testWidgets('without room for a pane, selecting opens the details', (
    tester,
  ) async {
    await _open(tester, size: const Size(840, 600));
    expect(_pane, findsNothing);

    await _tap(tester, _inRow('b', find.text('Bestiary')));

    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Bestiary'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the selection survives narrowing and widening', (tester) async {
    await _open(tester);
    await _tap(tester, _inRow('b', find.text('Bestiary')));

    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSidebar), findsNothing);
    expect(find.byType(BottomAppBar), findsOneWidget);
    expect(_pane, findsNothing);
    expect(_row('b'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(_inPane(find.text('Bestiary')), findsOneWidget);
  });

  testWidgets('says when there is nothing finished', (tester) async {
    await _open(tester, fake: TrackingPagesFake());
    expect(find.text('No finished tasks.'), findsOneWidget);
    expect(_pane, findsNothing);
  });

  testWidgets('unavailable tasks say so and can be tried again', (
    tester,
  ) async {
    final (_, fake) = await _open(tester, fake: _tasks()..unavailable = true);
    expect(find.text('Could not load your finished tasks.'), findsOneWidget);
    expect(find.text('No finished tasks.'), findsNothing);

    fake.unavailable = false;
    await _tap(tester, find.text('Try again'));

    expect(_row('a'), findsOneWidget);
  });
}
