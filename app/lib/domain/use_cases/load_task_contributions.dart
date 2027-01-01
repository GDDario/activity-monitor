import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// A goal fed by a task, and what the task adds to the goal's current period,
/// in seconds for time goals. A missing contribution can mean no reading.
typedef TaskContribution = ({
  Goal goal,
  double? contribution,
  bool hasCurrentPeriod,
  int? planned,
  int? completed,

  /// For a goal over a type: the type, or why it cannot be measured.
  TaskType? sourceType,
  GoalSourceProblem? sourceProblem,
});

/// The active and paused goals that count one task, by link or through its type
/// (REQ-GOL-043).
class LoadTaskContributions {
  LoadTaskContributions(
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

  /// Goals oldest first. Throws a [GoalFailure] with `storageUnavailable` when
  /// goals or activity cannot be read.
  Future<List<TaskContribution>> execute(TaskId taskId) async {
    final stored = await goals.loadGoals();
    final setups = await _setups(stored, taskId);
    final linked = [
      for (final goal in stored)
        if (goalTaskIds(goal, setups).contains(taskId.value)) goal,
    ];
    final today = localDateOf(clock(), startOfDay);
    // Each goal narrowed to this task counts only what the task adds.
    final own = [
      for (final goal in linked)
        goal.copyWith(
          tasks: [...goal.tasks.where((link) => link.taskId == taskId)],
        ),
    ];
    // Goals over a type are narrowed by the activity instead.
    final activity = await loadGoalActivity(
      own,
      today,
      tracking: tracking,
      tasks: tasks,
      startOfDay: startOfDay,
      only: taskId,
    );
    final result = await calculate(
      GoalCalculation(
        goals: own,
        activity: activity,
        today: today,
        startOfDay: startOfDay,
      ),
    );
    return [
      for (final (i, goal) in linked.indexed)
        (
          goal: goal,
          contribution: result.progress[i].current?.actual,
          hasCurrentPeriod: result.progress[i].current != null,
          planned: result.progress[i].current?.planned,
          completed: result.progress[i].current?.completed,
          sourceType: result.progress[i].sourceType,
          sourceProblem: result.progress[i].sourceProblem,
        ),
    ];
  }

  /// The setup of the task, which only goals over a type ask for.
  Future<Map<TaskId, TrackingSetup>> _setups(
    List<Goal> stored,
    TaskId taskId,
  ) async {
    if (stored.every((goal) => goal.sourceTypeId == null)) return const {};
    try {
      final setup = (await tracking.loadSetups({taskId.value}))[taskId.value];
      return {taskId: ?setup};
    } on TrackingFailure {
      throw const GoalFailure('storageUnavailable');
    }
  }
}
