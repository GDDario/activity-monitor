import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

export 'package:app/domain/use_cases/goal_progress.dart' show GoalStanding;

/// What the Goals list shows.
class GoalOverview {
  GoalOverview({
    required List<GoalStanding> goals,
    required List<GoalTotal> totals,
    List<Goal> archived = const [],
  }) : goals = List.unmodifiable(goals),
       totals = List.unmodifiable(totals),
       archived = List.unmodifiable(archived);

  /// The active and paused goals, oldest first.
  final List<GoalStanding> goals;
  final List<GoalTotal> totals;

  /// The archived goals, oldest first, when they were asked for. They are not
  /// measured here.
  final List<Goal> archived;
}

/// What a goal calculation needs: plain data that can cross to a worker
/// isolate. [startOfDay] must be a top-level or static function.
class GoalCalculation {
  const GoalCalculation({
    required this.goals,
    required this.activity,
    required this.today,
    required this.startOfDay,
    this.totals = false,
    this.dayOver = false,
  });
  final List<Goal> goals;
  final GoalActivity activity;
  final LocalDate today;
  final StartOfDay startOfDay;

  /// Whether [GoalCalculated.totals] is wanted.
  final bool totals;
  final bool dayOver;
}

/// The progress of each calculated goal, in the order given, and the totals
/// when asked for.
class GoalCalculated {
  const GoalCalculated(this.progress, [this.totals = const []]);
  final List<GoalProgress> progress;
  final List<GoalTotal> totals;
}

/// Calculates [input] on the calling isolate.
GoalCalculated calculateGoals(GoalCalculation input) => GoalCalculated(
  [
    for (final goal in input.goals)
      goalProgress(
        goal,
        input.activity,
        input.today,
        startOfDay: input.startOfDay,
        dayOver: input.dayOver,
      ),
  ],
  input.totals
      ? goalTotals(
          input.goals,
          input.activity,
          input.today,
          startOfDay: input.startOfDay,
        )
      : const [],
);

/// Runs a goal calculation, which can be heavy with thousands of logs.
typedef GoalCalculator = Future<GoalCalculated> Function(GoalCalculation input);

/// The name of the worker isolate.
const goalWorkerLabel = 'goal-progress';

/// The default [GoalCalculator]: a worker isolate, so that the interface stays
/// responsive.
Future<GoalCalculated> calculateInWorker(GoalCalculation input) =>
    compute(calculateGoals, input, debugLabel: goalWorkerLabel);

/// Calculates goal progress from the activity recorded at the time of the call,
/// so that every change to it shows up (REQ-GOL-026).
///
/// Both operations throw a [GoalFailure] with `storageUnavailable` when goals or
/// activity cannot be read.
class LoadGoalProgress {
  LoadGoalProgress(
    this.goals,
    this.tracking,
    this.tasks, {
    required this.clock,
    this.startOfDay = deviceStartOfDay,
    this.calculate = calculateInWorker,
  });

  final GoalRepository goals;
  final TrackingRepository tracking;
  final TaskRepository tasks;
  final DateTime Function() clock;
  final StartOfDay startOfDay;
  final GoalCalculator calculate;

  /// The goal [id], archived or not. Throws a [GoalFailure] with `notFound` if
  /// there is no such goal.
  Future<GoalStanding> execute(
    GoalId id, {
    LocalDate? asOf,
    bool dayOver = false,
  }) async {
    final goal = await goals.loadGoal(id);
    final today = asOf ?? localDateOf(clock(), startOfDay);
    final activity = await loadGoalActivity(
      [goal],
      today,
      tracking: tracking,
      tasks: tasks,
      startOfDay: startOfDay,
    );
    final result = await calculate(
      GoalCalculation(
        goals: [goal],
        activity: activity,
        today: today,
        startOfDay: startOfDay,
        dayOver: dayOver,
      ),
    );
    return (goal: goal, progress: result.progress.single);
  }

  Future<GoalOverview> executeAll({
    bool includeArchived = false,
    LocalDate? asOf,
    bool dayOver = false,
  }) async {
    final stored = await goals.loadGoals(includeArchived: includeArchived);
    final listed = [
      for (final goal in stored)
        if (goal.state != GoalState.archived) goal,
    ];
    final today = asOf ?? localDateOf(clock(), startOfDay);
    final activity = await loadGoalActivity(
      listed,
      today,
      tracking: tracking,
      tasks: tasks,
      startOfDay: startOfDay,
    );
    final result = await calculate(
      GoalCalculation(
        goals: listed,
        activity: activity,
        today: today,
        startOfDay: startOfDay,
        totals: true,
        dayOver: dayOver,
      ),
    );
    return GoalOverview(
      goals: [
        for (final (i, goal) in listed.indexed)
          (goal: goal, progress: result.progress[i]),
      ],
      totals: result.totals,
      archived: [
        for (final goal in stored)
          if (goal.state == GoalState.archived) goal,
      ],
    );
  }
}

/// The activity from which all of [goals] can be measured as of [today], with
/// each log and occurrence once and the current setup of every counted task.
/// [only] narrows the tasks that goals over a type count.
///
/// Throws a [GoalFailure] with `storageUnavailable` if it cannot be read.
Future<GoalActivity> loadGoalActivity(
  List<Goal> goals,
  LocalDate today, {
  required TrackingRepository tracking,
  required TaskRepository tasks,
  required StartOfDay startOfDay,
  TaskId? only,
}) async {
  final typed = goals.any((g) => g.sourceTypeId != null);
  if (!typed && _taskIds(goals, const {}).isEmpty) return const GoalActivity();
  final metric = goals.where((g) => g.measure.kind == GoalMeasureKind.metric);
  final occurrence = goals
      .where((g) => g.measure.kind == GoalMeasureKind.occurrences)
      .toList();
  final rate = goals
      .where((g) => g.measure.kind == GoalMeasureKind.completionRate)
      .toList();
  final logged = goals
      .where(
        (g) =>
            g.measure.kind != GoalMeasureKind.metric &&
            g.measure.kind != GoalMeasureKind.occurrences &&
            g.measure.kind != GoalMeasureKind.completionRate &&
            g.measure.kind != GoalMeasureKind.finishedTasks,
      )
      .toList();
  try {
    Map<String, TaskType>? types;
    final Map<TaskId, TrackingSetup> setups;
    if (typed) {
      types = {for (final type in await tracking.loadTypes()) type.id: type};
      setups = {
        // A goal over a type may count any task.
        for (final task in await tracking.loadTasks())
          if (only == null || task.id == only.value)
            TaskId(task.id): task.setup,
      };
    } else {
      final loaded = await tracking.loadSetups(_taskIds(goals, const {}));
      setups = {
        for (final entry in loaded.entries) TaskId(entry.key): entry.value,
      };
    }
    // Values such as pages read depend on earlier logs, so metric goals need
    // the full history of their tasks. Those tasks are not asked for again.
    final full = _taskIds(metric, setups);
    final spanned = _taskIds(logged, setups).difference(full);
    final logs = [
      if (full.isNotEmpty)
        ...await tracking.loadLogs(full, startOfDay: startOfDay),
      if (spanned.isNotEmpty)
        ...await tracking.loadLogs(
          spanned,
          range: _covering(logged, today),
          startOfDay: startOfDay,
        ),
    ];
    var completed = const <CompletedOccurrence>[];
    final counted = _taskIds(occurrence, setups);
    if (counted.isNotEmpty) {
      final result = await tasks.loadCompletedOccurrences({
        for (final id in counted) TaskId(id),
      }, _covering(occurrence, today));
      completed =
          result.value ?? (throw const GoalFailure('storageUnavailable'));
    }
    var slots = const <OccurrenceSlot>[];
    var schedules = const <TaskScheduleSnapshot>[];
    final startedRate = rate
        .where(
          (g) =>
              g.startDate.compareTo(today) <= 0 &&
              (g.archivedOn == null ||
                  g.archivedOn!.compareTo(g.startDate) >= 0),
        )
        .toList();
    final rateIds = _taskIds(startedRate, setups);
    if (rateIds.isNotEmpty) {
      final range = _rateCovering(startedRate, today);
      final selected = {for (final id in rateIds) TaskId(id)};
      slots =
          (await tasks.loadOccurrenceSlots(range, taskIds: selected)).value ??
          (throw const GoalFailure('storageUnavailable'));
      schedules =
          (await tasks.loadScheduleSnapshot(range, taskIds: selected)).value ??
          (throw const GoalFailure('storageUnavailable'));
    }
    return GoalActivity(
      logs: logs,
      setups: setups,
      types: types,
      occurrences: completed,
      slots: slots,
      schedules: schedules,
    );
  } on TrackingFailure {
    throw const GoalFailure('storageUnavailable');
  }
}

Set<String> _taskIds(Iterable<Goal> goals, Map<TaskId, TrackingSetup> setups) =>
    {for (final goal in goals) ...goalTaskIds(goal, setups)};

LocalDateRange _rateCovering(List<Goal> goals, LocalDate today) {
  LocalDate end(Goal goal) {
    var end = today;
    for (final limit in [goal.endDate, goal.archivedOn]) {
      if (limit != null && limit.compareTo(end) < 0) end = limit;
    }
    return end;
  }

  return LocalDateRange(
    goals.map((g) => g.startDate).reduce((a, b) => a.compareTo(b) <= 0 ? a : b),
    goals.map(end).reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
  );
}

/// The dates from the earliest start to the latest end among the spans of
/// [goals], which must not be empty. A recurring goal reaches the end of the
/// period containing [today], or of its first period before it starts; a fixed
/// goal without an end date reaches the last representable date (REQ-GOL-027).
LocalDateRange _covering(List<Goal> goals, LocalDate today) {
  LocalDate end(Goal goal) => goal.cadence == GoalCadence.fixed
      ? goal.endDate ?? LocalDate(9999, 12, 31)
      : GoalPeriod.containing(
          goal.cadence,
          today.compareTo(goal.startDate) < 0 ? goal.startDate : today,
        ).range.end;
  return LocalDateRange(
    goals.map((g) => g.startDate).reduce((a, b) => a.compareTo(b) <= 0 ? a : b),
    goals.map(end).reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
  );
}
