import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// The details of one goal and its lifecycle actions (REQ-GOL-025, REQ-GOL-042).
/// It recalculates whenever goals, logs, or occurrences change, so that the
/// history reflects every action.
///
/// Archived goals are read-only: only [restore] and [delete] act on them.
class GoalDetailViewModel extends ChangeNotifier {
  GoalDetailViewModel(this.progress, this.id) {
    _subscriptions = [
      for (final changes in <Stream<Object?>>[
        progress.goals.changes,
        progress.tracking.changes,
        progress.tasks.changes,
      ])
        changes.listen((_) => unawaited(load())),
    ];
  }

  final LoadGoalProgress progress;
  final GoalId id;
  late final List<StreamSubscription<Object?>> _subscriptions;
  GoalStanding? _standing;
  Map<String, String> _titles = const {};
  bool _loading = false, _unavailable = false, _gone = false;
  bool _busy = false, _deleted = false, _disposed = false;
  String? _failure;
  int _sequence = 0;
  Future<void>? _latest;

  bool get loading => _loading;

  /// Whether the latest load failed; earlier results are kept.
  bool get unavailable => _unavailable;

  /// Whether the goal no longer exists.
  bool get gone => _gone;

  /// Whether an action is being saved.
  bool get busy => _busy;

  /// Whether the goal was deleted by [delete].
  bool get deleted => _deleted;

  /// Why the latest action did not apply: a goal failure code, or `archived`.
  String? get failure => _failure;

  /// `null` until the goal was loaded once.
  GoalStanding? get standing => _standing;

  /// The title of a linked task; `null` when it is not known.
  String? titleOf(TaskId taskId) => _titles[taskId.value];

  void dismissFailure() {
    if (_failure == null) return;
    _failure = null;
    notifyListeners();
  }

  /// Loads the goal. Completes when the latest load has finished, also if a
  /// newer one superseded this call.
  Future<void> load() {
    if (_disposed) return Future.value();
    final latest = _latest = _load(++_sequence);
    return latest;
  }

  Future<void> _load(int sequence) async {
    _loading = true;
    notifyListeners();
    GoalStanding? standing;
    Map<String, String>? titles;
    var gone = false;
    try {
      standing = await progress.execute(id);
      titles = {
        for (final task in await progress.tracking.loadTasks())
          task.id: task.title,
      };
    } on GoalFailure catch (e) {
      gone = e.code == 'notFound';
    } catch (_) {
      // Reported without details, which could hold what the user recorded.
    }
    if (_disposed) return;
    if (sequence != _sequence) return _latest;
    if (!gone) _standing = standing ?? _standing;
    _titles = titles ?? _titles;
    _gone = gone;
    _unavailable = !gone && (standing == null || titles == null);
    _loading = false;
    notifyListeners();
  }

  Future<void> pause() => _change(GoalState.paused);
  Future<void> resume() => _change(GoalState.active);
  Future<void> archive() => _change(GoalState.archived);
  Future<void> restore() => _change(GoalState.active);

  /// Removes the goal; recorded activity is untouched.
  Future<void> delete() => _act((goal) async {
    await progress.goals.deleteGoal(id, goal.revision);
    _deleted = true;
  });

  Future<void> _change(GoalState state) => _act((goal) {
    final archived = goal.state == GoalState.archived;
    // Archived goals only leave the archive.
    if (archived && state != GoalState.active) {
      throw const GoalFailure('archived');
    }
    return progress.goals.setState(
      id,
      state,
      localDateOf(progress.clock(), progress.startOfDay),
      goal.revision,
    );
  });

  Future<void> _act(Future<void> Function(Goal goal) action) async {
    final goal = _standing?.goal;
    if (goal == null || _busy || _disposed) return;
    _busy = true;
    _failure = null;
    notifyListeners();
    try {
      await action(goal);
    } on GoalFailure catch (e) {
      _failure = e.code;
    } on TrackingFailure {
      _failure = 'storageUnavailable';
    } catch (_) {
      _failure = 'storageUnavailable';
    }
    _busy = false;
    if (_disposed) return;
    // Shows the stored state, also after a conflict.
    if (!_deleted) await load();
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
