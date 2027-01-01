import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../desktop/wide_app.dart';
import '../helpers/indicator_panel_fixture.dart';

Future<WideApp> _open(WidgetTester tester, {Size? size}) async {
  final app = WideApp()
    ..indicatorCalculator = examplePanelReadings
    ..panels.items.add(exampleOverview());
  size == null ? await app.pump(tester) : await app.pump(tester, size: size);
  await app.go(tester, '/indicators');
  return app;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _expectAnnounced(WidgetTester tester, String message) => expect(
  tester.getSemantics(find.text(message)),
  isSemantics(isLiveRegion: true),
);

const _outdated =
    'These numbers may be out of date. The latest update did not work.';

void main() {
  for (final display in [false, true]) {
    testWidgets('a failed update is announced (display: $display)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await _open(tester);
      if (display) {
        await _tap(tester, find.byKey(const ValueKey('display-indicators')));
      }
      app.panels.failure = 'storageUnavailable';
      app.panels.changed.add('overview');
      await tester.pumpAndSettle();
      _expectAnnounced(tester, _outdated);
      semantics.dispose();
    });
  }

  testWidgets('a failed panel action is announced', (tester) async {
    final semantics = tester.ensureSemantics();
    // Wide enough for the options to be in the first row, without scrolling.
    final app = await _open(tester, size: const Size(1440, 900));
    app.panels.failure = 'storageUnavailable';
    await _tap(tester, find.byTooltip('Panel options'));
    await _tap(tester, find.text('Duplicate'));
    _expectAnnounced(tester, 'Could not save the change. Try again.');
    semantics.dispose();
  });

  testWidgets('a failed save of a panel is announced', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Move Completed tasks later'));
    app.panels.failure = 'storageUnavailable';
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    _expectAnnounced(tester, 'Could not save the change. Try again.');
    semantics.dispose();
  });

  testWidgets('tile menu actions name the indicator to screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Options for Completed tasks'));
    expect(find.text('Move to last'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Move Completed tasks to last'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Remove Completed tasks'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a failed save of an indicator is announced', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    await _tap(tester, find.byTooltip('Indicator options').first);
    await _tap(tester, find.text('Edit indicator'));
    await tester.enterText(find.byType(TextFormField), 'Done');
    app.panels.failure = 'storageUnavailable';
    await _tap(tester, find.widgetWithText(FilledButton, 'Save indicator'));
    _expectAnnounced(tester, 'Could not save the change. Try again.');
    semantics.dispose();
  });
}
