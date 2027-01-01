import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
import 'package:app/domain/value_objects/time_window.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_people_repository.dart';
import '../helpers/fake_task_repository.dart';
import '../helpers/profile_ready.dart';

/// The application on the calendar, over in-memory tasks. The selected date is
/// Thursday, November 19, 2026 and today is Tuesday, November 17.
class CalendarApp {
  final tasks = FakeTaskRepository();

  /// Entries with no task behind them.
  final loose = <CalendarEntry>[];
  final participants = <CalendarParticipant>[];

  /// The dates for which the task editor was requested.
  final created = <LocalDate>[];
  int tracking = 0;
  bool fails = false;
  Completer<void>? held;
  late final CalendarViewModel model;
  DateTime now = DateTime(2026, 11, 17, 10);

  void add(
    String title, {
    int day = 19,
    int? minute,
    bool completed = false,
    TaskCadence cadence = TaskCadence.oneTime,
    bool shared = false,
  }) {
    final id = TaskId(title);
    final date = LocalDate(2026, 11, day);
    tasks.tasks[id] = Task(
      id: id,
      title: TaskTitle(title),
      participants: [if (shared) const TaskParticipant('a', 'Ana')],
      schedule: TaskSchedule(
        cadence: cadence,
        recurrenceEnabled: false,
        startDate: date,
        timeWindow: minute == null ? null : TimeWindow(minute, minute + 30),
      ),
    );
    final occurrence = OccurrenceId('occ-$title');
    tasks.occurrences[occurrence] = TaskOccurrence(
      id: occurrence,
      taskId: id,
      scheduledDate: date,
      effectiveDate: date,
      timeWindow: minute == null ? null : TimeWindow(minute, minute + 30),
      completed: completed,
    );
  }

  /// A day with more than a cell can hold.
  void busyDay() {
    for (final (i, title) in [
      'Alpha',
      'Bravo',
      'Carol',
      'Delta',
      'Echo',
    ].indexed) {
      add(title, minute: 480 + 60 * i, shared: i == 1, completed: i == 0);
    }
    add('Stretch', minute: 420, cadence: TaskCadence.daily);
  }

  Future<CalendarData> _load() async {
    await held?.future;
    if (fails) throw StateError('storage');
    return CalendarData([
      for (final o in tasks.occurrences.values)
        if (!o.isDeleted)
          CalendarEntry(
            id: o.id.value,
            title: tasks.tasks[o.taskId]!.title.value,
            date: DateTime(
              o.effectiveDate.year,
              o.effectiveDate.month,
              o.effectiveDate.day,
            ),
            cadence: CalendarCadence.values.byName(
              tasks.tasks[o.taskId]!.schedule.cadence.name,
            ),
            participantIds: [
              for (final p in tasks.tasks[o.taskId]!.participants) p.id,
            ],
            isDone: o.completed,
            taskAggregate: tasks.aggregate(o),
          ),
      ...loose,
    ], participants);
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 720),
    bool pt = false,
    bool dark = false,
    double scale = 1,
    DateTime? selected,
    bool loaded = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    // Stops the timers also when a test fails before it closes the app.
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    final focus = FocusHarness(FakeFocusStore(), () => now).model();
    await focus.load();
    addTearDown(focus.dispose);
    final people = FakePeopleRepository(PeopleSnapshot(people: []));
    addTearDown(people.dispose);
    model = CalendarViewModel(selected ?? DateTime(2026, 11, 19), _load);
    if (loaded) await model.load();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...profileReadyOverrides(
            LocalProfile(
              id: 'profile',
              name: ProfileName('Robin Ward'),
              appearance: dark
                  ? ProfileAppearance.dark
                  : ProfileAppearance.light,
              language: pt ? ProfileLanguage.ptBr : ProfileLanguage.enUs,
            ),
          ),
          taskClockProvider.overrideWithValue(() => now),
          calendarViewModelProvider.overrideWith((ref) {
            ref.onDispose(model.dispose);
            return model;
          }),
          taskRepositoryProvider.overrideWith((ref) async => tasks),
          focusViewModelProvider.overrideWithValue(focus),
          peopleRepositoryProvider.overrideWith((ref) async => people),
          goalCalculatorProvider.overrideWithValue(calculateInline),
          goalRepositoryProvider.overrideWith((ref) async => FakeGoals()),
          trackingRepositoryProvider.overrideWith((ref) async => FakeLogs()),
          taskEditorFactoryProvider.overrideWithValue((request) async {
            created.add(request.date);
            throw StateError('recorded');
          }),
          trackingFactoryProvider.overrideWithValue(() async {
            tracking++;
            throw StateError('recorded');
          }),
        ],
        child: const ActivityMonitorApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(ActivityMonitorApp)))
        .read(appRouterProvider)
        .go('/calendar');
    await tester.pumpAndSettle();
    // Today reads the factories as it mounts; only later requests count.
    created.clear();
    tracking = 0;
  }

  /// Disposes the providers, and with them their timers.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}
