import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/goal_history_list.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

/// Opens the details of the goal [goalId] and completes when they are closed.
Future<void> openGoalDetails(
  BuildContext context,
  WidgetRef ref,
  GoalId goalId,
) async {
  final GoalDetailViewModel model;
  try {
    model = (await ref.read(goalDetailFactoryProvider.future))(goalId);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ProgressStrings.of(context).unavailable)),
      );
    }
    return;
  }
  try {
    if (!context.mounted) return;
    unawaited(model.load());
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => GoalDetailView(
        model: model,
        onEdit: () => openGoalEditor(dialogContext, ref, goalId: goalId),
        onOpenTask: (id) => openTaskTracking(dialogContext, ref, id.value),
      ),
    );
  } finally {
    model.dispose();
  }
}

/// The details of one goal (REQ-GOL-042): its current period, history,
/// consistency, revisions, breaks, linked tasks, and lifecycle actions.
class GoalDetailView extends StatelessWidget {
  const GoalDetailView({
    super.key,
    required this.model,
    this.onEdit,
    this.onOpenTask,
  });

  final GoalDetailViewModel model;

  /// Opens the editor of the goal. Editing is unavailable while this is `null`.
  final VoidCallback? onEdit;

  /// Opens the details of a linked task.
  final ValueChanged<TaskId>? onOpenTask;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = ProgressStrings.of(context);
      // A deleted goal closes its own details.
      if (model.deleted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) Navigator.of(context).maybePop();
        });
      }
      final standing = model.standing;
      return TrackingSurface(
        title: standing?.goal.title.value ?? strings.detailsTitle,
        kicker: standing == null
            ? null
            : strings.cadence(standing.goal.cadence).toUpperCase(),
        busy: model.busy,
        onClose: () => Navigator.of(context).maybePop(),
        child: LoadingRegion(
          loading: standing == null && !model.gone && !model.unavailable,
          label: strings.loading,
          placeholder: const LoadingCard(),
          child: _content(context, strings, standing),
        ),
      );
    },
  );

  Widget _content(
    BuildContext context,
    ProgressStrings strings,
    GoalStanding? standing,
  ) {
    if (model.gone) return _Notice(strings.goalGone);
    if (standing == null) {
      if (model.unavailable) {
        return _Notice(
          strings.unavailable,
          action: strings.retry,
          onAction: model.load,
        );
      }
      return const SizedBox.shrink();
    }
    final goal = standing.goal;
    final progress = standing.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ActivitySpace.md,
      children: [
        LoadingRegion(
          loading: model.loading,
          label: strings.loading,
          placeholder: const QuietThread(),
          child: const SizedBox.shrink(),
        ),
        if (model.unavailable)
          _Notice(
            strings.unavailable,
            action: strings.retry,
            onAction: model.load,
          ),
        if (model.failure case final code?)
          _Notice(strings.actionFailure(code)),
        if (goal.state == GoalState.archived) _Notice(strings.archivedReadOnly),
        if (goal.state != GoalState.active)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Pill(
              goal.state == GoalState.paused
                  ? strings.paused
                  : strings.archived,
            ),
          ),
        if (goal.description case final text? when text.isNotEmpty) Text(text),
        _Heading(strings.currentPeriod),
        _Current(goal: goal, progress: progress),
        if (progress.consistency case final consistency?) ...[
          _Heading(strings.consistency),
          Text(
            strings.consistencyOf(
              consistency.met,
              consistency.eligible,
              goal.cadence,
            ),
          ),
        ],
        if (goal.cadence != GoalCadence.fixed) ...[
          _Heading(strings.history),
          GoalHistoryList(goal: goal, periods: progress.history),
        ],
        _Heading(strings.targetHistory),
        for (final target in goal.targets)
          Text(
            strings.revision(
              target.effectiveFrom,
              strings.amount(
                goal.measure.kind,
                goal.measure.unit,
                target.target,
                null,
              ),
            ),
          ),
        _Heading(strings.breaks),
        if (goal.breaks.isEmpty)
          Text(strings.noBreaks)
        else
          for (final b in goal.breaks)
            Text(
              '${b.kind == GoalBreakKind.pause ? strings.pausedBreak : strings.manualBreak}: '
              '${strings.breakRange(b.from, b.until)}',
            ),
        _Heading(strings.linkedTasks),
        if (goal.tasks.isEmpty)
          Text(strings.noTasks)
        else
          for (final link in goal.tasks)
            _TaskRow(
              title: model.titleOf(link.taskId) ?? strings.unknownTask,
              notices: [
                for (final n in progress.notices)
                  if (n.taskId == link.taskId) n.kind,
              ],
              onTap: onOpenTask == null ? null : () => onOpenTask!(link.taskId),
            ),
        _Heading(strings.actions),
        _Actions(model: model, goal: goal, onEdit: onEdit),
      ],
    );
  }
}

class _Current extends StatelessWidget {
  const _Current({required this.goal, required this.progress});
  final Goal goal;
  final GoalProgress progress;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final current = progress.current;
    if (current == null) return Text(strings.noCurrentPeriod);
    final kind = goal.measure.kind, unit = goal.measure.unit;
    String amount(double v) => strings.amount(kind, unit, v, null);
    final full = strings.amount(kind, unit, current.actual, current.target);
    final percent = current.percent;
    final result = current.result;
    final variance = progress.variance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ActivitySpace.sm,
      children: [
        Text(
          strings.period(current.start, current.end),
          style: theme.textTheme.bodySmall,
        ),
        Wrap(
          spacing: ActivitySpace.md,
          runSpacing: ActivitySpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(full, style: theme.textTheme.headlineSmall),
            if (percent != null)
              Text(strings.percent(percent), style: theme.textTheme.labelLarge),
            _Pill(
              result == null ? strings.noTargetSet : strings.result(result),
            ),
          ],
        ),
        if (percent != null)
          Semantics(
            container: true,
            image: true,
            label: '$full, ${strings.percent(percent)}',
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                value: math.min(percent / 100, 1),
                minHeight: 8,
                borderRadius: BorderRadius.circular(99),
                color: palette.primary,
                backgroundColor: palette.surfaceStrong,
              ),
            ),
          )
        else if (current.target == null)
          Text(strings.noTarget, style: theme.textTheme.bodySmall),
        if (current.remaining case final remaining?)
          Text(strings.remaining(amount(remaining))),
        if (progress.pacePerDay case final pace?)
          Text(strings.pacePerDay(amount(pace))),
        if (progress.pacePerWeek case final pace?)
          Text(strings.pacePerWeek(amount(pace))),
        if (progress.expected case final expected?) ...[
          Text(strings.expectedProgress(amount(expected))),
          if (variance != null)
            Text(strings.variance(variance, amount(variance.abs()))),
        ],
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.title, required this.notices, this.onTap});
  final String title;
  final List<GoalNoticeKind> notices;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      button: onTap != null,
      label: onTap == null ? title : strings.openTask(title),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ActivitySpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      for (final kind in notices)
                        Text(
                          strings.notice(kind),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.model, required this.goal, this.onEdit});
  final GoalDetailViewModel model;
  final Goal goal;
  final VoidCallback? onEdit;

  Future<void> _delete(BuildContext context) async {
    final strings = ProgressStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.deleteTitle(goal.title.value)),
        content: Text(strings.deleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.deleteGoal),
          ),
        ],
      ),
    );
    if (confirmed == true) await model.delete();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final idle = !model.busy;
    final archived = goal.state == GoalState.archived;
    return Wrap(
      spacing: ActivitySpace.sm,
      runSpacing: ActivitySpace.sm,
      children: [
        if (!archived && onEdit != null)
          OutlinedButton.icon(
            onPressed: idle ? onEdit : null,
            icon: const Icon(Icons.edit_outlined),
            label: Text(strings.editGoal),
          ),
        if (goal.state == GoalState.active)
          OutlinedButton.icon(
            onPressed: idle ? model.pause : null,
            icon: const Icon(Icons.pause),
            label: Text(strings.pauseGoal),
          ),
        if (goal.state == GoalState.paused)
          FilledButton.icon(
            onPressed: idle ? model.resume : null,
            icon: const Icon(Icons.play_arrow),
            label: Text(strings.resumeGoal),
          ),
        if (!archived)
          OutlinedButton.icon(
            onPressed: idle ? model.archive : null,
            icon: const Icon(Icons.archive_outlined),
            label: Text(strings.archiveGoal),
          ),
        if (archived)
          FilledButton.icon(
            onPressed: idle ? model.restore : null,
            icon: const Icon(Icons.unarchive_outlined),
            label: Text(strings.restoreGoal),
          ),
        TextButton.icon(
          onPressed: idle ? () => _delete(context) : null,
          icon: const Icon(Icons.delete_outline),
          label: Text(strings.deleteGoal),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: ActivityPalette.of(context).neutralBadge,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(label, style: Theme.of(context).textTheme.labelMedium),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(text)),
      if (action case final action?)
        TextButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.refresh),
          label: Text(action),
        ),
    ],
  );
}
