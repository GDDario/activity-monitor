import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/widgets/goal_card.dart';
import 'package:app/ui/progress/widgets/goal_totals_row.dart';

/// The Goals list.
class ProgressView extends ConsumerWidget {
  const ProgressView({super.key, this.onCreateGoal, this.onOpenGoal});

  /// Opens the goal editor. Creating is unavailable while this is `null`.
  final VoidCallback? onCreateGoal;

  /// Opens the details of a goal. Goals cannot be opened while this is `null`.
  final ValueChanged<GoalId>? onOpenGoal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(progressViewModelProvider);
    return ApplicationShell(
      destination: AppDestination.progress,
      child: LoadingRegion(
        loading: state.isLoading && !state.hasValue,
        label: ProgressStrings.of(context).loading,
        waiting: const _Page(children: []),
        placeholder: const _Page(children: [LoadingCard(), LoadingRows()]),
        child: state.when(
          loading: () => const _Page(children: []),
          error: (_, _) => _Page(
            children: [
              _Unavailable(
                // The failure may lie in any of the sources.
                onRetry: () {
                  ref.invalidate(goalRepositoryProvider);
                  ref.invalidate(progressViewModelProvider);
                },
              ),
            ],
          ),
          data: (model) => ListenableBuilder(
            listenable: model,
            builder: (context, _) => _Page(children: _content(context, model)),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, ProgressViewModel model) {
    final strings = ProgressStrings.of(context);
    final groups = model.groups;
    final archived = model.archived;
    final create = FilledButton.icon(
      onPressed: onCreateGoal,
      icon: const Icon(Icons.add),
      label: Text(strings.newGoal),
    );
    VoidCallback? open(GoalId id) =>
        onOpenGoal == null ? null : () => onOpenGoal!(id);
    return [
      LoadingRegion(
        loading: groups == null && !model.unavailable,
        label: strings.loading,
        placeholder: const Column(
          children: [LoadingCard(), SizedBox(height: 12), LoadingRows()],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (model.unavailable) _Unavailable(onRetry: model.load),
            if (groups != null) ...[
              LoadingRegion(
                loading: model.loading,
                label: strings.loading,
                placeholder: const QuietThread(),
                child: const SizedBox.shrink(),
              ),
              if (groups.isEmpty)
                _Invitation(
                  title: archived.isEmpty
                      ? strings.firstGoalTitle
                      : strings.noCurrentTitle,
                  body: archived.isEmpty
                      ? strings.firstGoalBody
                      : strings.noCurrentBody,
                  action: create,
                )
              else
                Align(alignment: AlignmentDirectional.centerEnd, child: create),
              for (final group in groups) ...[
                _Heading(strings.cadence(group.cadence)),
                for (final total in group.totals) GoalTotalsRow(total: total),
                for (final (:goal, :progress) in group.goals)
                  GoalCard(
                    key: ValueKey('goal-${goal.id.value}'),
                    goal: goal,
                    progress: progress,
                    onTap: open(goal.id),
                  ),
              ],
              if (archived.isNotEmpty) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: model.toggleArchived,
                    icon: Icon(
                      model.showArchived
                          ? Icons.expand_less
                          : Icons.expand_more,
                    ),
                    label: Text(
                      model.showArchived
                          ? strings.hideArchived
                          : strings.showArchived(archived.length),
                    ),
                  ),
                ),
                if (model.showArchived)
                  for (final goal in archived)
                    GoalCard(
                      key: ValueKey('goal-${goal.id.value}'),
                      goal: goal,
                      onTap: open(goal.id),
                    ),
              ],
            ],
          ],
        ),
      ),
    ];
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('goals-list'),
    padding: const EdgeInsets.fromLTRB(
      ActivitySpace.md,
      ActivitySpace.lg,
      ActivitySpace.md,
      112,
    ),
    children: [
      ScreenTitleBar(
        title: AppDestination.progress.localizedLabel(context),
        phrase: ProgressStrings.of(context).phrase,
      ),
      const SizedBox(height: ActivitySpace.lg),
      for (final child in children)
        Padding(
          padding: const EdgeInsets.only(bottom: ActivitySpace.md),
          child: child,
        ),
    ],
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: ActivitySpace.sm),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(color: ActivityPalette.of(context).primary),
      ),
    ),
  );
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(liveRegion: true, child: Text(strings.unavailable)),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: Text(strings.retry),
        ),
      ],
    );
  }
}

class _Invitation extends StatelessWidget {
  const _Invitation({
    required this.title,
    required this.body,
    required this.action,
  });

  final String title, body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(ActivitySpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: ActivitySpace.md,
          children: [
            Icon(
              AppDestination.progress.icon,
              color: ActivityPalette.of(context).primary,
              size: 32,
            ),
            Text(title, style: textTheme.headlineSmall),
            Text(body, style: textTheme.bodyMedium),
            action,
          ],
        ),
      ),
    );
  }
}
