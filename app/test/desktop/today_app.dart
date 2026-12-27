import 'dart:async';

import 'package:material_ui/material_ui.dart' hide DayPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/subtask_title.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
import 'package:app/domain/value_objects/time_window.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/person.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_people_repository.dart';
import '../helpers/fake_task_repository.dart';
import '../helpers/home_fixture.dart';
import '../helpers/profile_ready.dart';

class _Logs extends FakeLogs {
  bool notice = false;

  /// Replaces the empty details of a task.
  final Map<String, TrackingDetail> details = {};
  late List<String> deleted;
  late List<(String, bool)> lifecycles;

  @override
  Future<List<FinishedTask>> loadFinished() async => [
    for (final d in details.values)
      if (d.setup.finished)
        (
          id: d.id,
          title: d.title,
          type: d.setup.type,
          lastActivity: d.logs.lastOrNull?.recordedAt,
        ),
  ];

  @override
  Future<void> deleteLog(ActivityLog log, int taskRevision) async {
    deleted.add(log.id);
    final d = details[log.taskId]!;
    details[log.taskId] = TrackingDetail(
      id: d.id,
      title: d.title,
      revision: d.revision,
      setup: d.setup,
      logs: [
        for (final other in d.logs)
          if (other.id != log.id) other,
      ],
    );
  }

  @override
  Future<void> lifecycle(
    String taskId,
    int revision,
    bool finish,
    String today,
  ) async => lifecycles.add((taskId, finish));

  @override
  Future<List<TaskType>> loadTypes() async => [
    for (final (i, t) in builtinTaskTypes().indexed)
      notice && i == 0 ? _noticed(t) : t,
  ];

  TaskType _noticed(TaskType t) => TaskType(
    id: t.id,
    name: t.name,
    icon: t.icon,
    group: t.group,
    fields: t.fields,
    builtin: t.builtin,
    hidden: t.hidden,
    revision: t.revision,
    notice: true,
  );

  /// Holds back every reading of details.
  Completer<void>? held;

  @override
  Future<TrackingDetail> loadDetail(String id) async {
    // What is read is what was stored when the reading started.
    final stored = details[id] ?? _empty(id);
    await held?.future;
    return stored;
  }

  TrackingDetail _empty(String id) => TrackingDetail(
    id: id,
    title: '$id details',
    revision: 0,
    setup: TrackingSetup(),
    logs: [],
  );
}

/// The application with its real Today providers over in-memory storage, so
/// that saving and reloading work as they do when running.
class TodayApp {
  final tasks = FakeTaskRepository();
  final opened = <String>[];
  bool notice = false;
  bool weeklyGoal = false;

  /// What task details show, by task, instead of an empty history.
  final details = <String, TrackingDetail>{};
  final deletedLogs = <String>[];
  final lifecycles = <(String, bool)>[];
  final goals = FakeGoals();
  final _logs = _Logs();
  final now = DateTime(2026, 11, 17, 10);

  /// Holds back every reading of task details until it completes.
  set heldDetails(Completer<void>? held) => _logs.held = held;

  /// Stores new details as something outside the open screen would.
  void changeDetails(TrackingDetail detail) {
    _logs.details[detail.id] = detail;
    _logs.changed.add(detail.id);
  }

  void add(
    String id, {
    int? minute,
    bool completed = false,
    String notes = '',
    TaskPriority priority = TaskPriority.low,
    DayPeriod? period,
    List<String> subtasks = const [],
    List<TaskParticipant> participants = const [],
  }) {
    final taskId = TaskId(id);
    tasks.tasks[taskId] = Task(
      id: taskId,
      title: TaskTitle(id),
      notes: notes,
      priority: priority,
      participants: participants,
      subtasks: [
        for (final (i, title) in subtasks.indexed)
          TaskSubtask(
            id: SubtaskId('$id-$i'),
            title: SubtaskTitle(title),
            position: i,
          ),
      ],
      schedule: TaskSchedule(
        cadence: period == null ? TaskCadence.oneTime : TaskCadence.daily,
        recurrenceEnabled: false,
        startDate: homeDay,
        dayPeriod: period,
        timeWindow: minute == null ? null : TimeWindow(minute, minute + 30),
      ),
    );
    final occurrence = OccurrenceId('occ-$id');
    tasks.occurrences[occurrence] = TaskOccurrence(
      id: occurrence,
      taskId: taskId,
      scheduledDate: homeDay,
      effectiveDate: homeDay,
      timeWindow: minute == null ? null : TimeWindow(minute, minute + 30),
      completed: completed,
    );
  }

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
    // Stops the timers also when a test fails before it closes the app.
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    final focus = FocusHarness(FakeFocusStore(), () => now).model();
    await focus.load();
    addTearDown(focus.dispose);
    final people = FakePeopleRepository(PeopleSnapshot(people: []));
    addTearDown(people.dispose);
    if (weeklyGoal) {
      goals.goals.add(testGoal('weekly', start: LocalDate(2026, 11, 16)));
    }
    final logs = _logs
      ..notice = notice
      ..deleted = deletedLogs
      ..lifecycles = lifecycles;
    logs.details.addAll(details);
    for (final MapEntry(:key, :value) in details.entries) {
      logs.setups[key] = value.setup;
      logs.logs.addAll(value.logs);
    }
    var ids = 0;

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
          taskIdGeneratorProvider.overrideWithValue(() => 'new-${++ids}'),
          taskRepositoryProvider.overrideWith((ref) async => tasks),
          focusViewModelProvider.overrideWithValue(focus),
          peopleRepositoryProvider.overrideWith((ref) async => people),
          goalCalculatorProvider.overrideWithValue(calculateInline),
          goalRepositoryProvider.overrideWith((ref) async => goals),
          trackingRepositoryProvider.overrideWith((ref) async => logs),
          loadTaskContributionsProvider.overrideWith(
            (ref) async => LoadTaskContributions(
              goals,
              logs,
              tasks,
              clock: () => now,
              calculate: calculateInline,
            ),
          ),
          trackingFactoryProvider.overrideWithValue(
            () async => _Opened(opened, logs, () => now),
          ),
        ],
        child: const ActivityMonitorApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  String path(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ActivityMonitorApp)))
          .read(appRouterProvider)
          .routeInformationProvider
          .value
          .uri
          .path;

  /// Disposes the providers, and with them their timers.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}

class _Opened extends TrackingViewModel {
  _Opened(this.opened, super.repository, DateTime Function() clock)
    : super(newId: () => 'log', clock: clock);
  final List<String> opened;

  @override
  Future<void> load(String id) {
    opened.add(id);
    return super.load(id);
  }
}
