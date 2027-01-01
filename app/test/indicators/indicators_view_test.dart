import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';
import 'package:app/ui/indicators/widgets/indicator_grid.dart';
import 'package:app/ui/core/widgets/desktop_header.dart';

import '../desktop/wide_app.dart';
import '../helpers/indicator_panel_fixture.dart';

IndicatorPanel _panel(String name) =>
    IndicatorPanel(id: name, name: name, period: IndicatorPeriod.week);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the wide header leaves 12 pixels after the update time', (
    tester,
  ) async {
    final app = WideApp()
      ..clockTime = DateTime(2026, 12, 26, 14, 32)
      ..panels.items.add(_panel('Overview'));
    await app.pump(tester, size: const Size(1440, 900));
    await app.go(tester, '/indicators');
    final updated = find.textContaining('Updated at');
    final customize = find.widgetWithText(OutlinedButton, 'Customize');
    expect(
      tester.getTopLeft(customize).dx - tester.getTopRight(updated).dx,
      12,
    );
  });

  testWidgets('customizing displays the indicators in a grid', (tester) async {
    final app = WideApp()..panels.items.add(exampleOverview());
    await app.pump(tester, size: const Size(1440, 900));
    await app.go(tester, '/indicators');
    await _tap(tester, find.widgetWithText(OutlinedButton, 'Customize'));
    expect(find.byType(IndicatorGrid), findsWidgets);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.text('Add indicator'), findsOneWidget);
  });

  for (final width in [840.0, 1280.0, 1920.0]) {
    testWidgets('customizing preserves saved grid rows at $width', (
      tester,
    ) async {
      final panel = exampleOverview();
      final app = WideApp()
        ..indicatorCalculator = examplePanelReadings
        ..panels.items.add(panel);
      await app.pump(tester, size: Size(width, 1080));
      await app.go(tester, '/indicators');
      List<Rect> rects() => [
        for (final indicator in panel.indicators)
          tester.getRect(find.byKey(ValueKey(indicator.id))),
      ];
      final saved = rects();
      await _tap(tester, find.widgetWithText(OutlinedButton, 'Customize'));
      final draft = rects();
      for (var i = 0; i < saved.length; i++) {
        expect(draft[i].width, closeTo(saved[i].width, .01));
        for (var j = 0; j < saved.length; j++) {
          expect(draft[i].top == draft[j].top, saved[i].top == saved[j].top);
        }
      }
    });
  }

  testWidgets('first visit offers the five templates without saving', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester, size: const Size(1440, 900));
    await app.go(tester, '/indicators');
    expect(find.text('Choose your first panel'), findsOneWidget);
    for (final name in [
      'Overview',
      'Reading',
      'Focus and study',
      'Goals',
      'Operations',
      'Empty panel',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(app.panels.items, isEmpty);
  });

  testWidgets('using a template persists it and shows the panel', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Use this panel').first);
    expect(app.panels.items.single.name, 'Overview');
    expect(find.text('Choose your first panel'), findsNothing);
    expect(find.text('Overview'), findsOneWidget);
  });

  testWidgets('starting empty creates a panel and opens its editor', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await tester.scrollUntilVisible(
      find.text('Start empty'),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('indicators-templates')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tap(tester, find.text('Start empty'));
    expect(find.text('Customize panel'), findsOneWidget);
    expect(app.panels.items.single.indicators, isEmpty);
  });

  testWidgets('panel and viewed period survive leaving the screen', (
    tester,
  ) async {
    final app = WideApp()
      ..panels.items.addAll([_panel('First'), _panel('Second')]);
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Second'));
    final year = find.byKey(const ValueKey('indicator-period-year'));
    await _tap(tester, year);
    await app.go(tester, '/progress');
    await app.go(tester, '/indicators');
    final button = tester.widget<SegmentedButton<IndicatorPeriod>>(
      find.byType(SegmentedButton<IndicatorPeriod>),
    );
    expect(button.selected, {IndicatorPeriod.year});
    expect(app.panels.items.last.period, IndicatorPeriod.week);
  });

  testWidgets('deleting the last panel asks first and restores the templates', (
    tester,
  ) async {
    final app = WideApp()..panels.items.add(_panel('My panel'));
    await app.pump(tester);
    await app.go(tester, '/indicators');
    Future<void> openDelete() async {
      await _tap(tester, find.byTooltip('Panel options'));
      await _tap(tester, find.text('Delete panel'));
    }

    await openDelete();
    expect(find.text('Delete “My panel”?'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(app.panels.items, hasLength(1));
    await openDelete();
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete panel'));
    expect(find.text('Choose your first panel'), findsOneWidget);
  });

  testWidgets('panel options duplicate an independent panel', (tester) async {
    final app = WideApp()..panels.items.add(_panel('Reading'));
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.byTooltip('Panel options'));
    await _tap(tester, find.text('Duplicate'));
    expect(app.panels.items.map((p) => p.name), ['Reading', 'Reading copy']);
  });

  testWidgets('panel options move the selected panel', (tester) async {
    final app = WideApp()
      ..panels.items.addAll([_panel('First'), _panel('Second')]);
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.byTooltip('Panel options'));
    await _tap(tester, find.text('Move right'));
    expect(app.panels.items.map((p) => p.name), ['Second', 'First']);
  });

  testWidgets('editing actions and Display are available', (tester) async {
    final app = WideApp()..panels.items.add(_panel('My panel'));
    await app.pump(tester);
    await app.go(tester, '/indicators');
    final primary = tester
        .widget<DesktopHeader>(find.byType(DesktopHeader))
        .primaryAction!;
    expect(primary.onPressed, isNotNull);
    expect(primary.showsShortcut, isTrue);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Display'),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Customize'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'removing a tile through its menu saves the remaining indicators',
    (tester) async {
      final app = WideApp()
        ..indicatorCalculator = examplePanelReadings
        ..panels.items.add(exampleOverview());
      await app.pump(tester);
      await app.go(tester, '/indicators');
      await _tap(tester, find.byTooltip('Indicator options').first);
      await _tap(tester, find.text('Remove from panel'));
      expect(app.panels.items.single.indicators, hasLength(6));
      expect(find.text('Completed tasks'), findsNothing);
    },
  );

  testWidgets(
    'a failed refresh keeps the numbers visible and lets the user retry',
    (tester) async {
      var fails = false;
      final app = WideApp()
        ..panels.items.add(exampleOverview())
        ..indicatorCalculator = (input) {
          if (fails) throw StateError('unavailable');
          return examplePanelReadings(input);
        };
      await app.pump(tester);
      await app.go(tester, '/indicators');
      fails = true;
      app.panels.changed.add('overview');
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        find.text(
          'These numbers may be out of date. The latest update did not work.',
        ),
        findsOneWidget,
      );
      expect(find.text('18'), findsOneWidget);
      fails = false;
      await _tap(tester, find.text('Try again'));
      expect(find.text('Try again'), findsNothing);
    },
  );

  testWidgets('loading precedes the first calculated value', (tester) async {
    final pending = Completer<List<IndicatorReading>>();
    final app = WideApp()
      ..panels.items.add(exampleOverview())
      ..indicatorCalculator = (input) => pending.future;
    await app.pump(tester);
    app.container.read(appRouterProvider).go('/indicators');
    await tester.pump();
    await tester.pump();
    final loading = find.byWidgetPredicate(
      (widget) =>
          widget is CircularProgressIndicator &&
          widget.semanticsLabel == 'Loading indicators',
    );
    expect(loading, findsOneWidget);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(loading, findsNothing);
  });

  testWidgets('all 30 panel choices remain reachable in compact layout', (
    tester,
  ) async {
    final app = WideApp()
      ..panels.items.addAll([
        for (var index = 0; index < 30; index++)
          _panel('Panel choice ${index + 1}'),
      ]);
    await app.pump(tester, size: const Size(320, 640), scale: 2);
    await app.go(tester, '/indicators');
    final last = find.text('Panel choice 30');
    await tester.scrollUntilVisible(
      last,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('indicators-panel')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tap(tester, last);
    final selected = find.ancestor(
      of: last,
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(selected, findsOneWidget);
  });

  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    testWidgets(
      'the compact title keeps the profile beside Display at ${size.width}',
      (tester) async {
        final app = WideApp()..panels.items.add(_panel('My panel'));
        await app.pump(tester, size: size, scale: size.width == 320 ? 2 : 1);
        await app.go(tester, '/indicators');
        expect(find.byTooltip('Display').hitTestable(), findsOneWidget);
        expect(find.byType(ProfileAvatar).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
