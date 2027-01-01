import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';

import '../desktop/wide_app.dart';
import '../helpers/indicator_panel_fixture.dart';

/// Two panels, so the switcher has somewhere to go.
Future<WideApp> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
}) async {
  final app = WideApp()
    ..indicatorCalculator = examplePanelReadings
    ..panels.items.addAll([
      exampleOverview(),
      IndicatorPanel(
        id: 'second',
        name: 'Second',
        period: IndicatorPeriod.week,
      ),
    ]);
  await app.pump(tester, size: size);
  await app.go(tester, '/indicators');
  return app;
}

/// What the focused control says about itself.
String _focused() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return '';
  String? name;
  void visit(Element element) {
    name ??= switch (element.widget) {
      Text(:final data?) => data,
      Tooltip(:final message?) => message,
      _ => null,
    };
    element.visitChildren(visit);
  }

  // An icon button's tooltip is around its focus, not inside it.
  context.visitAncestorElements((element) {
    if (element.widget case IconButton(:final tooltip?)) name = tooltip;
    if (element.widget case PopupMenuButton(:final tooltip?)) name = tooltip;
    return element.widget is! IconButton && element.widget is! PopupMenuButton;
  });
  if (name == null) visit(context as Element);
  return name ?? '';
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// The controls Tab goes through until it comes back to where it started.
Future<List<String>> _tabStops(WidgetTester tester) async {
  final seen = <FocusNode>{};
  final stops = <String>[];
  while (true) {
    await _key(tester, LogicalKeyboardKey.tab);
    if (!seen.add(FocusManager.instance.primaryFocus!)) return stops;
    stops.add(_focused());
  }
}

Future<void> _tabTo(WidgetTester tester, String name) async {
  for (var step = 0; step < 80; step++) {
    await _key(tester, LogicalKeyboardKey.tab);
    if (_focused() == name) return;
  }
  fail('Tab never reached $name');
}

/// Reaches [name] by Tab and presses Enter.
Future<void> _press(WidgetTester tester, String name) async {
  await _tabTo(tester, name);
  await _key(tester, LogicalKeyboardKey.enter);
}

Future<void> _escape(WidgetTester tester) =>
    _key(tester, LogicalKeyboardKey.escape);

Future<void> _removeCompleted(WidgetTester tester) async {
  await _press(tester, 'Options for Completed tasks');
  for (var i = 0; i < 4 && _focused() != 'Remove'; i++) {
    await _key(tester, LogicalKeyboardKey.arrowDown);
  }
  expect(_focused(), 'Remove');
  await _key(tester, LogicalKeyboardKey.enter);
}

void main() {
  testWidgets('Tab goes from the header to the switcher, menus and tiles', (
    tester,
  ) async {
    await _open(tester);
    final stops = await _tabStops(tester);
    final from = stops.indexOf('Day');
    expect(stops.sublist(from), [
      'Day',
      'Week',
      'Month',
      'Quarter',
      'Year',
      'Display',
      'Open notifications',
      'New panel',
      'Overview',
      'Second',
      'Previous week',
      'Customize',
      'Panel options',
      // Each tile, then its menu, then the entries of a ranking.
      for (final title in [
        'Completed tasks',
        'Completion rate',
        'Tracked time',
        'Active days',
        'Tracked time over the week',
        'Completed tasks by type',
      ]) ...[title, 'Indicator options'],
      'Work',
      'Book',
      'Study',
      'General',
      'Gym',
      'Goals reached',
      'Indicator options',
    ]);
  });

  testWidgets('the focused panel choice is outlined', (tester) async {
    await _open(tester);
    await _tabTo(tester, 'Overview');
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('indicator-panel-overview')),
            matching: find.byType(Material),
          )
          .first,
    );
    final shape = material.shape! as OutlinedBorder;
    expect(shape.side.width, 2);
    expect(shape.side.style, BorderStyle.solid);
  });

  testWidgets('Tab goes through New panel column by column', (tester) async {
    await _open(tester);
    await _press(tester, 'New panel');
    // The name field has no words of its own.
    expect(await _tabStops(tester), [
      'Close',
      'Overview',
      '',
      'Cancel',
      'Create panel',
    ]);
  });

  testWidgets('Tab goes through the header before the tile controls', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Customize');
    final stops = await _tabStops(tester);
    expect(
      stops,
      containsAllInOrder(<String>[
        'Cancel',
        'Save panel',
        'Move Completed tasks later',
        'Edit Completed tasks',
        'Add indicator',
      ]),
    );
    expect(stops.skip(stops.indexOf('Options for Completed tasks')).take(4), [
      'Options for Completed tasks',
      'Move Completed tasks later',
      'Make Completed tasks wide',
      'Edit Completed tasks',
    ]);
    expect(stops.last, 'Add indicator');
  });

  testWidgets('Tab goes down Add indicator', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Add indicator');
    expect(await _tabStops(tester), [
      'Close',
      'Completed tasks',
      'Everything',
      'Same as the panel',
      'Number',
      'Small',
      '',
      'Cancel',
      'Add to panel',
    ]);
  });

  testWidgets('New panel closes with Escape back to its button', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'New panel');
    expect(find.byType(Dialog), findsOneWidget);
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(_focused(), 'New panel');
  });

  testWidgets('Customize closes with Escape back to its button', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(_focused(), 'Customize');
  });

  testWidgets('saving Customize returns to its button', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Save panel');
    expect(find.byType(Dialog), findsNothing);
    expect(_focused(), 'Customize');
  });

  testWidgets('each Escape closes only the layer on top', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Add indicator');
    expect(find.byType(Dialog), findsOneWidget);
    // The open menu is the top layer.
    await _press(tester, 'Completed tasks');
    final options = find.text('Sessions');
    expect(options, findsOneWidget);
    await _escape(tester);
    expect(options, findsNothing);
    expect(find.byType(Dialog), findsOneWidget);
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(_focused(), 'Add indicator');
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('Escape on the discard question keeps editing', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _removeCompleted(tester);
    await _escape(tester);
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await _escape(tester);
    expect(find.text('Discard unsaved changes?'), findsNothing);
    expect(find.text('Customize panel'), findsOneWidget);
  });

  testWidgets('removing a row moves the focus to the next one', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _removeCompleted(tester);
    expect(_focused(), 'Options for Completion rate');
    await _escape(tester);
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
  });

  testWidgets('removing the only row moves the focus to Add indicator', (
    tester,
  ) async {
    final app = await _open(tester);
    app.panels.items[0] = IndicatorPanel(
      id: 'overview',
      name: 'Overview',
      period: IndicatorPeriod.week,
      indicators: [exampleOverview().indicators.first],
    );
    app.panels.changed.add('overview');
    await tester.pumpAndSettle();
    await _press(tester, 'Customize');
    await _removeCompleted(tester);
    expect(_focused(), 'Add indicator');
  });

  testWidgets('a row moved to the top keeps the focus to move back', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Move Completion rate earlier');
    expect(_focused(), 'Move Completion rate later');
    await _escape(tester);
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
  });

  testWidgets('a row moved to the bottom keeps the focus to move back', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Move Completed tasks later');
    for (var i = 1; i < 6; i++) {
      await _key(tester, LogicalKeyboardKey.enter);
    }
    expect(_focused(), 'Move Completed tasks earlier');
  });

  testWidgets('Escape still closes a dialog after Reload is gone', (
    tester,
  ) async {
    final app = await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Move Completed tasks later');
    final panel = app.panels.items.first;
    app.panels.items[0] = IndicatorPanel(
      id: panel.id,
      revision: panel.revision + 1,
      name: 'Elsewhere',
      period: panel.period,
      indicators: panel.indicators,
    );
    await _press(tester, 'Save panel');
    await _press(tester, 'Reload');
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('a row editor returns to its Edit button', (tester) async {
    await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Edit Completed tasks');
    expect(find.byType(Dialog), findsOneWidget);
    await _escape(tester);
    expect(_focused(), 'Edit Completed tasks');
  });

  testWidgets('a tile menu closes with Escape back to its button', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Indicator options');
    await _escape(tester);
    expect(find.text('Edit indicator'), findsNothing);
    expect(_focused(), 'Indicator options');
  });

  for (final save in [false, true]) {
    testWidgets('a tile editor returns to its menu (saved: $save)', (
      tester,
    ) async {
      await _open(tester);
      await _press(tester, 'Indicator options');
      await _press(tester, 'Edit indicator');
      expect(find.byType(Dialog), findsOneWidget);
      if (save) {
        await _press(tester, 'Save indicator');
      } else {
        await _escape(tester);
      }
      expect(find.byType(Dialog), findsNothing);
      expect(_focused(), 'Indicator options');
    });
  }

  for (final (item, shown) in [
    ('Delete panel', 'Delete “Overview”?'),
    ('Customize', 'Customize panel'),
  ]) {
    testWidgets('$item from the panel menu returns to the menu', (
      tester,
    ) async {
      await _open(tester);
      await _press(tester, 'Panel options');
      await _tabTo(tester, item);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(find.text(shown), findsOneWidget);
      await _escape(tester);
      expect(find.text(shown), findsNothing);
      expect(_focused(), 'Panel options');
    });
  }

  testWidgets('the compact New panel entry returns to the panel menu', (
    tester,
  ) async {
    await _open(tester, size: const Size(390, 844));
    await _press(tester, 'Panel options');
    await _press(tester, 'New panel');
    await _escape(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(_focused(), 'Panel options');
  });

  testWidgets('Move down keeps the focus on the indicator it moves', (
    tester,
  ) async {
    final app = await _open(tester);
    await _press(tester, 'Customize');
    await _press(tester, 'Move Completed tasks later');
    await _key(tester, LogicalKeyboardKey.enter);
    await _press(tester, 'Save panel');
    expect(
      app.panels.items.first.indicators[2].measure,
      IndicatorMeasure.completedTasks,
    );
  });
}
