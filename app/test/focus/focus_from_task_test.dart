import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/fake_goal_sources.dart';

final _now = DateTime.utc(2027, 1, 20, 15);

class _Logs extends FakeLogs {
  @override
  Future<TrackingDetail> loadDetail(String id) async => TrackingDetail(
    id: id,
    title: 'Algebra',
    revision: 0,
    setup: setups[id]!,
    logs: const [],
  );

  @override
  Future<bool> recordsFocusTime(String taskId) async => true;
}

/// Opens the details of task `study` without an occurrence, as a goal does.
Future<FakeFocusStore> _open(
  WidgetTester tester, {
  required bool finished,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = const Size(400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final logs = _Logs();
  final setup = TrackingSetup(type: builtinTaskTypes().first);
  logs.setups['study'] = finished
      ? setup.finish(LocalDate(2027, 1, 20))
      : setup;
  final store = FakeFocusStore();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith((ref) => Future.value(FakeGoals())),
        trackingRepositoryProvider.overrideWith((ref) async => logs),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
        focusStoreProvider.overrideWith((ref) async => store),
      ],
      child: MaterialApp(
        theme: ActivityTheme.light(),
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('pt')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => openTaskTracking(context, ref, 'study'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  for (final (locale, start) in [
    (const Locale('en'), 'Start focus'),
    (const Locale('pt'), 'Iniciar foco'),
  ]) {
    testWidgets(
      'Start focus from task details without an occurrence ($locale)',
      (tester) async {
        final store = await _open(tester, finished: false, locale: locale);
        await tester.tap(find.text(start));
        await tester.pumpAndSettle();
        expect(find.byType(FocusView), findsOneWidget);
        expect(find.text('Algebra'), findsWidgets);
        expect(find.text('25:00'), findsOneWidget);
        expect(store.session!.taskId, 'study');
        expect(store.session!.occurrenceId, isNull);
      },
    );
  }

  testWidgets('a finished task offers no Start focus', (tester) async {
    await _open(tester, finished: true);
    expect(find.text('Algebra'), findsWidgets);
    expect(find.text('Start focus'), findsNothing);
  });
}
