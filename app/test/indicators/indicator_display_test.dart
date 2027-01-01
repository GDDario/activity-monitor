import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';

import '../desktop/wide_app.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/indicator_panel_fixture.dart';

final _display = find.byKey(const ValueKey('display-indicators'));

WideApp _app({int tiles = 1}) => WideApp()
  ..clockTime = DateTime(2026, 12, 26, 14, 32)
  ..indicatorCalculator = examplePanelReadings
  ..panels.items.add(
    IndicatorPanel(
      id: 'operations',
      name: 'Operations',
      period: IndicatorPeriod.day,
      indicators: [
        for (var i = 0; i < tiles; i++)
          Indicator(
            id: 'indicator-$i',
            name: 'Count ${i + 1}',
            measure: IndicatorMeasure.completedTasks,
            view: IndicatorView.number,
            source: const IndicatorSource.everything(),
          ),
      ],
    ),
  );

Future<void> _open(WidgetTester tester) async {
  await tester.tap(_display);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Display opens a full-window page above the shell', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);

    expect(find.byType(ApplicationShell), findsNothing);
    expect(tester.getSize(find.byType(Scaffold)), const Size(1280, 720));
  });

  testWidgets('Display shows the panel, current date and last update', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester, pt: true);
    await app.go(tester, '/indicators');
    await _open(tester);

    expect(find.text('Operations'), findsOneWidget);
    expect(find.textContaining('26 de dezembro'), findsOneWidget);
    expect(find.text('Atualizado às 14:32'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
  });

  testWidgets('Display uses panel tiles without editing controls', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);

    expect(find.byType(IndicatorTile), findsOneWidget);
    expect(find.byTooltip('Indicator options'), findsNothing);
    expect(find.byTooltip('Panel options'), findsNothing);
    expect(find.text('Customize'), findsNothing);
  });

  testWidgets('Display keeps the period already being viewed', (tester) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    final model = app.container.read(indicatorsViewModelProvider).requireValue;
    model.selectPeriod(IndicatorPeriod.year);
    await tester.pumpAndSettle();
    await _open(tester);

    expect(find.text('16 at this point last year'), findsOneWidget);
  });

  testWidgets('Display shows the selected past period without navigation', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    final model = app.container.read(indicatorsViewModelProvider).requireValue;
    model.previousPeriod();
    await tester.pumpAndSettle();
    await _open(tester);
    expect(find.textContaining('2026'), findsOneWidget);
    expect(find.byTooltip('Previous day'), findsNothing);
    expect(find.text('Back to now'), findsNothing);
  });

  testWidgets('Display updates when activity changes', (tester) async {
    final tracking = FakeLogs();
    addTearDown(tracking.changed.close);
    var value = 8.0;
    final app = _app()
      ..tracking = tracking
      ..indicatorCalculator = (input) async => [
        IndicatorReading(
          indicator: input.indicators.single,
          span: IndicatorSpan(input.viewed, input.today),
          value: value,
        ),
      ];
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);

    value = 12;
    app.clockTime = DateTime(2026, 12, 26, 14, 33);
    tracking.changed.add('task');
    await tester.pumpAndSettle();

    expect(find.text('12'), findsOneWidget);
    expect(find.text('Updated at 2:33 PM'), findsOneWidget);
  });

  testWidgets('Display advances to the new day at midnight', (tester) async {
    final app = _app()..clockTime = DateTime(2026, 12, 26, 23, 59, 30);
    await app.pump(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.detached,
      ),
    );
    await app.go(tester, '/indicators');
    await _open(tester);

    app.clockTime = DateTime(2026, 12, 27);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sunday, December 27'), findsOneWidget);
    expect(find.text('Updated at 12:00 AM'), findsOneWidget);
  });

  testWidgets('Escape closes Display and restores focus to its button', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(ApplicationShell), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(_display).focusNode!.hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets(
    'the compact Close button is reachable and returns to the panel',
    (tester) async {
      final app = _app();
      await app.pump(tester, size: const Size(390, 844));
      await app.go(tester, '/indicators');
      await _open(tester);

      final close = find.byTooltip('Close');
      expect(tester.getSize(close).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(close);
      await tester.pumpAndSettle();

      expect(
        tester.widget<IconButton>(_display).focusNode!.hasPrimaryFocus,
        isTrue,
      );
    },
  );

  testWidgets('a tall panel scrolls by keyboard', (tester) async {
    final app = _app(tiles: 16);
    await app.pump(
      tester,
      size: const Size(320, 640),
      scale: 2,
      pt: true,
      dark: true,
    );
    await app.go(tester, '/indicators');
    await _open(tester);

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short panel fills the available height', (tester) async {
    final app = _app();
    await app.pump(tester, size: const Size(1920, 1080));
    await app.go(tester, '/indicators');
    await _open(tester);

    final tile = find.byType(IndicatorTile);
    expect(tester.getBottomLeft(tile).dy, closeTo(1032, 4));
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .maxScrollExtent,
      0,
    );
  });

  testWidgets('a failed update keeps the last figures and offers a retry', (
    tester,
  ) async {
    final app = _app();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);

    app.panels.failure = 'storageUnavailable';
    app.panels.changed.add('operations');
    await tester.pumpAndSettle();

    expect(find.text('18'), findsOneWidget);
    expect(find.text('Updated at 2:32 PM'), findsOneWidget);
    expect(find.textContaining('may be out of date'), findsOneWidget);
    app.panels.failure = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('may be out of date'), findsNothing);
  });

  testWidgets('deleting the displayed panel closes its route', (tester) async {
    final app = _app()..panels.items.add(exampleOverview());
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _open(tester);

    await app.panels.deletePanel('operations', 0);
    await tester.pumpAndSettle();

    expect(find.byType(ApplicationShell), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
  });
}
