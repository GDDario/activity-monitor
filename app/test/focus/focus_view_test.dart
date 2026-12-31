import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/ui/focus/views/focus_view.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/home_fixture.dart';
import '../helpers/task_action_fixture.dart';

class _DelayedFocusStore extends FakeFocusStore {
  Completer<FocusSession?>? pendingLoad;

  @override
  Future<FocusSession?> load() => pendingLoad?.future ?? super.load();
}

void main() {
  testWidgets('opening Focus shows an empty track during restoration', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final store = _DelayedFocusStore();
    final harness = FocusHarness(store, () => DateTime.utc(2026, 12, 3, 12))
      ..add(homeTask('walk', title: 'Evening walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [focusViewModelProvider.overrideWithValue(model)],
        child: const MaterialApp(
          home: ApplicationShell(
            destination: AppDestination.calendar,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
    final pendingLoad = store.pendingLoad = Completer<FocusSession?>();
    await tester.tap(find.text('Evening walk'));
    await tester.pump();
    expect(find.bySemanticsLabel('Loading focus session'), findsNothing);
    await tester.pump(const Duration(milliseconds: 301));
    expect(find.bySemanticsLabel('Loading focus session'), findsOneWidget);
    expect(find.byType(EmptyRing), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    pendingLoad.complete(store.session);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    final timer = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(timer.value, 1);
    semantics.dispose();
  });

  testWidgets('focus content centers without subtasks when it fits', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = FocusHarness(
      FakeFocusStore(),
      () => DateTime.utc(2026, 12, 3, 12),
    )..add(homeTask('walk', title: 'Evening walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      MaterialApp(
        home: FocusView(model: model, onRecord: () {}),
      ),
    );

    final content = tester.getRect(find.byType(SingleChildScrollView));
    expect(content.height, lessThan(850));
    expect(content.center.dy, closeTo(425, 1));
  });

  testWidgets('focus controls scroll into view on a short screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = FocusHarness(
      FakeFocusStore(),
      () => DateTime.utc(2026, 12, 3, 12),
    )..add(homeTask('walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      MaterialApp(
        home: FocusView(model: model, onRecord: () {}),
      ),
    );

    final end = find.text('End session');
    expect(end.hitTestable(), findsNothing);
    await tester.ensureVisible(end);
    await tester.pumpAndSettle();
    expect(end.hitTestable(), findsOneWidget);
  });

  testWidgets('focus content stays top aligned with subtasks', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = TaskActionFixture();
    final aggregate = TaskAggregate(
      task: fixture.repository.tasks[fixture.taskId]!,
      occurrence: fixture.occurrence,
    );
    final harness = FocusHarness(
      FakeFocusStore(),
      () => DateTime.utc(2026, 12, 3, 12),
    )..add(aggregate);
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(aggregate);
    await tester.pumpWidget(
      MaterialApp(
        home: FocusView(model: model, onRecord: () {}),
      ),
    );

    expect(find.text('Chapter'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(SingleChildScrollView)).dy, 0);
  });

  test(
    'notification command only affects the displayed interval once',
    () async {
      var now = DateTime.utc(2026, 12, 3, 12);
      final harness = FocusHarness(FakeFocusStore(), () => now)
        ..add(homeTask('walk', title: 'Walk'));
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      await model.toggle();
      final token = model.session!.actionToken;
      now = now.add(const Duration(minutes: 1));
      await model.applyNotificationAction(token);
      expect(model.session!.isRunning, isFalse);
      expect(model.remaining, const Duration(minutes: 24));
      await model.applyNotificationAction(token);
      expect(model.session!.isRunning, isFalse);
      await model.applyNotificationAction(model.session!.actionToken);
      expect(model.session!.isRunning, isTrue);
      await model.end();
      await model.applyNotificationAction(token);
      expect(model.session, isNull);
    },
  );
  testWidgets('shell timer starts, pauses and returns to focus on calendar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var now = DateTime.utc(2026, 12, 3, 12);
    final harness = FocusHarness(FakeFocusStore(), () => now)
      ..add(homeTask('walk', title: 'Evening walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [focusViewModelProvider.overrideWithValue(model)],
        child: MaterialApp(
          theme: ActivityTheme.light(),
          home: const ApplicationShell(
            destination: AppDestination.calendar,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
    expect(find.text('Evening walk'), findsOneWidget);
    await tester.tap(find.byTooltip('Begin focus'));
    await tester.pump();
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('24:55'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(model.session!.isRunning, isFalse);
    await tester.tap(find.byTooltip('Resume'));
    await tester.pump();
    expect(model.session!.isRunning, isTrue);
    await tester.tap(find.text('Evening walk'));
    await tester.pumpAndSettle();
    expect(find.byType(FocusView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await model.end();
    await tester.pumpAndSettle();
    expect(find.text('Evening walk'), findsNothing);
  });
  for (final (locale, width, scale, start) in [
    (const Locale('en', 'US'), 390.0, 1.0, 'Begin focus'),
    (const Locale('pt', 'BR'), 320.0, 2.0, 'Começar foco'),
  ]) {
    testWidgets('focus screen fits and runs in $locale', (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var now = DateTime.utc(2026, 12, 3, 12);
      final harness = FocusHarness(FakeFocusStore(), () => now)
        ..add(homeTask('walk', title: 'Evening walk'));
      final model = harness.model();
      await model.begin(harness.task('walk'));
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ActivityTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: FocusView(model: model, onRecord: () {}),
        ),
      );
      expect(find.text('Evening walk'), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      await tester.ensureVisible(find.text(start));
      await tester.tap(find.text(start));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('24:59'), findsOneWidget);
      expect(tester.takeException(), isNull);
      model.dispose();
    });
  }

  for (final (locale, width, scale, advice) in [
    (
      const Locale('en', 'US'),
      390.0,
      1.0,
      'Focus time on this task will not count toward goals: its task type has no Duration field.',
    ),
    (
      const Locale('pt', 'BR'),
      320.0,
      2.0,
      'O tempo de foco desta tarefa não contará para as metas: o tipo da tarefa não tem campo de duração.',
    ),
  ]) {
    for (final records in [true, false]) {
      testWidgets(
        'advice for a task ${records ? 'with' : 'without'} Duration in $locale',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final harness = FocusHarness(
            FakeFocusStore(),
            () => DateTime.utc(2026, 12, 3, 12),
          )..add(homeTask('walk'));
          if (!records) harness.logs.withoutDuration.add('walk');
          final model = harness.model();
          addTearDown(model.dispose);
          await model.begin(harness.task('walk'));
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: ActivityTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: FocusView(model: model, onRecord: () {}),
            ),
          );

          expect(find.text(advice), records ? findsNothing : findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Record progress asks to edit the session log', (tester) async {
    var recorded = 0;
    final harness = FocusHarness(
      FakeFocusStore(),
      () => DateTime.utc(2026, 12, 3, 12),
    )..add(homeTask('walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      MaterialApp(
        theme: ActivityTheme.light(),
        home: FocusView(model: model, onRecord: () => recorded++),
      ),
    );

    await tester.ensureVisible(find.text('Record progress'));
    await tester.tap(find.text('Record progress'));

    expect(recorded, 1);
    expect(model.session!.logId, 'log-1');
  });
}
