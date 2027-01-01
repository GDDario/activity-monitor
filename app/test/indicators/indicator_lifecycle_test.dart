import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/domain/value_objects/local_date.dart';

import '../desktop/wide_app.dart';
import '../helpers/indicator_panel_fixture.dart';

void _enter(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

/// An open panel half a minute before midnight.
Future<WideApp> _open(WidgetTester tester) async {
  _enter(tester, [AppLifecycleState.resumed]);
  addTearDown(() => _enter(tester, [AppLifecycleState.resumed]));
  final app = WideApp()
    ..clockTime = DateTime(2026, 12, 26, 23, 59, 30)
    ..panels.items.add(exampleOverview());
  await app.pump(tester);
  await app.go(tester, '/indicators');
  return app;
}

DateTime? _calculatedAt(WideApp app) =>
    app.container.read(indicatorsViewModelProvider).requireValue.calculatedAt;

Future<void> _pastMidnight(WidgetTester tester, WideApp app) async {
  app.clockTime = DateTime(2026, 12, 27);
  await tester.pump(const Duration(seconds: 30));
  await tester.pumpAndSettle();
}

void main() {
  for (final past in [false, true]) {
    testWidgets(
      'midnight and resume preserve the right ${past ? 'past' : 'current'} period',
      (tester) async {
        final app = await _open(tester);
        final model = app.container
            .read(indicatorsViewModelProvider)
            .requireValue;
        if (past) {
          model.previousPeriod();
          await tester.pumpAndSettle();
        }
        final old = model.viewedSpan!.range;
        await _pastMidnight(tester, app);
        if (past) {
          expect(model.viewedSpan!.range, old);
        } else {
          expect(model.viewedSpan!.range.start, LocalDate(2026, 12, 27));
        }
        final afterMidnight = model.viewedSpan!.range;
        _enter(tester, [AppLifecycleState.inactive]);
        app.clockTime = DateTime(2027, 1, 3, 8);
        _enter(tester, [AppLifecycleState.resumed]);
        await tester.pumpAndSettle();
        if (past) {
          expect(model.viewedSpan!.range, afterMidnight);
        } else {
          expect(model.viewedSpan!.range.start, LocalDate(2027, 1, 3));
        }
      },
    );
  }
  testWidgets('a visible window without focus changes day at midnight', (
    tester,
  ) async {
    final app = await _open(tester);
    _enter(tester, [AppLifecycleState.inactive]);
    await _pastMidnight(tester, app);
    expect(_calculatedAt(app), DateTime(2026, 12, 27));
  });

  testWidgets('a visible window without focus keeps updating', (tester) async {
    final app = await _open(tester);
    _enter(tester, [AppLifecycleState.inactive]);
    await tester.pumpAndSettle();
    final loads = app.panels.loads;
    app.panels.changed.add('overview');
    await tester.pumpAndSettle();
    expect(app.panels.loads, loads + 1);
  });

  testWidgets('a panel first opened without focus changes day at midnight', (
    tester,
  ) async {
    _enter(tester, [AppLifecycleState.inactive]);
    addTearDown(() => _enter(tester, [AppLifecycleState.resumed]));
    final app = WideApp()
      ..clockTime = DateTime(2026, 12, 26, 23, 59, 30)
      ..panels.items.add(exampleOverview());
    await app.pump(tester);
    await app.go(tester, '/indicators');
    await _pastMidnight(tester, app);
    expect(_calculatedAt(app), DateTime(2026, 12, 27));
  });

  testWidgets('gaining focus notices a day the timer missed', (tester) async {
    final app = await _open(tester);
    _enter(tester, [AppLifecycleState.inactive]);
    await tester.pumpAndSettle();
    // The computer slept: the clock moved and the timer did not.
    app.clockTime = DateTime(2026, 12, 27, 8);
    _enter(tester, [AppLifecycleState.resumed]);
    await tester.pumpAndSettle();
    expect(_calculatedAt(app), DateTime(2026, 12, 27, 8));
  });

  for (final (name, away, back) in [
    (
      'hidden',
      [AppLifecycleState.inactive, AppLifecycleState.hidden],
      [AppLifecycleState.inactive],
    ),
    (
      'paused',
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ],
      [AppLifecycleState.hidden, AppLifecycleState.inactive],
    ),
    (
      'detached',
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.detached,
      ],
      [AppLifecycleState.resumed],
    ),
  ]) {
    testWidgets('a $name application waits and reloads on return', (
      tester,
    ) async {
      final app = await _open(tester);
      _enter(tester, away);
      await tester.pump(const Duration(milliseconds: 1));
      final loads = app.panels.loads;
      await _pastMidnight(tester, app);
      expect(app.panels.loads, loads, reason: 'the new day started a load');

      _enter(tester, back);
      await tester.pumpAndSettle();
      expect(_calculatedAt(app), DateTime(2026, 12, 27));
    });
  }
}
