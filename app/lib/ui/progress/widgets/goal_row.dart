import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';

/// One goal in the wide list: its current period, or only its identity when
/// [progress] is `null`, as for archived goals.
class GoalRow extends StatelessWidget {
  const GoalRow({
    super.key,
    required this.goal,
    this.progress,
    this.selected,
    this.onTap,
  });

  final Goal goal;
  final GoalProgress? progress;

  /// `null` while goals cannot be selected for a pane.
  final bool? selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final muted = theme.bodySmall?.copyWith(color: palette.subtleText);
    final current = progress?.current;
    final result = current?.result;
    final percent = current?.percent;
    final amount = current == null
        ? null
        : strings.periodAmount(goal.measure, current);
    final name = Text(
      goal.title.value,
      style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    final on = selected ?? false;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: on
            ? palette.selectedBadge.withValues(alpha: .6)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            // The bar at the start marks the selection by more than color.
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  width: 3,
                  color: on ? palette.primary : Colors.transparent,
                ),
                bottom: BorderSide(color: palette.border),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(9, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (progress == null)
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      name,
                      Text(strings.archivedOf(goal.cadence), style: muted),
                    ],
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          name,
                          if (goal.state == GoalState.paused)
                            GoalPill(strings.paused),
                          if (result != null)
                            GoalPill(
                              strings.result(result),
                              color: goalResultColor(palette, result),
                            ),
                        ],
                      ),
                      if (amount != null)
                        Wrap(
                          spacing: 12,
                          children: [
                            Text(amount, style: theme.bodyMedium),
                            if (percent != null)
                              Text(
                                strings.percent(percent),
                                style: theme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                if (progress != null && current == null)
                  Text(strings.starts(goal.startDate), style: muted),
                if (current != null && current.target == null)
                  Text(strings.noTarget, style: muted),
                if (current != null)
                  if (strings.limitStanding(goal.measure, current)
                      case final line?)
                    Text(line, style: theme.bodyMedium),
                if (current?.barPercent case final filled?)
                  GoalBar(
                    percent: filled,
                    label:
                        '${goal.title.value}: '
                        '${strings.barLabel(goal.measure, current!)}',
                  ),
                if (strings.sourceLine(goal, progress) case final line?)
                  Text(line, style: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
