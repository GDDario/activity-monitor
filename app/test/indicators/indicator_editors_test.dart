import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';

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
  for (final (measure, en, pt) in [
    (
      IndicatorMeasure.openTasks,
      'Planned tasks left in this period.',
      'Tarefas planejadas que faltam neste período.',
    ),
    (
      IndicatorMeasure.overdueTasks,
      'Past tasks still waiting to be done.',
      'Tarefas anteriores que ainda faltam fazer.',
    ),
  ]) {
    for (final portuguese in [false, true]) {
      testWidgets(
        '${measure.name} editor explains and previews in both languages ($portuguese)',
        (tester) async {
          final app = WideApp()
            ..panels.items.add(
              IndicatorPanel(
                id: 'p',
                name: 'Panel',
                period: IndicatorPeriod.week,
                indicators: [
                  Indicator(
                    id: 'i',
                    measure: measure,
                    source: const IndicatorSource.everything(),
                    view: IndicatorView.number,
                  ),
                ],
              ),
            );
          await app.pump(tester, pt: portuguese);
          await app.go(tester, '/indicators');
          await _tap(
            tester,
            find.byTooltip(
              portuguese ? 'Opções do indicador' : 'Indicator options',
            ),
          );
          await _tap(
            tester,
            find.text(portuguese ? 'Editar indicador' : 'Edit indicator'),
          );
          expect(_inDialog(find.text(portuguese ? pt : en)), findsOneWidget);
          expect(
            _inDialog(find.text(portuguese ? 'Prévia' : 'Preview')),
            findsOneWidget,
          );
          expect(
            _inDialog(find.text(portuguese ? 'Agora' : 'Now')),
            findsOneWidget,
          );
        },
      );
    }
  }
  for (final save in [false, true]) {
    testWidgets(
      'customizing a past panel shows current readings and returns to past (save: $save)',
      (tester) async {
        final app = WideApp()
          ..clockTime = DateTime(2027, 1, 4, 12)
          ..indicatorCalculator = (input) async {
            return [
              for (final indicator in input.indicators)
                IndicatorReading(
                  indicator: indicator,
                  span: IndicatorSpan(
                    indicator.period ?? input.viewed,
                    input.today,
                    isPast: input.isPast,
                  ),
                  value: input.isPast ? 3 : 9,
                ),
            ];
          }
          ..panels.items.add(
            IndicatorPanel(
              id: 'one',
              name: 'One',
              period: IndicatorPeriod.week,
              indicators: [
                Indicator(
                  id: 'count',
                  measure: IndicatorMeasure.completedTasks,
                  source: const IndicatorSource.everything(),
                  view: IndicatorView.number,
                ),
              ],
            ),
          );
        await app.pump(tester);
        await app.go(tester, '/indicators');
        await _tap(tester, find.byTooltip('Previous week'));
        expect(find.text('3'), findsOneWidget);
        await _tap(tester, find.text('Customize'));
        expect(find.text('9'), findsOneWidget);
        await _tap(tester, find.text(save ? 'Save panel' : 'Cancel'));
        expect(find.text('Back to now'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
      },
    );
  }
  testWidgets('only one customization opens while current values load', (
    tester,
  ) async {
    final pending = Completer<List<IndicatorReading>>();
    IndicatorCalculation? captured;
    var block = false;
    var calls = 0;
    final app = WideApp()
      ..clockTime = DateTime(2027, 1, 4, 12)
      ..indicatorCalculator = (input) {
        if (block && !input.isPast) {
          calls++;
          captured = input;
          return pending.future;
        }
        return examplePanelReadings(input);
      }
      ..panels.items.add(exampleOverview());
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.byTooltip('Previous week'));
    block = true;
    await tester.tap(find.text('Customize'));
    await tester.pump();
    await tester.tap(find.text('Customize'));
    await tester.pump();
    expect(calls, 1);
    block = false;
    pending.complete(await examplePanelReadings(captured!));
    await tester.pumpAndSettle();
    expect(find.text('Customize panel'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Back to now'), findsOneWidget);
  });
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

  testWidgets('moving earlier with the keyboard saves the new order', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    final up = find.byTooltip('Move Completion rate earlier');
    await tester.ensureVisible(up);
    tester
        .widget<IconButton>(
          find.ancestor(of: up, matching: find.byType(IconButton)).first,
        )
        .focusNode!
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(
      app.panels.items.single.indicators.first.measure,
      IndicatorMeasure.completionRate,
    );
  });

  for (final size in [const Size(1280, 720), const Size(390, 844)]) {
    testWidgets('move to first saves the last tile at $size', (tester) async {
      final app = await _open(tester, size: size);
      if (size.width < 840) {
        await _tap(tester, find.byTooltip('Panel options'));
      }
      await _tap(tester, find.text('Customize'));
      await _tap(tester, find.byTooltip('Options for Goals reached'));
      await _tap(tester, find.text('Move to first'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
      expect(
        app.panels.items.single.indicators.first.measure,
        IndicatorMeasure.goalsReached,
      );
    });
  }

  testWidgets('a size change is saved in three actions', (tester) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Make Completed tasks wide'));
    expect(app.panels.items.single.indicators.first.wide, isFalse);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(app.panels.items.single.indicators.first.wide, isTrue);
  });

  testWidgets('tile controls fit on one line and the menu is above them', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, find.text('Customize'));
    final controls = [
      'Move Completed tasks earlier',
      'Move Completed tasks later',
      'Make Completed tasks wide',
      'Edit Completed tasks',
    ];
    final top = tester.getTopLeft(find.byTooltip(controls.first)).dy;
    for (final label in controls.skip(1)) {
      expect(tester.getTopLeft(find.byTooltip(label)).dy, top);
    }
    expect(
      tester.getTopLeft(find.byTooltip('Options for Completed tasks')).dy,
      lessThan(top),
    );
  });

  testWidgets('moving a tile keeps focus and announces its position', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, find.text('Customize'));
    final control = find.byTooltip('Move Completion rate earlier');
    await tester.ensureVisible(control);
    tester
        .widget<IconButton>(
          find.ancestor(of: control, matching: find.byType(IconButton)).first,
        )
        .focusNode!
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final later = tester.widget<IconButton>(
      find
          .ancestor(
            of: find.byTooltip('Move Completion rate later'),
            matching: find.byType(IconButton),
          )
          .first,
    );
    expect(later.focusNode!.hasFocus, isTrue);
    expect(
      tester.takeAnnouncements(),
      contains(isAccessibilityAnnouncement('Position 1 of 7')),
    );
    semantics.dispose();
  });

  testWidgets('a new draft indicator shows its calculated value before save', (
    tester,
  ) async {
    final app = WideApp()
      ..indicatorCalculator = examplePanelReadings
      ..panels.items.add(exampleOverview());
    await app.pump(tester, size: const Size(1280, 720));
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.text('Add indicator'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Add to panel'));
    final tiles = tester.widgetList<IndicatorTile>(find.byType(IndicatorTile));
    expect(tiles.last.reading.value, 18);
    expect(app.panels.items.single.indicators, hasLength(7));
  });

  testWidgets('customizing opens with the values the panel already has', (
    tester,
  ) async {
    var held = false;
    final app = WideApp()
      ..indicatorCalculator = (input) {
        return held ? Completer<Never>().future : examplePanelReadings(input);
      }
      ..panels.items.add(exampleOverview());
    await app.pump(tester);
    await app.go(tester, '/indicators');
    held = true;
    await tester.tap(find.text('Customize'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(IndicatorTile), findsNWidgets(7));
  });

  testWidgets('an edited indicator shows its draft value before save', (
    tester,
  ) async {
    final app = WideApp()
      ..indicatorCalculator = examplePanelReadings
      ..panels.items.add(exampleOverview());
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Edit Completed tasks'));
    await tester.enterText(_inDialog(find.byType(TextFormField)), 'Done');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save indicator'));
    final edited = tester.widget<IndicatorTile>(
      find.byKey(const ValueKey('example-0')),
    );
    expect(edited.reading.value, 18);
    expect(find.text('Done'), findsOneWidget);
    expect(app.panels.items.single.indicators.first.name, isNull);
  });

  testWidgets('draft readings refresh when activity changes', (tester) async {
    final tracking = FakeLogs()
      ..taskTypes.add(studyType())
      ..setups['study'] = TrackingSetup(type: studyType());
    final app = WideApp()
      ..tracking = tracking
      ..panels.items.add(
        IndicatorPanel(
          id: 'activity',
          name: 'Activity',
          period: IndicatorPeriod.week,
          indicators: [
            Indicator(
              id: 'sessions',
              measure: IndicatorMeasure.sessions,
              source: const IndicatorSource.everything(),
              view: IndicatorView.number,
            ),
          ],
        ),
      );
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Customize'));
    expect(
      tester
          .widget<IndicatorTile>(find.byType(IndicatorTile).first)
          .reading
          .value,
      0,
    );
    tracking.logs.add(studyLog('new', LocalDate(2026, 11, 17)));
    app.clockTime = DateTime(2026, 11, 17, 10, 1);
    tracking.changed.add('activity');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IndicatorTile>(find.byType(IndicatorTile).first)
          .reading
          .value,
      1,
    );
    await tracking.changed.close();
  });

  testWidgets('the add tile explains the limit and is disabled', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < 24; i++)
        Indicator(
          id: '$i',
          measure: IndicatorMeasure.sessions,
          source: const IndicatorSource.everything(),
          view: IndicatorView.number,
        ),
    ];
    final app = WideApp()
      ..panels.items.add(
        IndicatorPanel(
          id: 'full',
          name: 'Full',
          period: IndicatorPeriod.week,
          indicators: items,
        ),
      );
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _tap(tester, find.text('Customize'));
    final add = find.widgetWithText(TextButton, 'Add indicator');
    await tester.ensureVisible(add);
    expect(tester.widget<TextButton>(add).onPressed, isNull);
    expect(find.text('A panel can have up to 24 indicators.'), findsOneWidget);
  });

  testWidgets('removing an indicator in Customize is staged until Save', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Options for Completed tasks'));
    await _tap(tester, find.text('Remove'));
    expect(find.byTooltip('Options for Completed tasks'), findsNothing);
    expect(app.panels.items.single.indicators, hasLength(7));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    expect(app.panels.items.single.indicators, hasLength(6));
  });

  testWidgets('Escape offers keep editing or discard without saving', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await tester.enterText(find.byType(TextFormField), 'Draft');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Keep editing'));
    expect(find.text('Draft'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Discard'));
    expect(app.panels.items.single.name, 'Overview');
  });

  testWidgets('system Back asks before discarding a changed panel', (
    tester,
  ) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await tester.enterText(find.byType(TextFormField), 'Draft');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    expect(app.panels.items.single.name, 'Overview');
  });

  testWidgets('invalid name is scrolled into view when saving from the end', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, find.text('Customize'));
    await tester.enterText(find.byType(TextFormField), ' ');
    await tester.ensureVisible(find.text('Add indicator'));
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save panel'));
    final error = find.text('Enter a name with up to 60 characters.');
    expect(error, findsOneWidget);
    expect(error.hitTestable(), findsOneWidget);
  });

  testWidgets('a stale save keeps the order until Reload', (tester) async {
    final app = await _open(tester);
    await _tap(tester, find.text('Customize'));
    await _tap(tester, find.byTooltip('Move Completed tasks later'));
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
    final first = tester.getTopLeft(find.text('Completion rate'));
    final second = tester.getTopLeft(find.text('Completed tasks'));
    expect(
      first.dy < second.dy || first.dy == second.dy && first.dx < second.dx,
      isTrue,
    );
    await _tap(tester, find.text('Reload'));
    expect(find.text('Elsewhere'), findsOneWidget);
  });

  testWidgets(
    'Add indicator previews the viewed period and saves with the panel',
    (tester) async {
      final app = await _open(tester);
      await _tap(tester, find.byKey(const ValueKey('indicator-period-month')));
      await _tap(tester, find.text('Customize'));
      await _tap(tester, find.text('Add indicator'));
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
        await _tap(tester, find.text('Add indicator'));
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
      await _tap(tester, find.text('Adicionar indicador'));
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
    await tester.tap(find.text('Customize'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Missing'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Study'), findsWidgets);
  });

  testWidgets('sources that cannot be read offer to try again', (tester) async {
    final (_, tracking) = await openStudyPanel(tester);
    tracking.failure = const TrackingFailure('storageUnavailable');
    await _tap(tester, find.text('Customize'));
    expect(find.textContaining('Missing'), findsNothing);
    expect(find.text('Indicators are unavailable right now.'), findsWidgets);
    tracking.failure = null;
    await _tap(tester, find.text('Try again').last);
    await _tap(tester, find.text('Try again').first);
    expect(find.textContaining('Study'), findsWidgets);
    expect(find.text('Try again'), findsNothing);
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
