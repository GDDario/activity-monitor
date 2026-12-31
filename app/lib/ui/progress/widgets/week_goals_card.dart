import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/summary_fact.dart';
import 'package:app/ui/progress/progress_strings.dart';

/// Today's way into this week's goals (REQ-GOL-044). It takes no room while
/// there is nothing to summarize, so Today never waits on goals.
class WeekGoalsCard extends ConsumerWidget {
  const WeekGoalsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(weekGoalsCardViewModelProvider).value;
    if (model == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final summary = model.summary;
        if (summary == null) return const SizedBox.shrink();
        final strings = ProgressStrings.of(context);
        final theme = Theme.of(context);
        final palette = ActivityPalette.of(context);
        return Padding(
          padding: const EdgeInsets.only(top: ActivitySpace.md),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.go(AppDestination.progress.path),
                  child: Padding(
                    padding: const EdgeInsets.all(ActivitySpace.md),
                    // The summary keeps the full width, for narrow windows with
                    // enlarged text.
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          spacing: ActivitySpace.sm,
                          children: [
                            Expanded(
                              child: Text(
                                strings.thisWeek,
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                            Icon(Icons.chevron_right, color: palette.mutedInk),
                          ],
                        ),
                        Text(
                          strings.weekSummary(
                            summary.met,
                            summary.total,
                            summary.inProgress,
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The same summary as a fact of Today's wide summary row.
class WeekGoalsFact extends ConsumerWidget {
  const WeekGoalsFact({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(weekGoalsCardViewModelProvider).value;
    if (model == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final summary = model.summary;
        if (summary == null) return const SizedBox.shrink();
        final strings = ProgressStrings.of(context);
        return MergeSemantics(
          child: Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.go(AppDestination.progress.path),
              child: SummaryFact(
                name: strings.thisWeek,
                // One count per line, so that the facts share a row.
                value: strings
                    .weekSummary(summary.met, summary.total, summary.inProgress)
                    .replaceFirst(' · ', '\n'),
                underlined: true,
              ),
            ),
          ),
        );
      },
    );
  }
}
