import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// A goal the task does not feed yet, as the picker offers it.
class GoalLinkOption {
  const GoalLinkOption({
    required this.goal,
    required this.refusal,
    required this.metrics,
    required this.otherUnits,
    required this.metricId,
  });
  final Goal goal;

  /// Why the task cannot provide the goal's measure; `null` if it can.
  final GoalTaskRefusal? refusal;

  /// The metrics of the task in the unit of a numeric or level goal.
  final List<TrackingMetric> metrics;

  /// The units of its metrics, when none is the goal's.
  final List<String> otherUnits;

  /// The metric a link would count; `null` unless the goal is numeric or a
  /// level.
  final String? metricId;
}

/// The goals one task feeds, with linking and unlinking (REQ-GOL-043). Archived
/// goals are read-only, so they are neither listed nor offered.
///
/// [link] only accepts a task that can provide the goal's measure
/// (REQ-GOL-018, REQ-GOL-019), because storage does not check it.
class TaskGoalsViewModel extends ChangeNotifier {
  TaskGoalsViewModel(this.contributions, this.taskId) {
    _subscriptions = [
      for (final changes in <Stream<Object?>>[
        contributions.goals.changes,
        contributions.tracking.changes,
        contributions.tasks.changes,
      ])
        changes.listen((_) => unawaited(load())),
    ];
  }

  final LoadTaskContributions contributions;
  final TaskId taskId;
  late final List<StreamSubscription<Object?>> _subscriptions;
  List<TaskContribution>? _linked;
  List<GoalLinkOption> _options = const [];
  final Map<GoalId, String> _chosen = {};
  bool _loading = false, _unavailable = false, _busy = false;
  bool _disposed = false;
  int _sequence = 0;
  String? _failure;

  /// The active and paused goals the task feeds; `null` until loaded once.
  List<TaskContribution>? get linked => _linked;

  /// The other active and paused goals, oldest first.
  List<GoalLinkOption> get options => [
    for (final option in _options) _withChoice(option),
  ];

  bool get loading => _loading;

  /// Whether the latest load failed; earlier results are kept.
  bool get unavailable => _unavailable;

  /// Whether a link is being changed.
  bool get busy => _busy;

  /// Why the latest change was not stored: `incompatible`, `conflict`,
  /// `notFound`, `archived`, or `storageUnavailable`.
  String? get failure => _failure;

  Future<void> load() async {
    if (_disposed) return;
    final sequence = ++_sequence;
    _loading = true;
    _notify();
    (List<TaskContribution>, List<GoalLinkOption>)? result;
    try {
      result = await _read();
    } catch (_) {
      // Reported without details, which could hold what the user recorded.
    }
    if (_disposed || sequence != _sequence) return;
    if (result case (final linked, final options)) {
      _linked = linked;
      _options = options;
    }
    _unavailable = result == null;
    _loading = false;
    _notify();
  }

  /// Forgets why an earlier change was not stored.
  void dismissFailure() {
    if (_failure == null) return;
    _failure = null;
    _notify();
  }

  /// Chooses what a numeric goal would add up from this task.
  void chooseMetric(GoalId id, String metricId) {
    final option = _options.where((o) => o.goal.id == id).firstOrNull;
    if (option == null || !option.metrics.any((m) => m.id == metricId)) return;
    _chosen[id] = metricId;
    _notify();
  }

  /// Links the task to the goal [id]. Returns whether it was stored.
  Future<bool> link(GoalId id) => _store(() async {
    // The goal and the task's type may have changed since they were listed.
    final goal = await contributions.goals.loadGoal(id);
    if (goal.sourceTypeId != null) throw const GoalFailure('incompatible');
    final setup = await _setup();
    final option = _option(goal, await _history(), setup);
    final chosen = _withChoice(option);
    if (chosen.refusal != null) throw const GoalFailure('incompatible');
    await contributions.goals.link(id, taskId, metricId: chosen.metricId);
  });

  /// Removes the task from the goal [id], even if it was its last one. Returns
  /// whether it was stored.
  Future<bool> unlink(GoalId id) =>
      _store(() => contributions.goals.unlink(id, taskId));

  Future<bool> _store(Future<void> Function() change) async {
    if (_busy || _disposed) return false;
    _busy = true;
    _failure = null;
    _notify();
    try {
      await change();
    } on GoalFailure catch (e) {
      _failure = switch (e) {
        _ when e.fields['state'] == 'archived' => 'archived',
        // The goal or the task is no longer what was shown.
        GoalFailure(code: 'validation') => 'conflict',
        _ => e.code,
      };
    } catch (_) {
      _failure = 'storageUnavailable';
    }
    await load();
    _busy = false;
    _notify();
    return _failure == null;
  }

  Future<(List<TaskContribution>, List<GoalLinkOption>)> _read() async {
    final linked = await contributions.execute(taskId);
    final goals = await contributions.goals.loadGoals();
    final setup = await _setup();
    final history = await _history();
    return (
      linked,
      [
        for (final goal in goals)
          if (goal.sourceTypeId == null &&
              !goal.tasks.any((t) => t.taskId == taskId))
            _option(goal, history, setup),
      ],
    );
  }

  Future<TrackingSetup> _setup() async =>
      (await contributions.tracking.loadSetups({taskId.value}))[taskId.value] ??
      (throw const GoalFailure('notFound'));

  /// Some metrics, such as exercise repetitions, only show in the history.
  Future<List<ActivityLog>> _history() => contributions.tracking.loadLogs({
    taskId.value,
  }, startOfDay: contributions.startOfDay);

  GoalLinkOption _option(
    Goal goal,
    List<ActivityLog> history,
    TrackingSetup setup,
  ) {
    final kind = goal.measure.kind;
    final level = kind == GoalMeasureKind.level;
    final all = level
        ? goalLevelMetrics(setup, history)
        : goalRecordedMetrics(setup, history);
    final additive = [
      for (final metric in all)
        if (metric.additive) metric,
    ];
    final refusal = level && goal.tasks.isNotEmpty
        ? GoalTaskRefusal.oneTaskOnly
        : goalTaskRefusal(kind, goal.measure.unit, setup, all);
    final matching = [
      if (level || kind == GoalMeasureKind.metric)
        for (final metric in level ? all : additive)
          if (metric.unit == goal.measure.unit) metric,
    ];
    return GoalLinkOption(
      goal: goal,
      refusal: refusal,
      metrics: matching,
      otherUnits: refusal == GoalTaskRefusal.unitMismatch
          ? ({for (final m in additive) m.unit}.toList()..sort())
          : const [],
      metricId: matching.firstOrNull?.id,
    );
  }

  /// [option] with the metric the user chose, while the task still has it.
  GoalLinkOption _withChoice(GoalLinkOption option) {
    final chosen = _chosen[option.goal.id];
    if (!option.metrics.any((m) => m.id == chosen)) return option;
    return GoalLinkOption(
      goal: option.goal,
      refusal: option.refusal,
      metrics: option.metrics,
      otherUnits: option.otherUnits,
      metricId: chosen,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
