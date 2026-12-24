import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/progress/progress_strings.dart';

/// One goal in the list: its current period, or only its identity when
/// [progress] is `null`, as for archived goals.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, this.progress, this.onTap});

  final Goal goal;
  final GoalProgress? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final current = progress?.current;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(ActivitySpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: ActivitySpace.sm,
            children: [
              Text(goal.title.value, style: theme.textTheme.headlineSmall),
              Wrap(
                spacing: ActivitySpace.sm,
                runSpacing: ActivitySpace.sm,
                children: [
                  if (goal.state == GoalState.paused)
                    _Pill(strings.paused, palette.neutralBadge),
                  if (goal.state == GoalState.archived) ...[
                    _Pill(strings.archived, palette.neutralBadge),
                    _Pill(strings.cadence(goal.cadence), palette.neutralBadge),
                  ],
                  if (current?.result case final result?)
                    _Pill(strings.result(result), switch (result) {
                      GoalResult.met ||
                      GoalResult.exceeded => palette.selectedBadge,
                      GoalResult.notMet => palette.mediumBadge,
                      GoalResult.inProgress ||
                      GoalResult.onBreak => palette.neutralBadge,
                    }),
                ],
              ),
              if (progress != null && current == null)
                Text(
                  strings.starts(goal.startDate),
                  style: theme.textTheme.bodyMedium,
                ),
              if (current != null) ..._period(context, current),
              if (goal.tasks.isEmpty)
                Text(
                  strings.noTasks,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.mutedInk,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _period(BuildContext context, GoalPeriodResult period) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final amount = strings.amount(
      goal.measure.kind,
      goal.measure.unit,
      period.actual,
      period.target,
    );
    final percent = period.percent;
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ActivitySpace.md,
        children: [
          Text(amount, style: theme.textTheme.bodyMedium),
          if (percent != null)
            Text(strings.percent(percent), style: theme.textTheme.labelLarge),
        ],
      ),
      if (percent == null)
        Text(
          strings.noTarget,
          style: theme.textTheme.bodySmall?.copyWith(color: palette.mutedInk),
        )
      else
        Semantics(
          container: true,
          image: true,
          label: '${goal.title.value}: $amount, ${strings.percent(percent)}',
          child: ExcludeSemantics(
            child: LinearProgressIndicator(
              value: math.min(percent / 100, 1),
              minHeight: 8,
              borderRadius: BorderRadius.circular(99),
              color: palette.primary,
              backgroundColor: palette.surfaceStrong,
            ),
          ),
        ),
    ];
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(label, style: Theme.of(context).textTheme.labelMedium),
  );
}
