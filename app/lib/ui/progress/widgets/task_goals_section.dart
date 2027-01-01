import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/flush_text_button.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/task_goals_view_model.dart';
import 'package:app/ui/progress/widgets/goal_select.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

/// "Contributes to" in task details: the goals the task feeds, what it adds to
/// each one's current period, and linking and unlinking (REQ-GOL-043).
class TaskGoalsSection extends ConsumerWidget {
  const TaskGoalsSection({super.key, required this.taskId});
  final TaskId taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ProgressStrings.of(context);
    final state = ref.watch(taskGoalsViewModelProvider(taskId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ActivitySpace.sm,
      children: [
        Semantics(
          header: true,
          child: Text(
            strings.contributesTo,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        LoadingRegion(
          loading: state.isLoading && !state.hasValue,
          label: strings.loading,
          placeholder: const LoadingRows(),
          child: state.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => _Unavailable(
              // The failure may lie in any of the sources.
              onRetry: () {
                ref.invalidate(goalRepositoryProvider);
                ref.invalidate(taskGoalsViewModelProvider(taskId));
              },
            ),
            data: (model) => ListenableBuilder(
              listenable: model,
              builder: (context, _) => _Linked(model: model),
            ),
          ),
        ),
      ],
    );
  }
}

class _Linked extends StatelessWidget {
  const _Linked({required this.model});
  final TaskGoalsViewModel model;

  Future<void> _pick(BuildContext context) async {
    model.dismissFailure();
    await showDialog<void>(
      context: context,
      builder: (_) => _GoalPicker(model: model),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final linked = model.linked;
    final link = TextButton.icon(
      onPressed: model.busy ? null : () => _pick(context),
      icon: const Icon(Icons.add_link),
      label: Text(strings.linkGoal),
    );
    return LoadingRegion(
      loading: linked == null && !model.unavailable,
      label: strings.loading,
      placeholder: const LoadingRows(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ActivitySpace.sm,
        children: [
          if (model.unavailable) _Unavailable(onRetry: model.load),
          if (model.failure case final code?)
            _Message(strings.linkFailure(code)),
          if (linked != null) ...[
            LoadingRegion(
              loading: model.loading,
              label: strings.loading,
              placeholder: const QuietThread(),
              child: const SizedBox.shrink(),
            ),
            if (linked.isEmpty) Text(strings.feedsNoGoal),
            for (final contribution in linked)
              _Contribution(model: model, contribution: contribution),
            if (isWideWindow(context))
              FlushTextButton(child: link)
            else
              Align(alignment: AlignmentDirectional.centerStart, child: link),
          ],
        ],
      ),
    );
  }
}

class _Contribution extends StatelessWidget {
  const _Contribution({required this.model, required this.contribution});
  final TaskGoalsViewModel model;
  final TaskContribution contribution;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final (
      :goal,
      contribution: actual,
      :hasCurrentPeriod,
      :planned,
      :completed,
      :sourceType,
      :sourceProblem,
    ) = contribution;
    final level = goal.measure.kind == GoalMeasureKind.level;
    final rate = planned == null
        ? null
        : actual == null
        ? strings.nothingPlanned
        : '${strings.percent(actual)}, '
              '${strings.plannedCount(completed!, planned)}';
    return _GoalBox(
      key: ValueKey('task-goal-${goal.id.value}'),
      goal: goal,
      // A goal over a type has no link to remove.
      action: goal.sourceTypeId != null
          ? null
          : IconButton(
              tooltip: strings.unlinkFrom(goal.title.value),
              onPressed: model.busy ? null : () => model.unlink(goal.id),
              icon: const Icon(Icons.link_off),
            ),
      children: [
        if (sourceProblem != null)
          Text(strings.sourceProblem(sourceProblem))
        else if (sourceType != null)
          Text(
            strings.countsEveryTask(
              TrackingStrings.of(context).type(sourceType),
            ),
          ),
        if (goal.targets.lastOrNull case final latest?)
          if (level)
            Text(strings.directedLevel(goal.measure, latest.target))
          else if (goal.measure.direction == GoalDirection.atMost)
            Text(
              strings.atMost(strings.limitValue(goal.measure, latest.target)),
            ),
        Text(
          rate != null
              ? (actual == null ? rate : strings.thisPeriod(rate))
              : actual == null
              ? (!hasCurrentPeriod
                    ? strings.starts(goal.startDate)
                    : level
                    ? strings.noReadingInPeriod
                    : strings.noReading)
              : strings.thisPeriod(
                  level
                      ? strings.levelValue(goal.measure.unit, actual)
                      : goal.measure.direction == GoalDirection.atMost
                      ? strings.limitValue(goal.measure, actual)
                      : strings.amount(
                          goal.measure.kind,
                          goal.measure.unit,
                          actual,
                          null,
                        ),
                ),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
    );
  }
}

/// The other goals, each linkable or with the reason it is not. It closes
/// itself after linking.
class _GoalPicker extends StatelessWidget {
  const _GoalPicker({required this.model});
  final TaskGoalsViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = ProgressStrings.of(context);
      return TrackingSurface(
        title: strings.linkGoal,
        busy: model.busy,
        onClose: () => Navigator.pop(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ActivitySpace.md,
          children: [
            if (model.failure case final code?)
              _Message(strings.linkFailure(code)),
            if (model.unavailable) _Unavailable(onRetry: model.load),
            if (model.options.isEmpty) Text(strings.noGoalsToLink),
            for (final option in model.options)
              _Offer(model: model, option: option),
          ],
        ),
      );
    },
  );
}

class _Offer extends StatelessWidget {
  const _Offer({required this.model, required this.option});
  final TaskGoalsViewModel model;
  final GoalLinkOption option;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final tracking = TrackingStrings.of(context);
    final goal = option.goal;
    final refusal = switch (option.refusal) {
      GoalTaskRefusal.needsDuration => strings.needsDuration,
      GoalTaskRefusal.noMetric
          when goal.measure.kind == GoalMeasureKind.level =>
        strings.noReadingValue,
      GoalTaskRefusal.noMetric => strings.noMetric,
      GoalTaskRefusal.oneTaskOnly => strings.levelOneTask,
      GoalTaskRefusal.onlyReadings => strings.onlyReadings,
      GoalTaskRefusal.unitMismatch => strings.unitMismatch(
        option.otherUnits,
        goal.measure.unit,
      ),
      null => null,
    };
    final metrics = {
      for (final m in option.metrics)
        m.id: tracking.metricName(m.label, builtin: m.builtin),
    };
    final metricLabel = goal.measure.kind == GoalMeasureKind.level
        ? strings.levelNumber
        : strings.metricLabel;
    return _GoalBox(
      key: ValueKey('link-goal-${goal.id.value}'),
      goal: goal,
      children: [
        Text(strings.measure(goal.measure.kind)),
        if (refusal != null)
          Text(refusal)
        else if (metrics.length > 1) ...[
          // The chosen value alone would not say what it is for.
          Text(metricLabel, style: Theme.of(context).textTheme.labelLarge),
          GoalSelect<String>(
            key: ValueKey('link-metric-${goal.id.value}'),
            label: metricLabel,
            value: option.metricId,
            options: metrics,
            onChanged: (id) => model.chooseMetric(goal.id, id),
          ),
        ] else if (metrics.length == 1)
          Text('$metricLabel: ${metrics.values.single}'),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Semantics(
            // Names the goal, since every offer has the same button.
            label: strings.linkTo(goal.title.value),
            child: FilledButton(
              onPressed: refusal != null || model.busy
                  ? null
                  : () async {
                      if (await model.link(goal.id) && context.mounted) {
                        Navigator.pop(context);
                      }
                    },
              child: Text(strings.link),
            ),
          ),
        ),
      ],
    );
  }
}

/// A goal's identity above what can be said and done about it.
class _GoalBox extends StatelessWidget {
  const _GoalBox({
    super.key,
    required this.goal,
    required this.children,
    this.action,
  });
  final Goal goal;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ActivitySpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ActivitySpace.sm,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.title.value,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        [
                          strings.cadence(goal.cadence),
                          if (goal.state == GoalState.paused) strings.paused,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
                ?action,
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(liveRegion: true, child: Text(text));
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
        _Message(strings.unavailable),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: Text(strings.retry),
        ),
      ],
    );
  }
}
