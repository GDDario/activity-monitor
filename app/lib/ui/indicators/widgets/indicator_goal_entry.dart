import 'package:material_ui/material_ui.dart';

import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/widgets/indicator_bar.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';

/// One goal of Goals reached: its name, state, amount and progress.
class IndicatorGoalEntry extends StatelessWidget {
  const IndicatorGoalEntry(this.standing, {super.key});

  final GoalStanding standing;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final palette = ActivityPalette.of(context);
    final text = Theme.of(context).textTheme;
    final caption = text.bodySmall?.copyWith(color: palette.subtleText);
    final status = strings.goalStatus(standing);
    final percent = standing.progress.current?.percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  standing.goal.title.value,
                  style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (status.isNotEmpty)
                  GoalPill(
                    status,
                    color: goalResultColor(
                      palette,
                      standing.progress.current?.result,
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 10,
              children: [
                Text(strings.goalAmount(standing), style: caption),
                if (percent != null)
                  Text(
                    strings.progress.percent(percent),
                    style: caption?.copyWith(fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ],
        ),
        if (standing.progress.current?.barPercent case final filled?)
          IndicatorBar(filled / 100),
      ],
    );
  }
}
