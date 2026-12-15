import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';

/// The current goals of one cadence and their totals.
typedef GoalGroup = ({
  GoalCadence cadence,
  List<GoalTotal> totals,
  List<GoalStanding> goals,
});

/// The Goals list. It recalculates whenever goals, logs, or occurrences change,
/// when a new day begins, and when the app is resumed.
class ProgressViewModel extends ChangeNotifier {
  ProgressViewModel(this.progress) {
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
  late final List<StreamSubscription<Object?>> _subscriptions;
  Timer? _newDay;
  GoalOverview? _overview;
  bool _loading = false, _unavailable = false, _showArchived = false;
  bool _disposed = false;
  int _sequence = 0;

  bool get loading => _loading;

  /// Whether the latest load failed; earlier results are kept.
  bool get unavailable => _unavailable;
  bool get showArchived => _showArchived;

  /// The active and paused goals by cadence, shortest cadence first; `null`
  /// until goals were loaded once.
  List<GoalGroup>? get groups {
    final overview = _overview;
    if (overview == null) return null;
    return [
      for (final cadence in GoalCadence.values)
        if (overview.goals.any((g) => g.goal.cadence == cadence))
          (
            cadence: cadence,
            totals: [
              for (final total in overview.totals)
                if (total.cadence == cadence) total,
            ],
            goals: [
              for (final standing in overview.goals)
                if (standing.goal.cadence == cadence) standing,
            ],
          ),
    ];
  }

  List<Goal> get archived => _overview?.archived ?? const [];

  void toggleArchived() {
    _showArchived = !_showArchived;
    notifyListeners();
  }

  Future<void> load() async {
    if (_disposed) return;
    final sequence = ++_sequence;
    _loading = true;
    notifyListeners();
    GoalOverview? overview;
    try {
      overview = await progress.executeAll(includeArchived: true);
    } catch (_) {
      // Reported without details, which could hold what the user recorded.
    }
    if (_disposed || sequence != _sequence) return;
    _overview = overview ?? _overview;
    _unavailable = overview == null;
    _loading = false;
    _awaitNewDay();
    notifyListeners();
  }

  void setResumed(bool resumed) {
    _newDay?.cancel();
    if (resumed) unawaited(load());
  }

  void _awaitNewDay() {
    _newDay?.cancel();
    final now = progress.clock().toLocal();
    _newDay = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () => unawaited(load()),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _newDay?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
