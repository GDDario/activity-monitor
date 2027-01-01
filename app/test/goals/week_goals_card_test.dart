import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';
import 'package:app/ui/dashboard/views/dashboard_view.dart';
import 'package:app/ui/tasks/task_localizations.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/home_fixture.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late FakeLogs _logs;

Future<void> _pump(
  WidgetTester tester, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 1600),
  double scale = 1,
  Future<GoalRepository> Function()? repository,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final today = TodayViewModel(
    clock: () => _now,
    load: (_) async =>
        TaskSuccess([homeTask('Algebra', date: LocalDate(2027, 1, 20))]),
  );
  await today.load();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const DashboardView()),
      GoRoute(
        path: '/progress',
        builder: (context, state) => const Text('progress destination'),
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
        todayViewModelProvider.overrideWith((ref) {
          ref.onDispose(today.dispose);
          return today;
        }),
        goalRepositoryProvider.overrideWith(
          (ref) => repository?.call() ?? Future.value(_goals),
        ),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        locale: pt ? const Locale('pt', 'BR') : const Locale('en', 'US'),
        supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
        localizationsDelegates: const [
          HomeLocalizationsDelegate(),
          TaskLocalizationsDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs()..logs.add(studyLog('log', LocalDate(2027, 1, 19)));
  });

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets('rate week summary fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          _goals.goals.add(
            testGoal(
              'rate',
              kind: GoalMeasureKind.completionRate,
              start: LocalDate(2027, 1, 17),
              target: 80,
            ),
          );
          await _pump(
            tester,
            pt: pt,
            dark: dark,
            size: Size(width, 900),
            scale: width == 320 ? 2 : 1,
          );
          final summary = pt
              ? '0 de 1 alcançada · 1 em andamento'
              : '0 of 1 met · 1 in progress';
          expect(
            find.text(
              width >= 840 ? summary.replaceFirst(' · ', '\n') : summary,
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final pt in [false, true]) {
    final title = pt ? 'Esta semana' : 'This week';

    testWidgets('an open rate goal counts as in progress ($pt)', (
      tester,
    ) async {
      _goals.goals.add(
        testGoal(
          'rate',
          kind: GoalMeasureKind.completionRate,
          start: LocalDate(2027, 1, 17),
          target: 80,
        ),
      );
      await _pump(tester, pt: pt);
      expect(
        find.text(
          pt
              ? '0 de 1 alcançada · 1 em andamento'
              : '0 of 1 met · 1 in progress',
        ),
        findsOneWidget,
      );
    });

    testWidgets('summarizes weekly goals and opens Progress Portuguese=$pt', (
      tester,
    ) async {
      _goals.goals.addAll([
        testGoal('met', target: 3600),
        testGoal('behind'),
        testGoal('untouched', tasks: ['other']),
      ]);
      await _pump(tester, pt: pt);

      expect(find.text(title), findsOneWidget);
      final summary = pt
          ? '1 de 3 alcançadas · 2 em andamento'
          : '1 of 3 met · 2 in progress';
      expect(find.text(summary), findsOneWidget);

      await tester.tap(find.text(summary));
      await tester.pumpAndSettle();
      expect(find.text('progress destination'), findsOneWidget);
    });

    testWidgets('is absent without weekly goals Portuguese=$pt', (
      tester,
    ) async {
      _goals.goals.add(testGoal('monthly', cadence: GoalCadence.month));
      await _pump(tester, pt: pt);

      expect(find.text(title), findsNothing);
      expect(find.text('Algebra'), findsOneWidget);
    });
  }

  testWidgets('appears and disappears as weekly goals change', (tester) async {
    await _pump(tester);
    expect(find.text('This week'), findsNothing);

    _goals.goals.add(testGoal('weekly'));
    _goals.changed.add(GoalId('weekly'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 1 met · 1 in progress'), findsOneWidget);

    _goals.goals.clear();
    _goals.changed.add(GoalId('weekly'));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsNothing);
  });

  testWidgets('words a single goal in Portuguese', (tester) async {
    _goals.goals.add(testGoal('met', target: 3600));
    await _pump(tester, pt: true);

    expect(find.text('1 de 1 alcançada · 0 em andamento'), findsOneWidget);
  });

  for (final (name, repository)
      in <(String, Future<GoalRepository> Function()?)>[
        (
          'cannot be opened',
          () async => throw const GoalFailure('storageUnavailable'),
        ),
        ('cannot be read', null),
        ('are still loading', () => Completer<GoalRepository>().future),
      ]) {
    testWidgets('Today keeps working while goals $name', (tester) async {
      _goals.goals.add(testGoal('weekly'));
      if (repository == null) {
        _goals.failure = const GoalFailure('storageUnavailable');
      }
      await _pump(tester, repository: repository);

      expect(tester.takeException(), isNull);
      expect(find.text('This week'), findsNothing);
      expect(find.text('Algebra'), findsOneWidget);
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNotNull,
      );
    });
  }

  testWidgets('is one labelled button, reachable by keyboard', (tester) async {
    final semantics = tester.ensureSemantics();
    _goals.goals.add(testGoal('weekly'));
    await _pump(tester);

    expect(
      tester.getSemantics(find.text('This week')),
      isSemantics(
        label: 'This week\n0 of 1 met · 1 in progress',
        isButton: true,
        isFocusable: true,
        hasTapAction: true,
      ),
    );
    Focus.of(tester.element(find.text('This week'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('progress destination'), findsOneWidget);
    semantics.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets('fits 320 px with doubled Portuguese text dark=$dark', (
      tester,
    ) async {
      _goals.goals.add(testGoal('weekly'));
      await _pump(
        tester,
        pt: true,
        dark: dark,
        size: const Size(320, 900),
        scale: 2,
      );

      final summary = find.text('0 de 1 alcançada · 1 em andamento');
      await tester.scrollUntilVisible(
        summary,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      final card = tester.getRect(
        find.ancestor(of: summary, matching: find.byType(Card)),
      );
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(320));
      expect(card.height, greaterThanOrEqualTo(48));
    });
  }
}
