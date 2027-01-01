import 'dart:ui' show Tristate;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/progress_view.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late FakeLogs _logs;
final _opened = <GoalId>[];
final _asked = <String>[];

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  bool pt = false,
  bool dark = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final router = GoRouter(
    initialLocation: '/progress',
    routes: [
      GoRoute(
        path: '/progress',
        builder: (context, state) =>
            ProgressView(onCreateGoal: () {}, onOpenGoal: _opened.add),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith((ref) async => _goals),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
        goalEditorFactoryProvider.overrideWith(
          (ref) async => (id) {
            _asked.add('edit ${id?.value}');
            throw StateError('recorded');
          },
        ),
        trackingFactoryProvider.overrideWithValue(() async {
          _asked.add('task');
          throw StateError('recorded');
        }),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        locale: Locale(pt ? 'pt' : 'en'),
        supportedLocales: const [Locale('en'), Locale('pt')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Goal _goal(
  String id, {
  GoalCadence cadence = GoalCadence.week,
  GoalState state = GoalState.active,
}) => testGoal(
  id,
  cadence: cadence,
  state: state,
  tasks: ['study'],
  target: 150 * 60,
);

Finder _row(String id) => find.byKey(ValueKey('goal-$id'));
final _pane = find.byKey(const ValueKey('goal-pane'));
Finder _inPane(String text) =>
    find.descendant(of: _pane, matching: find.text(text));

/// The title shown by the pane.
void _shows(String title) {
  expect(_pane, findsOneWidget);
  expect(_inPane(title), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, String label) =>
    _tap(tester, _inPane(label));

void main() {
  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs();
    _opened.clear();
    _asked.clear();
  });

  group('list', () {
    testWidgets('distinguishes units of totals in one cadence', (tester) async {
      _goals.goals.addAll([
        for (final (id, unit) in [
          ('builtin', 'pages'),
          ('custom', 'páginas'),
          ('blank', ''),
          ('distance', 'km'),
        ])
          Goal(
            id: GoalId(id),
            title: id,
            measure: GoalMeasure(GoalMeasureKind.metric, unit: unit),
            cadence: GoalCadence.week,
            startDate: LocalDate(2027, 1, 4),
            tasks: const [],
            targets: [GoalTarget(LocalDate(2027, 1, 4), 10)],
          ),
      ]);
      await _pump(tester, pt: true);
      expect(
        find.text('Total · páginas (pages): 0 de 10 páginas'),
        findsOneWidget,
      );
      expect(find.text('Total · páginas: 0 de 10 páginas'), findsOneWidget);
      expect(find.text('Total · Valores numéricos: 0 de 10'), findsOneWidget);
      expect(find.text('Total · km: 0 de 10 km'), findsOneWidget);
    });

    testWidgets('lists goals by cadence with totals, result, amount and bar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _goals.goals.addAll([
        _goal('English'),
        _goal('Friends', cadence: GoalCadence.month),
      ]);
      _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 1.5));

      await _pump(tester);

      expect(find.text('Weekly'), findsWidgets);
      expect(find.textContaining('Total · Time: 90 of 150 min'), findsWidgets);
      for (final text in ['English', 'In progress', '90 of 150 min', '60%']) {
        expect(
          find.descendant(of: _row('English'), matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(
        find.bySemanticsLabel(RegExp('English: 90 of 150 min, 60%')),
        findsOneWidget,
      );
      expect(find.byType(Card), findsNothing);
      // AC-DSK-006: the first goal is selected and shown beside the list.
      _shows('English');
      expect(
        tester.getSemantics(_row('English')).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      semantics.dispose();
    });

    testWidgets('keeps archived goals below, on request', (tester) async {
      _goals.goals.addAll([
        _goal('English'),
        _goal('ukulele', state: GoalState.archived),
      ]);
      await _pump(tester);
      expect(_row('ukulele'), findsNothing);

      await _tap(tester, find.text('Show archived goals (1)'));
      expect(
        find.descendant(
          of: _row('ukulele'),
          matching: find.text('Archived, Weekly'),
        ),
        findsOneWidget,
      );
      await _tap(tester, _row('ukulele'));
      _shows('ukulele');

      // Hiding the selected goal moves the selection.
      await _tap(tester, find.text('Hide archived goals'));
      _shows('English');
    });

    for (final pt in [false, true]) {
      testWidgets('offers one quiet action when empty Portuguese=$pt', (
        tester,
      ) async {
        await _pump(tester, pt: pt);

        expect(
          find.text(pt ? 'Crie sua primeira meta' : 'Set your first goal'),
          findsOneWidget,
        );
        expect(_pane, findsNothing);
        final label = pt ? 'Nova meta' : 'New goal';
        expect(find.widgetWithText(FilledButton, label), findsOneWidget);
        expect(find.widgetWithText(TextButton, label), findsOneWidget);
      });
    }

    testWidgets('offers retry when unavailable', (tester) async {
      _goals.failure = const GoalFailure('storageUnavailable');
      await _pump(tester);
      expect(find.text('Goals are unavailable right now.'), findsOneWidget);
      expect(_pane, findsNothing);

      _goals.failure = null;
      _goals.goals.add(_goal('English'));
      await _tap(tester, find.text('Try again'));
      _shows('English');
    });
  });

  group('selection', () {
    testWidgets('follows the tapped goal and survives resizing', (
      tester,
    ) async {
      _goals.goals.addAll([_goal('a'), _goal('b')]);
      await _pump(tester);
      _shows('a');

      await _tap(tester, _row('b'));
      _shows('b');
      expect(_opened, isEmpty);

      for (final size in [const Size(400, 800), const Size(1280, 720)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
      }
      _shows('b');

      _goals.changed.add(GoalId('a'));
      await tester.pumpAndSettle();
      _shows('b');
    });

    testWidgets('moves on when the goal is gone and takes a new one', (
      tester,
    ) async {
      _goals.goals.addAll([_goal('a'), _goal('b'), _goal('c')]);
      await _pump(tester);
      await _tap(tester, _row('b'));

      _goals.goals.removeAt(1);
      _goals.changed.add(GoalId('b'));
      await tester.pumpAndSettle();
      _shows('c');

      await _goals.saveGoal(_goal('d'));
      await tester.pumpAndSettle();
      _shows('d');
    });

    testWidgets('opens the details dialog without room for the pane', (
      tester,
    ) async {
      _goals.goals.add(_goal('a'));
      await _pump(tester, size: const Size(840, 600));
      expect(_pane, findsNothing);

      await _tap(tester, _row('a'));
      expect(_opened, [GoalId('a')]);
    });
  });

  group('pane', () {
    testWidgets('shows period, history, tasks, revisions and breaks', (
      tester,
    ) async {
      _goals.goals.add(_goal('English'));
      _logs.logs.add(studyLog('log', LocalDate(2027, 1, 12), hours: 3));
      await _pump(tester);

      for (final text in [
        'Weekly',
        '0 of 150 min',
        '0%',
        'In progress',
        'Remaining: 150 min',
        'History',
        '1 of 2 weeks',
        'Period',
        'Recorded',
        'Result',
        '180 of 150 min · 120%',
        'Exceeded',
        'Linked tasks',
        'Target history',
        'Breaks',
        'No breaks.',
        'Edit goal',
        'Pause',
        'Archive',
        'Delete goal',
      ]) {
        expect(_inPane(text), findsWidgets, reason: text);
      }
      expect(find.byType(GoalDetailView), findsNothing);

      await _tap(
        tester,
        find.descendant(of: _pane, matching: find.byIcon(Icons.chevron_right)),
      );
      expect(_asked, ['task']);
      await _press(tester, 'Edit goal');
      expect(_asked, ['task', 'edit English']);
    });

    testWidgets('pauses, resumes, archives and restores', (tester) async {
      _goals.goals.addAll([_goal('a'), _goal('b')]);
      await _pump(tester);

      await _press(tester, 'Pause');
      expect(_goals.goals.first.state, GoalState.paused);
      await _press(tester, 'Resume');
      expect(_goals.goals.first.state, GoalState.active);

      // Archived while archived goals are hidden: the selection moves.
      await _press(tester, 'Archive');
      expect(_goals.goals.first.state, GoalState.archived);
      _shows('b');

      await _tap(tester, find.text('Show archived goals (1)'));
      await _tap(tester, _row('a'));
      expect(_inPane('Archived goals are read-only.'), findsOneWidget);
      expect(_inPane('Edit goal'), findsNothing);
      await _press(tester, 'Restore');
      expect(_goals.goals.first.state, GoalState.active);
      _shows('a');
    });

    for (final fails in [false, true]) {
      testWidgets('Delete confirmed after the window narrowed still happens'
          '${fails ? ', or says why not' : ''}', (tester) async {
        _goals.goals.addAll([_goal('a'), _goal('b')]);
        _goals.deleteFailure = fails
            ? const GoalFailure('storageUnavailable')
            : null;
        await _pump(tester);
        await _press(tester, 'Delete goal');
        tester.view.physicalSize = const Size(700, 600);
        await tester.pumpAndSettle();
        expect(_pane, findsNothing);
        await _tap(tester, find.byType(FilledButton).last);

        expect(_goals.goals, hasLength(fails ? 2 : 1));
        expect(find.byType(SnackBar), fails ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('deletes after confirmation and keeps the page', (
      tester,
    ) async {
      _goals.goals.addAll([_goal('a'), _goal('b')]);
      await _pump(tester);

      await _press(tester, 'Delete goal');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_goals.goals, hasLength(2));

      await _press(tester, 'Delete goal');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete goal'));
      await tester.pumpAndSettle();

      expect(_goals.goals.single.id, GoalId('b'));
      expect(find.byType(ProgressView), findsOneWidget);
      _shows('b');
    });
  });
}
