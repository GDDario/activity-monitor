import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/views/desktop_progress.dart';
import 'package:app/ui/progress/widgets/goal_card.dart';
import 'package:app/ui/progress/widgets/goal_totals_row.dart';

/// The Goals list.
class ProgressView extends ConsumerStatefulWidget {
  const ProgressView({super.key, this.onCreateGoal, this.onOpenGoal});

  /// Opens the goal editor. Creating is unavailable while this is `null`.
  final VoidCallback? onCreateGoal;

  /// Opens the details of a goal. Goals cannot be opened while this is `null`.
  final ValueChanged<GoalId>? onOpenGoal;

  @override
  ConsumerState<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends ConsumerState<ProgressView> {
  // Held here so that resizing keeps it.
  final _selection = GoalSelection();

  @override
  Widget build(BuildContext context) {
    final asyncModel = ref.watch(progressViewModelProvider);
    final model = asyncModel.value;
    final strings = ProgressStrings.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([model]),
      builder: (context, _) => ApplicationShell(
        destination: AppDestination.progress,
        phrase: strings.phrase,
        primaryAction: PrimaryAction(
          label: strings.newGoal,
          onPressed: asyncModel.hasError || model?.groups == null
              ? null
              : widget.onCreateGoal,
        ),
        fillsBody: true,
        child: asyncModel.when(
          loading: () => const _Page(children: [_Loading()]),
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
          data: (model) => isWideWindow(context)
              ? DesktopProgress(
                  model: model,
                  selection: _selection,
                  notices: _notices(context, model),
                  onSelect: (id) => setState(() => _selection.id = id),
                  onOpenGoal: widget.onOpenGoal,
                )
              : _Page(children: _content(context, model)),
        ),
      ),
    );
  }

  /// The unavailable, loading and empty states.
  List<Widget> _notices(BuildContext context, ProgressViewModel model) {
    final strings = ProgressStrings.of(context);
    final groups = model.groups;
    final label = Text(strings.newGoal);
    return [
      if (model.unavailable) _Unavailable(onRetry: model.load),
      if (groups == null) ...[
        if (!model.unavailable) const _Loading(),
      ] else if (groups.isEmpty)
        _Invitation(
          title: model.archived.isEmpty
              ? strings.firstGoalTitle
              : strings.noCurrentTitle,
          body: model.archived.isEmpty
              ? strings.firstGoalBody
              : strings.noCurrentBody,
          // The wide header already has the filled button.
          action: isWideWindow(context)
              ? TextButton.icon(
                  onPressed: widget.onCreateGoal,
                  icon: const Icon(Icons.add),
                  label: label,
                )
              : FilledButton.icon(
                  onPressed: widget.onCreateGoal,
                  icon: const Icon(Icons.add),
                  label: label,
                ),
        ),
    ];
  }

  List<Widget> _content(BuildContext context, ProgressViewModel model) {
    final strings = ProgressStrings.of(context);
    final groups = model.groups;
    final archived = model.archived;
    final open = widget.onOpenGoal;
    VoidCallback? tap(GoalId id) => open == null ? null : () => open(id);
    return [
      LoadingRegion(
        loading: groups == null && !model.unavailable,
        label: strings.loading,
        placeholder: const _LoadingGoals(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoadingRegion(
              loading: model.loading,
              label: strings.loading,
              placeholder: const QuietThread(),
              child: const SizedBox.shrink(),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ActivitySpace.md,
              children: [
                ..._notices(context, model),
                if (groups != null) ...[
                  if (groups.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton.icon(
                        onPressed: widget.onCreateGoal,
                        icon: const Icon(Icons.add),
                        label: Text(strings.newGoal),
                      ),
                    ),
                  for (final group in groups) ...[
                    _Heading(strings.cadence(group.cadence)),
                    for (final MapEntry(key: total, value: name)
                        in strings.totalNames(group.totals).entries)
                      GoalTotalsRow(total: total, title: name),
                    for (final (:goal, :progress) in group.goals)
                      GoalCard(
                        key: ValueKey('goal-${goal.id.value}'),
                        goal: goal,
                        progress: progress,
                        onTap: tap(goal.id),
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
                          onTap: tap(goal.id),
                        ),
                  ],
                ],
              ],
            ),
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
      if (!isWideWindow(context)) ...[
        ScreenTitleBar(
          title: AppDestination.progress.localizedLabel(context),
          phrase: ProgressStrings.of(context).phrase,
        ),
        const SizedBox(height: ActivitySpace.lg),
      ],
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

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => LoadingRegion(
    loading: true,
    label: ProgressStrings.of(context).loading,
    placeholder: const _LoadingGoals(),
    child: const SizedBox.shrink(),
  );
}

class _LoadingGoals extends StatelessWidget {
  const _LoadingGoals();

  @override
  Widget build(BuildContext context) => const Column(
    children: [LoadingCard(), SizedBox(height: 12), LoadingRows()],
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
