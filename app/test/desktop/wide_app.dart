import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/app/dependencies/notification_dependencies.dart';
import 'package:app/app/dependencies/people_dependencies.dart';
import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';
import 'package:app/ui/notifications/view_models/notification_view_model.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_indicator_panels.dart';
import '../helpers/fake_people_repository.dart';
import '../helpers/fake_profile_repository.dart';
import '../helpers/home_fixture.dart';
import '../helpers/profile_ready.dart';

/// The whole application over fakes, recording what each create action asks for.
class WideApp {
  final created = <String>[];
  final panels = FakeIndicatorPanels();
  IndicatorCalculator? indicatorCalculator;
  DateTime? clockTime;
  bool todayFails = false;
  bool focusing = false;

  /// Replaces the one saved person, and lets their editor really save.
  FakePeopleRepository? directory;

  /// Lets task types and finished tasks really load over these.
  FakeLogs? tracking;

  /// The saved tasks and their occurrences.
  final tasks = FakeCompletions();

  /// Lets the profile really save over this.
  FakeProfileRepository? profiles;

  /// What the bell shows; unset leaves the application's own.
  NotificationViewModel? notifications;

  /// Today's tasks and the calendar's entries, when not the single default.
  List<TaskAggregate>? agenda;
  CalendarData calendarData = const CalendarData([], []);
  final goals = FakeGoals()..goals.add(testGoal('weekly'));
  late final FocusHarness focus;
  late ProviderContainer container;

  String get path =>
      container.read(appRouterProvider).routeInformationProvider.value.uri.path;

  Future<void> pump(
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
    // Stops the timers also when a test fails before its end.
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    final now = clockTime ?? DateTime(2026, 11, 17, 10);
    final store = FakeFocusStore();
    focus = FocusHarness(store, () => now);
    if (focusing) {
      focus.titles['plan'] = 'Plan the week ahead';
      store.session = FocusSession(taskId: 'plan', logId: 'log');
    }
    final focusModel = focus.model();
    await focusModel.load();
    addTearDown(focusModel.dispose);
    final today = TodayViewModel(
      clock: () => now,
      load: (_) async => todayFails
          ? TaskError<List<TaskAggregate>>(
              TaskFailure(TaskFailureCode.storageUnavailable),
            )
          : TaskSuccess(agenda ?? [homeTask('Algebra')]),
    );
    await today.load();
    final calendar = CalendarViewModel(
      DateTime(2026, 11, 19),
      () async => calendarData,
    );
    await calendar.load();
    addTearDown(calendar.dispose);
    final people =
        directory ??
        FakePeopleRepository(
          PeopleSnapshot(
            people: [Person(id: 'a', name: 'Ana')],
          ),
        );
    addTearDown(people.dispose);
    addTearDown(panels.dispose);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...profileReadyOverrides(
            profiles?.profile ??
                LocalProfile(
                  id: 'profile',
                  name: ProfileName('Robin Ward'),
                  appearance: dark
                      ? ProfileAppearance.dark
                      : ProfileAppearance.light,
                  language: pt ? ProfileLanguage.ptBr : ProfileLanguage.enUs,
                ),
          ),
          if (profiles case final repository?)
            profileRepositoryProvider.overrideWith((ref) async => repository),
          taskClockProvider.overrideWithValue(() => clockTime ?? now),
          if (notifications case final model?)
            notificationViewModelProvider.overrideWith((ref) async => model),
          todayViewModelProvider.overrideWith((ref) {
            ref.onDispose(today.dispose);
            return today;
          }),
          calendarViewModelProvider.overrideWith((ref) => calendar),
          focusViewModelProvider.overrideWithValue(focusModel),
          peopleRepositoryProvider.overrideWith((ref) async => people),
          indicatorRepositoryProvider.overrideWith((ref) async => panels),
          indicatorCalculatorProvider.overrideWithValue(
            indicatorCalculator ??
                ((input) async => calculateIndicators(input)),
          ),
          goalCalculatorProvider.overrideWithValue(calculateInline),
          goalRepositoryProvider.overrideWith((ref) async => goals),
          trackingRepositoryProvider.overrideWith(
            (ref) async => tracking ?? FakeLogs(),
          ),
          taskRepositoryProvider.overrideWith((ref) async => tasks),
          taskEditorFactoryProvider.overrideWithValue((request) async {
            final LocalDate date = request.date;
            created.add('task ${date.year}-${date.month}-${date.day}');
            throw StateError('recorded');
          }),
          if (directory == null)
            personEditorFactoryProvider.overrideWithValue((person) async {
              created.add('person');
              throw StateError('recorded');
            }),
          goalEditorFactoryProvider.overrideWith(
            (ref) async => (id) {
              created.add('goal');
              throw StateError('recorded');
            },
          ),
          if (tracking == null)
            trackingFactoryProvider.overrideWithValue(() async {
              created.add('tracking');
              throw StateError('recorded');
            }),
        ],
        child: const ActivityMonitorApp(),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(ActivityMonitorApp)),
    );
    // Today reads some factories as it mounts; only later requests count.
    created.clear();
  }

  Future<void> go(WidgetTester tester, String path) async {
    container.read(appRouterProvider).go(path);
    await tester.pumpAndSettle();
  }
}
