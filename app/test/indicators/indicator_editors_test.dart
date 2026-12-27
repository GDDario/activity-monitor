import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';

import '../desktop/wide_app.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/indicator_panel_fixture.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder get _dialog => find.byType(Dialog);
Finder _inDialog(Finder matching) =>
    find.descendant(of: _dialog.last, matching: matching);

Future<WideApp> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  bool pt = false,
  bool dark = false,
  double scale = 1,
}) async {
  final app = WideApp()..panels.items.add(exampleOverview());
  await app.pump(tester, size: size, pt: pt, dark: dark, scale: scale);
  await app.go(tester, '/indicators');
  return app;
}

void main() {
  testWidgets('Ctrl+N creates a named panel independently from the template', (
    tester,
  ) async {
    final app = await _open(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await _tap(tester, _inDialog(find.text('Reading')));
    expect(_inDialog(find.text('Pages by book')), findsOneWidget);
    await tester.enterText(_inDialog(find.byType(TextFormField)), 'My reading');
    await _tap(tester, find.widgetWithText(FilledButton, 'Create panel'));
    expect(app.panels.items.last.name, 'My reading');
  });

  testWidgets('creating an empty panel opens Customize', (tester) async {
    final app = await _open(tester);
    await _tap(tester, find.text('New panel'));
    await _tap(tester, _inDialog(find.text('Empty panel')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Create panel'));
    expect(find.text('Customize panel'), findsOneWidget);
    expect(app.panels.items.last.indicators, isEmpty);
  });

  testWidgets('Move up can be activated from the keyboard and saved', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    final up = _inDialog(find.widgetWithIcon(IconButton, Icons.arrow_upward))
        .at(1);
    final down = _inDialog(find.byTooltip('Move down')).first;
    await tester.ensureVisible(down);
    final visited = <String>[];
    for (var step = 0; step < 30; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus?.context;
      final button = focus?.findAncestorWidgetOfExactType<IconButton>();
      if (button?.tooltip case final tooltip?) visited.add(tooltip);
      if (button == tester.widget<IconButton>(up)) {
        break;
      }
    }
    expect(
      visited,
      containsAllInOrder(['Move down', 'Edit', 'Remove', 'Move up']),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(
      app.panels.items.single.indicators.first.measure,
      IndicatorMeasure.completionRate,
    );
  });

  testWidgets('dragging a handle changes the order saved by Customize', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    final handle = _inDialog(find.byTooltip('Drag to reorder')).first;
    expect(handle.hitTestable(), findsOneWidget);
    final drag = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveBy(const Offset(0, 50));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(
      app.panels.items.single.indicators.first.measure,
      IndicatorMeasure.completionRate,
    );
  });

  testWidgets('a compact touch drag reorders the panel', (tester) async {
    final app = await _open(tester, size: const Size(390, 844));
    await _tap(tester, find.byTooltip('Panel options'));
    await _tap(tester, find.text('Customize'));
    final handle = _inDialog(find.byTooltip('Drag to reorder')).first;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveBy(const Offset(0, 65));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(
      app.panels.items.single.indicators.first.measure,
      IndicatorMeasure.completionRate,
    );
  });

  testWidgets('removing an indicator in Customize is staged until Save', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, _inDialog(find.byTooltip('Remove')).first);
    expect(_inDialog(find.text('6 of 24')), findsOneWidget);
    expect(app.panels.items.single.indicators, hasLength(7));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(app.panels.items.single.indicators, hasLength(6));
  });

  testWidgets('Escape offers keep editing or discard without saving', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await tester.enterText(_inDialog(find.byType(TextFormField)), 'Draft');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Keep editing'));
    expect(_inDialog(find.text('Draft')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Discard'));
    expect(app.panels.items.single.name, 'Overview');
  });

  testWidgets('a stale save keeps the order until Reload', (tester) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, _inDialog(find.byTooltip('Move down')).first);
    final panel = app.panels.items.single;
    app.panels.items[0] = IndicatorPanel(
      id: panel.id,
      revision: panel.revision + 1,
      name: 'Elsewhere',
      period: panel.period,
      indicators: panel.indicators,
    );
    app.panels.changed.add(panel.id);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(
      tester.getTopLeft(_inDialog(find.text('Completion rate'))).dy,
      lessThan(tester.getTopLeft(_inDialog(find.text('Completed tasks'))).dy),
    );
    await _tap(tester, find.text('Reload'));
    expect(_inDialog(find.text('Elsewhere')), findsOneWidget);
  });

  testWidgets(
    'Add indicator previews the viewed period and saves with the panel',
    (tester) async {
      final app = await _open(tester);
      await _tap(tester, find.byKey(const ValueKey('indicator-period-month')));
      await _tap(tester, find.text('Customize'));
      await _tap(tester, _inDialog(find.text('Add indicator')));
      expect(_inDialog(find.text('Preview')), findsOneWidget);
      expect(
        _inDialog(find.text('0 at this point last month')),
        findsOneWidget,
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Add to panel'));
      expect(app.panels.items.single.indicators, hasLength(7));
      await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
      expect(app.panels.items.single.indicators, hasLength(8));
    },
  );

  testWidgets('editing from a tile saves just that indicator', (tester) async {
    final app = await _open(tester);
    final before = app.panels.items.single.indicators;
    await _tap(tester, find.byTooltip('Indicator options').first);
    await _tap(tester, find.text('Edit indicator'));
    expect(find.text('Customize panel'), findsNothing);
    await tester.enterText(_inDialog(find.byType(TextFormField)), 'Done');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save indicator'));
    final after = app.panels.items.single.indicators;
    expect(after.first.name, 'Done');
    expect(after.skip(1), before.skip(1));
  });

  for (final size in [const Size(1280, 720), const Size(840, 600)]) {
    testWidgets(
      'dialog actions remain visible at ${size.width} × ${size.height}',
      (tester) async {
        await _open(tester, size: size);
        await _tap(tester, find.text('New panel'));
        expect(
          find.widgetWithText(FilledButton, 'Create panel').hitTestable(),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Customize'));
        expect(
          find.widgetWithText(FilledButton, 'Save panel').hitTestable(),
          findsOneWidget,
        );
        await _tap(tester, _inDialog(find.text('Add indicator')));
        expect(
          find.widgetWithText(FilledButton, 'Add to panel').hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'the compact panel menu opens the localized editor at large text',
    (tester) async {
      await _open(
        tester,
        size: const Size(320, 640),
        scale: 2,
        pt: true,
        dark: true,
      );
      await _tap(tester, find.byTooltip('Opções do painel'));
      await _tap(tester, find.text('Novo painel'));
      expect(
        find.widgetWithText(FilledButton, 'Criar painel').hitTestable(),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Opções do painel'));
      await _tap(tester, find.text('Personalizar'));
      expect(
        find.widgetWithText(FilledButton, 'Salvar painel').hitTestable(),
        findsOneWidget,
      );
      await _tap(tester, _inDialog(find.text('Adicionar indicador')));
      expect(
        find.widgetWithText(FilledButton, 'Adicionar ao painel').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  Future<(WideApp, _SlowTypes)> openStudyPanel(WidgetTester tester) async {
    final tracking = _SlowTypes()..taskTypes.add(studyType());
    final app = WideApp()
      ..tracking = tracking
      ..panels.items.add(
        IndicatorPanel(
          id: 'study',
          name: 'Study',
          period: IndicatorPeriod.week,
          indicators: [
            Indicator(
              id: 'sessions',
              measure: IndicatorMeasure.sessions,
              view: IndicatorView.number,
              source: IndicatorSource.type(studyType().id),
            ),
          ],
        ),
      );
    await app.pump(tester);
    await app.go(tester, '/indicators');
    return (app, tracking);
  }

  testWidgets('sources are not called missing while they load', (tester) async {
    final (_, tracking) = await openStudyPanel(tester);
    final gate = tracking.gate = Completer<void>();
    await _tap(tester, find.text('Customize'));
    expect(_inDialog(find.text('Number')), findsOneWidget);
    expect(_inDialog(find.textContaining('Missing')), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(_inDialog(find.text('Study · Number')), findsOneWidget);
  });

  testWidgets('sources that cannot be read offer to try again', (tester) async {
    final (_, tracking) = await openStudyPanel(tester);
    tracking.failure = const TrackingFailure('storageUnavailable');
    await _tap(tester, find.text('Customize'));
    expect(_inDialog(find.textContaining('Missing')), findsNothing);
    expect(
      _inDialog(find.text('Indicators are unavailable right now.')),
      findsOneWidget,
    );
    tracking.failure = null;
    await _tap(tester, _inDialog(find.text('Try again')));
    expect(_inDialog(find.text('Study · Number')), findsOneWidget);
    expect(_inDialog(find.text('Try again')), findsNothing);
  });
}

class _SlowTypes extends FakeLogs {
  Completer<void>? gate;

  @override
  Future<List<TaskType>> loadTypes() async {
    await gate?.future;
    return super.loadTypes();
  }
}
