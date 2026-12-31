import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/focus/views/open_focus.dart';

import '../helpers/fake_focus_log_store.dart';
import '../helpers/fake_focus_store.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/home_fixture.dart';

/// A tracking repository holding one task and its focus logs.
class _Tracking extends FakeLogs {
  _Tracking(FakeFocusStore sessions) : focus = FakeFocusLogStore(sessions);

  final FakeFocusLogStore focus;

  @override
  Future<TrackingDetail> loadDetail(String id) async => TrackingDetail(
    id: id,
    title: 'Algebra',
    revision: 0,
    setup: TrackingSetup(type: builtinTaskTypes().first),
    logs: const [],
  );

  @override
  Future<void> appendFocusSegment({
    required String taskId,
    required String logId,
    required TimeSegment segment,
    FocusSession? session,
    FocusSession? expected,
  }) => focus.appendFocusSegment(
    taskId: taskId,
    logId: logId,
    segment: segment,
    session: session,
    expected: expected,
  );

  @override
  Future<bool> logExists(String taskId, String logId) =>
      focus.logExists(taskId, logId);

  @override
  Future<bool> recordsFocusTime(String taskId) async => true;
}

void main() {
  late DateTime now;
  late FakeFocusStore store;
  late FocusHarness harness;

  /// Every reading is later than the last, so that a second write is seen.
  DateTime ticking() => now = now.add(const Duration(seconds: 1));

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 12);
    store = FakeFocusStore();
    harness = FocusHarness(store, ticking)..add(homeTask('walk'));
  });

  Future<FocusViewModel> open(WidgetTester tester) async {
    // Each test disposes it, which stops the countdown before the test ends.
    final model = harness.model();
    await model.begin(harness.task('walk'));
    await model.toggle();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [focusViewModelProvider.overrideWithValue(model)],
        child: MaterialApp(
          theme: ActivityTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openFocus(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(FocusView), findsOneWidget);
    expect(harness.logs.appends, 0);
    return model;
  }

  for (final (way, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('the button', (t) => t.tap(find.byTooltip('Back, keep session'))),
    ('system back', (t) => t.binding.handlePopRoute()),
  ]) {
    testWidgets('leaving with $way records one segment (REQ-GOL-012)', (
      tester,
    ) async {
      final model = await open(tester);
      await leave(tester);
      await tester.pumpAndSettle();

      expect(find.byType(FocusView), findsNothing);
      expect(harness.logs.appends, 1);
      expect(harness.logs.logs['log-1'], hasLength(1));
      expect(store.session!.isRunning, isTrue);
      model.dispose();
    });
  }

  testWidgets('Escape keeps the screen open and records nothing', (
    tester,
  ) async {
    final model = await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(FocusView), findsOneWidget);
    expect(harness.logs.appends, 0);
    model.dispose();
  });

  testWidgets('a failed save does not keep the screen open', (tester) async {
    final model = await open(tester);
    store.failure = 'storageUnavailable';
    await tester.tap(find.byTooltip('Back, keep session'));
    await tester.pumpAndSettle();

    expect(find.byType(FocusView), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(model.failure, 'storageUnavailable');
    expect(harness.logs.logs, isEmpty);
    final failedAt = now;

    await model.load();

    expect(model.failure, isNull);
    // The interval that failed to be stored, not one read again later.
    final stored = harness.logs.logs['log-1']!.single;
    expect(stored.end.isAfter(failedAt), isFalse);
    expect(store.session!.runningSince, stored.end);
    model.dispose();
  });

  group('after a failed write', () {
    TimeSegment segment(int from, int to) => TimeSegment(
      DateTime.utc(2026, 12, 3, 12).add(Duration(minutes: from)),
      DateTime.utc(2026, 12, 3, 12).add(Duration(minutes: to)),
    );

    void at(int minutes) =>
        now = DateTime.utc(2026, 12, 3, 12).add(Duration(minutes: minutes));

    late FocusViewModel model;

    setUp(() async {
      harness = FocusHarness(store, () => now)..add(homeTask('walk'));
      model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      await model.toggle();
      at(5);
      store.failure = 'storageUnavailable';
      await model.leave();
      at(8);
    });

    test('ending keeps the time run since', () async {
      await model.end();

      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
      expect(store.session, isNull);
    });

    test('the next command is still carried out', () async {
      await model.toggle();

      expect(store.session!.isRunning, isFalse);
      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
    });

    test('leaving again records the time run since', () async {
      await model.leave();

      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
      expect(store.session!.isRunning, isTrue);
    });
  });

  group('a failed checkpoint on the first load', () {
    Future<FocusViewModel> reopened() async {
      store.session = FocusSession(
        taskId: 'walk',
        occurrenceId: 'occ-walk',
        logId: 'log',
      ).start(now);
      now = now.add(const Duration(minutes: 8));
      harness = FocusHarness(store, () => now)..add(homeTask('walk'));
      final model = harness.model();
      addTearDown(model.dispose);
      store.failure = 'storageUnavailable';
      await model.load();
      return model;
    }

    test('still shows the session', () async {
      final model = await reopened();

      expect(model.failure, 'storageUnavailable');
      expect(model.session, isNotNull);
      expect(model.title, 'walk');
    });

    for (final (name, next)
        in <(String, Future<void> Function(FocusViewModel))>[
          ('load', (m) => m.load()),
          ('command', (m) => m.toggle()),
        ]) {
      test('records the time once on a later $name', () async {
        final model = await reopened();
        await next(model);

        expect(model.failure, isNull);
        expect(store.session!.isRunning, name == 'load');
        expect(harness.logs.logs['log'], [
          TimeSegment(
            DateTime.utc(2026, 12, 3, 12),
            DateTime.utc(2026, 12, 3, 12, 8),
          ),
        ]);
      });
    }
  });

  testWidgets('regaining window focus writes no segment', (tester) async {
    final tracking = _Tracking(store);
    store.session = FocusSession(taskId: 'study', logId: 'log').start(now);
    final container = ProviderContainer(
      overrides: [
        taskClockProvider.overrideWithValue(ticking),
        trackingRepositoryProvider.overrideWith((ref) async => tracking),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
        focusStoreProvider.overrideWith((ref) async => store),
      ],
    );
    final model = container.read(focusViewModelProvider);
    await tester.pumpAndSettle();
    expect(tracking.focus.appends, 1);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
    }

    expect(model.session, isNotNull);
    expect(tracking.focus.appends, 1);
    container.dispose();
  });
}
