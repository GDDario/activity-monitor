import 'package:material_ui/material_ui.dart';

import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/progress/progress_strings.dart';

/// What the active goals of one cadence and measure add up to (REQ-GOL-039).
class GoalTotalsRow extends StatelessWidget {
  const GoalTotalsRow({super.key, required this.total});

  final GoalTotal total;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(ActivitySpace.md),
        decoration: BoxDecoration(
          color: palette.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ActivitySpace.xs,
          children: [
            Text(
              strings.total(total.measure, total.unit),
              style: theme.textTheme.labelLarge,
            ),
            Text(
              strings.amount(
                total.measure,
                total.unit,
                total.actual,
                total.target,
              ),
              style: theme.textTheme.headlineSmall,
            ),
            if (total.overlaps)
              Text(strings.overlap, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
