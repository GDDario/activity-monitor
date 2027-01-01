import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

import 'fake_task_repository.dart';

TrackingSetup readingSetup() => TrackingSetup(
  type: TaskType(
    id: 'weight',
    name: 'Weight',
    icon: 'task',
    fields: [
      TrackingField(
        id: 'weight',
        label: 'Weight',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: 'kg',
        summary: MetricSummary.latest,
      ),
    ],
  ),
);

Goal readingGoal() => Goal(
  id: GoalId('reading'),
  title: 'Weight goal',
  measure: const GoalMeasure(GoalMeasureKind.metric, unit: 'kg'),
  cadence: GoalCadence.month,
  startDate: LocalDate(2027, 1, 1),
  tasks: [GoalTaskLink(TaskId('study'), metricId: 'weight')],
  targets: [GoalTarget(LocalDate(2027, 1, 1), 78)],
);

/// Task identities in order, so that requests compare by value.
String _listed(Iterable<Object> ids) =>
    (ids.map((id) => '$id').toList()..sort()).join(',');

class FakeGoals extends Fake implements GoalRepository {
  final List<Goal> goals = [];
  GoalFailure? failure;
  final changed = StreamController<GoalId>.broadcast(sync: true);

  /// Fails the next saves, storing nothing.
  GoalFailure? saveFailure;

  /// Fails the next deletions, removing nothing.
  GoalFailure? deleteFailure;
  final List<(Goal, int?)> saves = [];

  /// Keeps one revision per identity, like the stored repository.
  final created = <TaskDraft>[];
  @override
  Future<void> saveGoal(
    Goal goal, {
    int? expected,
    List<TaskDraft> newTasks = const [],
  }) async {
    if (saveFailure case final failure?) throw failure;
    final at = goals.indexWhere((g) => g.id == goal.id);
    if (expected == null ? at >= 0 : at < 0) {
      throw GoalFailure(expected == null ? 'conflict' : 'notFound');
    }
    if (expected != null && goals[at].revision != expected) {
      throw const GoalFailure('conflict');
    }
    created.addAll(newTasks);
    saves.add((goal, expected));
    final stored = revised(goal, expected == null ? 0 : expected + 1);
    at < 0 ? goals.add(stored) : goals[at] = stored;
    changed.add(goal.id);
  }

  /// Like the stored repository, checks nothing about the task.
  @override
  Future<void> link(GoalId goalId, TaskId taskId, {String? metricId}) async {
    final goal = await loadGoal(goalId);
    await _relink(goal, [
      ...goal.tasks,
      GoalTaskLink(taskId, metricId: metricId),
    ]);
  }

  @override
  Future<void> unlink(GoalId goalId, TaskId taskId) async {
    final goal = await loadGoal(goalId);
    if (!goal.tasks.any((t) => t.taskId == taskId)) {
      throw const GoalFailure('notFound');
    }
    await _relink(goal, [
      for (final t in goal.tasks)
        if (t.taskId != taskId) t,
    ]);
  }

  Future<void> _relink(Goal goal, List<GoalTaskLink> tasks) async {
    if (saveFailure case final failure?) throw failure;
    if (goal.state == GoalState.archived) {
      throw const GoalFailure('validation', {'state': 'archived'});
    }
    goals[goals.indexWhere((g) => g.id == goal.id)] = revised(
      goal.copyWith(tasks: tasks),
      goal.revision + 1,
    );
    changed.add(goal.id);
  }

  /// A simplified lifecycle: the stored repository's break handling is covered
  /// by its own tests.
  @override
  Future<void> setState(
    GoalId id,
    GoalState state,
    LocalDate today,
    int expected,
  ) async {
    if (saveFailure case final failure?) throw failure;
    final goal = await loadGoal(id);
    if (goal.revision != expected) throw const GoalFailure('conflict');
    final yesterday = today.addDays(-1);
    final breaks = [
      for (final b in goal.breaks)
        if (b.kind == GoalBreakKind.pause && b.until == null)
          if (state == GoalState.active && yesterday.compareTo(b.from) < 0)
            ...const <GoalBreak>[]
          else if (state == GoalState.active)
            GoalBreak(id: b.id, kind: b.kind, from: b.from, until: yesterday)
          else
            b
        else
          b,
      if (state == GoalState.paused)
        GoalBreak(id: 'pause', kind: GoalBreakKind.pause, from: today),
    ];
    goals[goals.indexWhere((g) => g.id == id)] = revised(
      goal.copyWith(
        state: state,
        breaks: breaks,
        archivedOn: state == GoalState.archived ? today : null,
        clearArchivedOn: state != GoalState.archived,
      ),
      goal.revision + 1,
    );
    changed.add(id);
  }

  @override
  Future<void> deleteGoal(GoalId id, int expected) async {
    if (deleteFailure case final failure?) throw failure;
    final goal = await loadGoal(id);
    if (goal.revision != expected) throw const GoalFailure('conflict');
    goals.removeWhere((g) => g.id == id);
    changed.add(id);
  }

  @override
  Stream<GoalId> get changes => changed.stream;

  @override
  Future<List<Goal>> loadGoals({bool includeArchived = false}) async {
    if (failure case final failure?) throw failure;
    return [
      for (final goal in goals)
        if (includeArchived || goal.state != GoalState.archived) goal,
    ];
  }

  @override
  Future<List<Goal>> loadGoalsForTask(
    TaskId taskId, {
    bool includeArchived = false,
  }) async => [
    for (final goal in await loadGoals(includeArchived: includeArchived))
      if (goal.tasks.any((t) => t.taskId == taskId)) goal,
  ];

  @override
  Future<Goal> loadGoal(GoalId id) async =>
      goals.where((g) => g.id == id).firstOrNull ??
      (throw const GoalFailure('notFound'));
}

/// Answers like the stored repository, with days in UTC, and remembers what
/// was asked for.
class FakeLogs extends Fake implements TrackingRepository {
  final List<TaskType> taskTypes = [];
  final List<ActivityLog> logs = [];
  final Map<String, TrackingSetup> setups = {};

  /// Titles by task, where they differ from the identity.
  final Map<String, String> titles = {};

  /// Tag names, in name order, and the tags of each task.
  final Map<String, String> tagNames = {};
  final Map<String, Set<String>> taskTags = {};
  final List<(String, LocalDateRange?)> logRequests = [];
  final List<Set<String>> setupRequests = [];
  TrackingFailure? failure;
  final changed = StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get changes => changed.stream;

  @override
  Future<List<TaskType>> loadTypes() async {
    if (failure case final failure?) throw failure;
    return taskTypes;
  }

  @override
  Future<List<ActivityLog>> loadLogs(
    Set<String> taskIds, {
    LocalDateRange? range,
    StartOfDay startOfDay = deviceStartOfDay,
  }) async {
    if (failure case final failure?) throw failure;
    logRequests.add((_listed(taskIds), range));
    return [
      for (final log in logs)
        if (taskIds.contains(log.taskId) &&
            (range == null ||
                range.contains(localDateOf(log.recordedAt, startOfDay)) ||
                elapsedByDate(
                  log.segments,
                  startOfDay,
                ).keys.any(range.contains)))
          log,
    ];
  }

  @override
  Future<List<TrackedTask>> loadTasks() async {
    if (failure case final failure?) throw failure;
    return [
      for (final MapEntry(:key, :value) in setups.entries)
        (id: key, title: titles[key] ?? key, setup: value),
    ]..sort((a, b) => a.title.compareTo(b.title));
  }

  @override
  Future<({List<TrackedTask> tasks, TaskTags tags})> loadTaggedTasks() async =>
      (tasks: await loadTasks(), tags: (names: tagNames, byTask: taskTags));

  @override
  Future<Map<String, TrackingSetup>> loadSetups(Set<String> taskIds) async {
    setupRequests.add(taskIds);
    return {for (final id in taskIds) id: ?setups[id]};
  }
}

class FakeCompletions extends FakeTaskRepository {
  final List<CompletedOccurrence> completed = [];
  final List<(String, LocalDateRange)> requests = [];

  /// Reports a change to the occurrences.
  void changeOccurrences() =>
      announce(TaskChange(taskIds: const {}, dates: const {}));

  @override
  Future<TaskResult<List<CompletedOccurrence>>> loadCompletedOccurrences(
    Set<TaskId> taskIds,
    LocalDateRange range,
  ) async {
    requests.add((_listed(taskIds), range));
    if (failNext case final failure?) return TaskError(failure);
    return TaskSuccess([
      for (final o in completed)
        if (taskIds.contains(o.taskId) && range.contains(o.effectiveDate)) o,
    ]);
  }
}

/// A calendar in which days begin at midnight UTC.
DateTime utcStartOfDay(LocalDate date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Four planned days through Wednesday, three of them completed.
void addRateOccurrences(FakeTaskRepository tasks) {
  final taskId = TaskId('study');
  for (var i = 0; i < 4; i++) {
    final id = OccurrenceId('rate-$i');
    final date = LocalDate(2027, 1, 17 + i);
    tasks.occurrences[id] = TaskOccurrence(
      id: id,
      taskId: taskId,
      scheduledDate: date,
      effectiveDate: date,
      completed: i < 3,
    );
  }
}

TaskType studyType() =>
    builtinTaskTypes().singleWhere((t) => t.name == 'Study');

/// An hour-based log of [taskId] at noon on [date].
ActivityLog studyLog(
  String id,
  LocalDate date, {
  String taskId = 'study',
  num hours = 1,
}) => ActivityLog(
  id: id,
  taskId: taskId,
  recordedAt: DateTime.utc(date.year, date.month, date.day, 12),
  type: studyType(),
  values: {'duration': hours * 3600},
);

/// A goal starting on Monday 2027-01-04, in the week beginning 01-03.
Goal testGoal(
  String id, {
  GoalMeasureKind kind = GoalMeasureKind.time,
  GoalCadence cadence = GoalCadence.week,
  LocalDate? start,
  LocalDate? end,
  GoalState state = GoalState.active,
  LocalDate? archivedOn,
  List<String> tasks = const ['study'],
  String? metric,
  double target = 36000,
}) => Goal(
  id: GoalId(id),
  title: id,
  measure: GoalMeasure(kind, unit: metric == null ? null : 'pages'),
  cadence: cadence,
  startDate: start ?? LocalDate(2027, 1, 4),
  endDate: end,
  state: state,
  archivedOn: archivedOn,
  tasks: [for (final t in tasks) GoalTaskLink(TaskId(t), metricId: metric)],
  targets: [GoalTarget(start ?? LocalDate(2027, 1, 4), target)],
);

/// [goal] as another stored revision.
Goal revised(Goal goal, int revision, {String? title}) => Goal(
  id: goal.id,
  title: title ?? goal.title.value,
  description: goal.description,
  measure: goal.measure,
  cadence: goal.cadence,
  startDate: goal.startDate,
  endDate: goal.endDate,
  state: goal.state,
  archivedOn: goal.archivedOn,
  revision: revision,
  sourceTypeId: goal.sourceTypeId,
  sourceFieldId: goal.sourceFieldId,
  tasks: goal.tasks,
  targets: goal.targets,
  breaks: goal.breaks,
);

/// A goal calculation on the calling isolate, for tests whose clock is faked
/// and could never receive a worker's answer.
Future<GoalCalculated> calculateInline(GoalCalculation input) async =>
    calculateGoals(input);
