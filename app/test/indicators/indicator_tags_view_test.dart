import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/indicators/views/indicator_detail_view.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';

import '../desktop/wide_app.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/indicator_activity.dart';

/// Algebra and Physics were studied this week. Only Algebra has the tag `c`,
/// which is also the name of a task.
(WideApp, ActivityLogs) _app({
  IndicatorSource source = const IndicatorSource.tag('c'),
  IndicatorView view = IndicatorView.number,
  bool tagged = true,
}) {
  final logs = ActivityLogs();
  final app = WideApp()..tracking = logs;
  logs
    ..addTask(app.tasks, 'Algebra', days: [16], completed: {16})
    ..addTask(app.tasks, 'Physics', days: [16], completed: {16})
    ..addTask(app.tasks, 'Acme')
    ..logs.addAll([
      studyLog('a', LocalDate(2026, 11, 16), taskId: 'Algebra'),
      studyLog('b', LocalDate(2026, 11, 17), taskId: 'Physics', hours: 2),
    ])
    ..tagNames.addAll({'c': 'Acme', 'u': 'Unused'});
  if (tagged) logs.taskTags['Algebra'] = {'c'};
  app.panels.items.add(
    IndicatorPanel(
      id: 'panel',
      name: 'Panel',
      period: IndicatorPeriod.week,
      indicators: [
        Indicator(
          id: 'i',
          measure: IndicatorMeasure.trackedTime,
          source: source,
          view: view,
          wide: requiresWideIndicator(view),
        ),
      ],
    ),
  );
  return (app, logs);
}

Future<void> _open(WidgetTester tester, WideApp app, {bool pt = false}) async {
  // The sidebar's moving plant would keep pumpAndSettle going.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await app.pump(tester, size: const Size(1280, 900), pt: pt);
  await app.go(tester, '/indicators');
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _edit(WidgetTester tester, {bool pt = false}) async {
  await _tap(
    tester,
    find.byTooltip(pt ? 'Opções do indicador' : 'Indicator options'),
  );
  await _tap(tester, find.text(pt ? 'Editar indicador' : 'Edit indicator'));
}

Finder _inDialog(Finder matching) =>
    find.descendant(of: find.byType(Dialog).last, matching: matching);

void main() {
  for (final (pt, title, heading, choice, sentence) in [
    (
      false,
      'Tracked time, tag Acme',
      'Tags',
      'Tag: Acme',
      'Counts the tasks that have this tag today, also in past periods.',
    ),
    (
      true,
      'Tempo registrado, marcador Acme',
      'Marcadores',
      'Marcador: Acme',
      'Conta as tarefas que têm este marcador hoje, também em períodos passados.',
    ),
  ]) {
    testWidgets('a tag is named as one and explained (pt: $pt)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final (app, _) = _app();
      await _open(tester, app, pt: pt);
      expect(find.text(title), findsOneWidget);
      expect(
        find.semantics.byPredicate((node) => node.label.startsWith('$title. ')),
        findsOne,
      );

      await _edit(tester, pt: pt);
      expect(_inDialog(find.text(sentence)), findsOneWidget);
      await _tap(tester, _inDialog(find.text(choice)));
      expect(find.text(heading), findsOneWidget);
      // The task of the same name has no such words, and an unused tag is not
      // offered.
      expect(find.text('Acme'), findsOneWidget);
      expect(find.textContaining('Unused'), findsNothing);
      handle.dispose();
    });
  }

  testWidgets('without tags in use there is no group', (tester) async {
    final (app, _) = _app(
      source: const IndicatorSource.everything(),
      tagged: false,
    );
    await _open(tester, app);
    await _edit(tester);
    await _tap(tester, _inDialog(find.text('Everything')));
    expect(find.text('Tags'), findsNothing);
    expect(find.textContaining('Tag:'), findsNothing);
    expect(find.textContaining('with this tag'), findsNothing);
  });

  testWidgets('changing the tags of a task updates the open panel', (
    tester,
  ) async {
    final (app, logs) = _app();
    await _open(tester, app);
    expect(find.text('1 h'), findsOneWidget);

    logs.taskTags['Physics'] = {'c'};
    app.tasks.changeOccurrences();
    await tester.pumpAndSettle();

    expect(find.text('3 h'), findsOneWidget);
  });

  testWidgets('a deleted tag is said to be gone', (tester) async {
    final (app, _) = _app(source: const IndicatorSource.tag('gone'));
    await _open(tester, app);
    expect(find.text('This tag no longer exists.'), findsOneWidget);
  });

  testWidgets('the tile opens its rows and a ranking entry its task', (
    tester,
  ) async {
    final (app, _) = _app(view: IndicatorView.ranking);
    await _open(tester, app);
    final tile = find.byKey(const ValueKey('i'));
    await tester.tapAt(tester.getTopLeft(tile) + const Offset(30, 24));
    await tester.pumpAndSettle();
    final details = find.byType(IndicatorDetailView);
    expect(
      find.descendant(of: details, matching: find.text('Algebra')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: details, matching: find.text('Physics')),
      findsNothing,
    );
    await _tap(
      tester,
      find.descendant(of: details, matching: find.byTooltip('Close')),
    );

    await _tap(
      tester,
      find.descendant(of: tile, matching: find.text('Algebra')),
    );
    expect(find.byType(TaskTrackingView), findsOneWidget);
  });
}
