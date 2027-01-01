import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/ui/indicators/views/panel_customize_view.dart';
import 'package:app/ui/indicators/widgets/indicator_drag_handle.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';

import '../desktop/wide_app.dart';
import '../helpers/indicator_panel_fixture.dart';

Future<WideApp> _open(
  WidgetTester tester,
  Size size, {
  Completer<void>? saveGate,
}) async {
  final app = WideApp()
    ..indicatorCalculator = examplePanelReadings
    ..panels.items.add(
      IndicatorPanel(
        id: 'panel',
        name: 'Panel',
        period: IndicatorPeriod.week,
        indicators: [
          for (var i = 0; i < 7; i++)
            Indicator(
              id: '$i',
              name: 'Tile $i',
              measure: IndicatorMeasure.completedTasks,
              source: const IndicatorSource.everything(),
              view: IndicatorView.number,
              wide: i == 4,
            ),
        ],
      ),
    );
  app.panels.saveGate = saveGate;
  await app.pump(tester, size: size);
  await app.go(tester, '/indicators');
  if (size.width < 840) {
    await tester.tap(find.byTooltip('Panel options'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Customize'));
  await tester.pumpAndSettle();
  return app;
}

Finder _handle(int index) => find.byTooltip('Drag Tile $index');

Future<TestGesture> _start(
  WidgetTester tester,
  int index,
  PointerDeviceKind kind,
) async {
  await tester.ensureVisible(_handle(index));
  await tester.pumpAndSettle();
  final gesture = await tester.startGesture(
    tester.getCenter(_handle(index)),
    kind: kind,
  );
  if (kind != PointerDeviceKind.mouse) {
    await tester.pump(const Duration(milliseconds: 600));
  }
  return gesture;
}

void main() {
  testWidgets('mouse moves the seventh tile, saving only on request', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester, const Size(1280, 720));
    final drag = await _start(tester, 6, PointerDeviceKind.mouse);
    await tester.ensureVisible(_handle(0));
    await tester.pump();
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    expect(app.panels.items.single.indicators.first.id, '0');
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      tester.takeAnnouncements(),
      contains(isAccessibilityAnnouncement('Position 1 of 7')),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save panel'));
    await tester.pumpAndSettle();
    expect(app.panels.items.single.indicators.first.id, '6');
    semantics.dispose();
  });

  testWidgets('Escape cancels a drag without closing or dirtying the draft', (
    tester,
  ) async {
    final app = await _open(tester, const Size(1280, 720));
    final drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsNothing);
    expect(find.text('Discard unsaved changes?'), findsNothing);
    expect(app.panels.items.single.indicators.first.id, '0');
  });

  testWidgets('touch fling on a tile scrolls without dragging', (tester) async {
    await _open(tester, const Size(390, 844));
    final before = tester.getTopLeft(_handle(0)).dy;
    await tester.fling(_handle(0), const Offset(0, -400), 1000);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_handle(0)).dy, lessThan(before));
    expect(find.byType(IndicatorDragFeedback), findsNothing);
    expect(find.text('Customize panel'), findsOneWidget);
  });

  testWidgets('a drop outside and Back cancel without changing the order', (
    tester,
  ) async {
    final app = await _open(tester, const Size(1280, 720));
    var drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(const Offset(2, 2));
    await drag.up();
    await tester.pumpAndSettle();
    drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsNothing);
    expect(find.text('Discard unsaved changes?'), findsNothing);
    expect(app.panels.items.single.indicators.map((i) => i.id), [
      '0',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
    ]);
  });

  testWidgets('long press scrolls from a later tile to the first', (
    tester,
  ) async {
    final app = await _open(tester, const Size(390, 844));
    final drag = await _start(tester, 6, PointerDeviceKind.touch);
    final scroll = find
        .ancestor(of: _handle(6), matching: find.byType(SingleChildScrollView))
        .first;
    await drag.moveTo(Offset(195, tester.getTopLeft(scroll).dy + 10));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump();
    await drag.moveTo(tester.getCenter(_handle(0)));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save panel'));
    await tester.pumpAndSettle();
    expect(app.panels.items.single.indicators.first.id, '6');
  });

  testWidgets('dropping in the same position leaves the draft clean', (
    tester,
  ) async {
    final app = await _open(tester, const Size(1280, 720));
    final drag = await _start(tester, 1, PointerDeviceKind.mouse);
    final tile = find.byKey(const ValueKey('1'));
    await drag.moveTo(tester.getCenter(tile));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsNothing);
    expect(find.text('Discard unsaved changes?'), findsNothing);
    expect(app.panels.items.single.indicators[1].id, '1');
  });

  testWidgets('wide tile between small tiles keeps its rows after saving', (
    tester,
  ) async {
    final app = await _open(tester, const Size(1280, 720));
    final drag = await _start(tester, 4, PointerDeviceKind.mouse);
    await tester.ensureVisible(_handle(0));
    await tester.pump();
    final first = tester.getRect(find.byKey(const ValueKey('0')));
    await drag.moveTo(Offset(first.right - 10, first.center.dy));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    final draftRows = <String, double>{
      for (var i = 0; i < 7; i++)
        '$i': tester.getTopLeft(find.byKey(ValueKey('$i'))).dy,
    };
    expect(app.panels.items.single.indicators[1].id, '1');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save panel'));
    await tester.pumpAndSettle();
    expect(app.panels.items.single.indicators[1].id, '4');
    final savedRows = <String, double>{
      for (var i = 0; i < 7; i++)
        '$i': tester.getTopLeft(find.byKey(ValueKey('$i'))).dy,
    };
    for (var i = 0; i < 7; i++) {
      for (var j = 0; j < 7; j++) {
        expect(
          draftRows['$i'] == draftRows['$j'],
          savedRows['$i'] == savedRows['$j'],
        );
      }
    }
  });

  testWidgets('pointer cancellation and a changing draft cancel the drag', (
    tester,
  ) async {
    final app = await _open(tester, const Size(1280, 720));
    var drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(app.panels.items.single.indicators.first.id, '0');
    drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    tester
        .widget<PanelCustomizeView>(find.byType(PanelCustomizeView))
        .model
        .remove('1');
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    final model = tester
        .widget<PanelCustomizeView>(find.byType(PanelCustomizeView))
        .model;
    expect(model.indicators.map((i) => i.id), ['0', '2', '3', '4', '5', '6']);
    expect(app.panels.items.single.indicators, hasLength(7));
  });

  testWidgets('leaving the editor during a drag is safe', (tester) async {
    final app = await _open(tester, const Size(1280, 720));
    final drag = await _start(tester, 1, PointerDeviceKind.mouse);
    await drag.moveTo(tester.getTopLeft(_handle(0)));
    await tester.pump();
    expect(find.byType(IndicatorDragFeedback), findsOneWidget);
    Navigator.of(tester.element(find.byType(PanelCustomizeView))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(PanelCustomizeView), findsNothing);
    expect(find.byType(IndicatorDragFeedback), findsNothing);
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(app.panels.items.single.indicators.first.id, '0');
  });

  testWidgets('drag handles are disabled while the model is busy', (
    tester,
  ) async {
    final gate = Completer<void>();
    await _open(tester, const Size(1280, 720), saveGate: gate);
    await tester.tap(find.widgetWithText(FilledButton, 'Save panel'));
    await tester.pump();
    expect(
      tester
          .widgetList<IndicatorDragHandle>(find.byType(IndicatorDragHandle))
          .every((handle) => !handle.enabled),
      isTrue,
    );
    gate.complete();
    await tester.pumpAndSettle();
  });
}
