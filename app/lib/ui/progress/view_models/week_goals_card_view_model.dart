import 'package:flutter/foundation.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';

/// Where this week's active goals stand. A goal on a break counts in [total]
/// only.
typedef WeekGoalsSummary = ({int met, int inProgress, int total});

/// Summarizes the weekly goals for Today (REQ-GOL-044). Loading and reloading
/// belong to the Goals list it reads.
class WeekGoalsCardViewModel extends ChangeNotifier {
  WeekGoalsCardViewModel(this.goals) {
    goals.addListener(notifyListeners);
  }

  final ProgressViewModel goals;

  /// `null` when there is nothing current to summarize: no active weekly goal
  /// has started, or goals are not loaded or unavailable.
  WeekGoalsSummary? get summary {
    if (goals.unavailable) return null;
    final results = [
      for (final group in goals.groups ?? const <GoalGroup>[])
        if (group.cadence == GoalCadence.week)
          for (final (:goal, :progress) in group.goals)
            if (goal.state == GoalState.active) ?progress.current?.result,
    ];
    if (results.isEmpty) return null;
    return (
      met: results
          .where((r) => r == GoalResult.met || r == GoalResult.exceeded)
          .length,
      inProgress: results.where((r) => r == GoalResult.inProgress).length,
      total: results.length,
    );
  }

  @override
  void dispose() {
    goals.removeListener(notifyListeners);
    super.dispose();
  }
}
