import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/daily_overview.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/summary_fact.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/progress/widgets/week_goals_card.dart';
import 'package:app/ui/tasks/widgets/task_facts.dart';

/// The rhythm of the day on one row of facts, wrapping when it does not fit.
class DesktopSummary extends StatelessWidget {
  const DesktopSummary({super.key, required this.progress});
  final DailyProgress progress;

  @override
  Widget build(BuildContext context) {
    final l = HomeLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final next = progress.next;
    final window = next?.occurrence.timeWindow;
    final ring = Semantics(
      label: l.text('progress'),
      value: '${progress.percentage}%',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: 52,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CircularProgressIndicator(
                  value: progress.fraction,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  color: palette.soloIndicator,
                  backgroundColor: palette.surfaceStrong,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${progress.percentage}%',
                    style: theme.labelMedium?.copyWith(color: palette.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget fact(String name, String value) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
          child: MergeSemantics(
            child: SummaryFact(name: name, value: value),
          ),
        );
        final rhythm = Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            ring,
            Flexible(
              child: fact(
                l.text('rhythm'),
                l.completed(progress.completed, progress.total),
              ),
            ),
          ],
        );
        final upcoming = fact(
          l.text('next'),
          next == null || window == null
              ? l.text('noNext')
              : '${taskTimeOfDay(context, window.startMinute)} · '
                    '${next.task.title.value}',
        );
        final companions = fact(
          l.text('withCompanions'),
          l.tasks(progress.collaborative),
        );
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // With room for one row, a long title of the next activity wraps so
        // that the other facts stay beside it.
        final oneRow = constraints.maxWidth >= 600 * scale;
        return Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            rhythm,
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: oneRow
                    ? constraints.maxWidth * .24
                    : constraints.maxWidth,
              ),
              child: upcoming,
            ),
            companions,
            const WeekGoalsFact(),
          ],
        );
      },
    );
  }
}
