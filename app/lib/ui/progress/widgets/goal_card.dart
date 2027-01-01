import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';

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
                  if (goal.state == GoalState.paused) GoalPill(strings.paused),
                  if (goal.state == GoalState.archived) ...[
                    GoalPill(strings.archived),
                    GoalPill(strings.cadence(goal.cadence)),
                  ],
                  if (current?.result case final result?)
                    GoalPill(
                      strings.result(result),
                      color: goalResultColor(palette, result),
                    ),
                ],
              ),
              if (progress != null && current == null)
                Text(
                  strings.starts(goal.startDate),
                  style: theme.textTheme.bodyMedium,
                ),
              if (current != null) ..._period(context, current),
              if (strings.sourceLine(goal, progress) case final line?)
                Text(
                  line,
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
    final amount = strings.periodAmount(goal.measure, period);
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
      if (period.target == null)
        Text(
          strings.noTarget,
          style: theme.textTheme.bodySmall?.copyWith(color: palette.mutedInk),
        )
      else ...[
        if (strings.limitStanding(goal.measure, period) case final line?)
          Text(line, style: theme.textTheme.bodyMedium),
        if (period.barPercent case final filled?)
          GoalBar(
            percent: filled,
            label:
                '${goal.title.value}: '
                '${strings.barLabel(goal.measure, period)}',
          ),
      ],
    ];
  }
}
