import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/ui/core/widgets/lasting_context.dart';
import 'package:app/ui/core/widgets/named_values.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';
import 'package:app/ui/progress/widgets/goal_history_list.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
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
        child: GoalDetailContent(
          model: model,
          onEdit: onEdit,
          onOpenTask: onOpenTask,
        ),
      );
    },
  );
}

/// What the details of a goal show, without a frame: the body of
/// [GoalDetailView] and, with [pane], the pane beside the wide list. It follows
/// the changes of [model] only when its parent does.
class GoalDetailContent extends StatelessWidget {
  const GoalDetailContent({
    super.key,
    required this.model,
    this.onEdit,
    this.onOpenTask,
    this.pane = false,
  });

  final GoalDetailViewModel model;
  final VoidCallback? onEdit;
  final ValueChanged<TaskId>? onOpenTask;
  final bool pane;

  @override
  Widget build(BuildContext context) => LoadingRegion(
    loading: model.standing == null && !model.gone && !model.unavailable,
    label: ProgressStrings.of(context).loading,
    placeholder: const LoadingCard(),
    child: _content(context),
  );

  /// The type a goal counts, and the tasks that contributed unless they are
  /// [listed] elsewhere.
  List<Widget> _typeTasks(
    ProgressStrings strings,
    TrackingStrings tracking,
    GoalProgress progress,
    Widget Function(TaskId) row, {
    required bool listed,
  }) {
    String title(String id) => model.titleOf(TaskId(id)) ?? '';
    final contributors = progress.contributors.toList()
      ..sort(
        (a, b) => title(a).toLowerCase().compareTo(title(b).toLowerCase()),
      );
    return [
      if (progress.sourceProblem case final problem?)
        Text(strings.sourceProblem(problem))
      else if (progress.sourceType case final type?) ...[
        Text(strings.everyTask(tracking.type(type))),
        if (progress.sourceNotice case final notice?)
          Text(strings.notice(notice)),
        if (!listed) ...[
          if (contributors.isEmpty) Text(strings.noContributors),
          for (final id in contributors) row(TaskId(id)),
        ],
      ],
    ];
  }

  /// The tasks finished in the current period, newest first.
  List<Widget> _finished(ProgressStrings strings, GoalProgress progress) {
    String title(TaskId id) => model.titleOf(id) ?? strings.unknownTask;
    final tasks = progress.finished.entries.toList()
      ..sort((a, b) {
        final newest = b.value.compareTo(a.value);
        return newest != 0
            ? newest
            : title(a.key).toLowerCase().compareTo(title(b.key).toLowerCase());
      });
    return [
      for (final MapEntry(key: id, value: day) in tasks)
        _TaskRow(
          title: title(id),
          detail: strings.finishedOn(day),
          onTap: onOpenTask == null ? null : () => onOpenTask!(id),
          pane: pane,
        ),
    ];
  }

  Widget _content(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final standing = model.standing;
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
    final notices = [
      if (model.unavailable)
        _Notice(
          strings.unavailable,
          action: strings.retry,
          onAction: model.load,
        ),
      if (model.failure case final code?) _Notice(strings.actionFailure(code)),
      if (goal.state == GoalState.archived) _Notice(strings.archivedReadOnly),
      if (goal.state != GoalState.active)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: GoalPill(
            goal.state == GoalState.paused ? strings.paused : strings.archived,
          ),
        ),
    ];
    final targets = [
      for (final target in goal.targets)
        strings.revision(
          target.effectiveFrom,
          strings.revisedTarget(goal.measure, target.target),
        ),
    ];
    final breaks = [
      for (final b in goal.breaks)
        '${b.kind == GoalBreakKind.pause ? strings.pausedBreak : strings.manualBreak}: '
            '${strings.breakRange(b.from, b.until)}',
    ];
    _TaskRow row(TaskId id) => _TaskRow(
      title: model.titleOf(id) ?? strings.unknownTask,
      notices: [
        for (final n in progress.notices)
          if (n.taskId == id) n.kind,
      ],
      onTap: onOpenTask == null ? null : () => onOpenTask!(id),
      pane: pane,
    );
    final byType = goal.sourceTypeId != null;
    final finished = _finished(strings, progress);
    final tasks = byType
        ? _typeTasks(
            strings,
            TrackingStrings.of(context),
            progress,
            row,
            listed: goal.measure.kind == GoalMeasureKind.finishedTasks,
          )
        : [
            if (goal.tasks.isEmpty)
              Text(strings.noTasks)
            else
              for (final link in goal.tasks) row(link.taskId),
          ];
    final tasksHeading = byType ? strings.tasks : strings.linkedTasks;
    final consistency = switch (progress.consistency) {
      null => null,
      final c => strings.consistencyOf(c.met, c.eligible, goal.cadence),
    };
    final history = goal.cadence == GoalCadence.fixed
        ? null
        : GoalHistoryList(goal: goal, periods: progress.history, asTable: pane);
    final actions = _Actions(
      model: model,
      goal: goal,
      onEdit: onEdit,
      pane: pane,
    );
    if (pane) {
      final theme = Theme.of(context).textTheme;
      final palette = ActivityPalette.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ActivitySpace.lg,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(
                strings.cadence(goal.cadence),
                style: theme.labelLarge?.copyWith(color: palette.subtleText),
              ),
              Semantics(
                header: true,
                child: Text(
                  goal.title.value,
                  style: theme.headlineMedium?.copyWith(color: palette.primary),
                ),
              ),
              if (goal.description case final text? when text.isNotEmpty)
                Text(
                  text,
                  style: theme.bodyMedium?.copyWith(color: palette.mutedInk),
                ),
            ],
          ),
          ...notices,
          actions,
          _Current(goal: goal, progress: progress, pane: true),
          if (history != null || consistency != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: ActivitySpace.md,
                  children: [
                    _Heading(strings.history, small: true),
                    if (consistency != null)
                      Text(
                        consistency,
                        semanticsLabel: '${strings.consistency}: $consistency',
                        style: theme.bodySmall?.copyWith(
                          color: palette.subtleText,
                        ),
                      ),
                  ],
                ),
                ?history,
              ],
            ),
          if (finished.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Heading(strings.finishedInPeriod, small: true),
                ...finished,
              ],
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_Heading(tasksHeading, small: true), ...tasks],
          ),
          NamedValues(
            nameWidth: 124,
            values: [
              (strings.targetHistory, targets.join('\n')),
              (
                strings.breaks,
                breaks.isEmpty ? strings.noBreaks : breaks.join('\n'),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: model.busy
                  ? null
                  : () => _confirmDelete(context, model, goal),
              style: TextButton.styleFrom(foregroundColor: palette.highInk),
              child: Text(strings.deleteGoalAction),
            ),
          ),
        ],
      );
    }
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
        ...notices,
        if (goal.description case final text? when text.isNotEmpty) Text(text),
        _Heading(strings.currentPeriod),
        _Current(goal: goal, progress: progress),
        if (consistency != null) ...[
          _Heading(strings.consistency),
          Text(consistency),
        ],
        if (history != null) ...[_Heading(strings.history), history],
        _Heading(strings.targetHistory),
        for (final target in targets) Text(target),
        _Heading(strings.breaks),
        if (breaks.isEmpty)
          Text(strings.noBreaks)
        else
          for (final b in breaks) Text(b),
        if (finished.isNotEmpty) ...[
          _Heading(strings.finishedInPeriod),
          ...finished,
        ],
        _Heading(tasksHeading),
        ...tasks,
        _Heading(strings.actions),
        actions,
      ],
    );
  }
}

class _Current extends StatelessWidget {
  const _Current({
    required this.goal,
    required this.progress,
    this.pane = false,
  });
  final bool pane;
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
    final full = strings.periodAmount(goal.measure, current);
    final percent = current.percent;
    final result = current.result;
    final variance = progress.variance;
    final dates = Text(
      strings.period(current.start, current.end),
      style: pane
          ? theme.textTheme.bodyMedium?.copyWith(color: palette.subtleText)
          : theme.textTheme.bodySmall,
    );
    final standing = <Widget>[
      if (strings.limitStanding(goal.measure, current) case final line?)
        Text(line),
      if (goal.measure.direction != GoalDirection.atMost &&
          kind != GoalMeasureKind.completionRate)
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
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: pane ? 10 : ActivitySpace.sm,
      children: [
        if (!pane) dates,
        Wrap(
          spacing: pane ? 12 : ActivitySpace.md,
          runSpacing: ActivitySpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              full,
              style: current.planned != null
                  ? theme.textTheme.bodyLarge
                  : pane
                  ? theme.textTheme.headlineLarge
                  : theme.textTheme.headlineSmall,
            ),
            if (percent != null)
              Text(strings.percent(percent), style: theme.textTheme.labelLarge),
            GoalPill(
              result == null
                  ? (current.actual == null
                        ? strings.noReading
                        : strings.noTargetSet)
                  : strings.result(result),
              color: pane ? goalResultColor(palette, result) : null,
            ),
          ],
        ),
        if (current.barPercent case final filled?)
          GoalBar(
            percent: filled,
            label: strings.barLabel(goal.measure, current),
          )
        else if (current.target == null)
          Text(strings.noTarget, style: theme.textTheme.bodySmall),
        if (pane) dates,
        if (pane)
          for (final line in standing)
            DefaultTextStyle.merge(
              style: const TextStyle(fontWeight: FontWeight.w600),
              child: line,
            )
        else
          ...standing,
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.title,
    this.detail,
    this.notices = const [],
    this.onTap,
    this.pane = false,
  });
  final bool pane;
  final String title;

  /// What is said of the task under its title.
  final String? detail;
  final List<GoalNoticeKind> notices;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      button: onTap != null,
      label: [
        onTap == null ? title : strings.openTask(title),
        ?detail,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: pane ? null : BorderRadius.circular(12),
        child: Container(
          constraints: BoxConstraints(minHeight: pane ? 44 : 48),
          alignment: AlignmentDirectional.centerStart,
          decoration: pane
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: ActivityPalette.of(context).border,
                    ),
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ActivitySpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: pane
                            ? theme.textTheme.bodyMedium
                            : theme.textTheme.titleMedium,
                      ),
                      if (detail case final detail?)
                        Text(detail, style: theme.textTheme.bodySmall),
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

Future<void> _confirmDelete(
  BuildContext context,
  GoalDetailViewModel model,
  Goal goal,
) async {
  final strings = ProgressStrings.of(context);
  final lasting = lastingContext(context);
  final confirmed = await confirm(
    context,
    title: strings.deleteTitle(goal.title.value),
    body: strings.deleteBody,
    cancel: strings.cancel,
    action: isWideWindow(context)
        ? strings.deleteGoalAction
        : strings.deleteGoal,
  );
  if (!confirmed) return;
  if (context.mounted) return model.delete();
  // Narrowing the window took the pane, and its model, away.
  if (lasting.mounted) await _deleteGoal(lasting, goal.id);
}

/// Deletes the goal [id] without its details, saying so if that fails.
Future<void> _deleteGoal(BuildContext context, GoalId id) async {
  String? failure;
  try {
    final model = (await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(goalDetailFactoryProvider.future))(id);
    try {
      await model.load();
      await model.delete();
      failure =
          model.failure ?? (model.unavailable ? 'storageUnavailable' : null);
    } finally {
      model.dispose();
    }
  } catch (_) {
    failure = 'storageUnavailable';
  }
  if (failure == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(ProgressStrings.of(context).actionFailure(failure))),
  );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.model,
    required this.goal,
    this.onEdit,
    this.pane = false,
  });

  /// The pane names its actions without icons and keeps deletion apart.
  final bool pane;
  final GoalDetailViewModel model;
  final Goal goal;
  final VoidCallback? onEdit;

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
            icon: pane ? null : const Icon(Icons.edit_outlined),
            label: Text(strings.editGoal),
          ),
        if (goal.state == GoalState.active)
          OutlinedButton.icon(
            onPressed: idle ? model.pause : null,
            icon: pane ? null : const Icon(Icons.pause),
            label: Text(strings.pauseGoal),
          ),
        if (goal.state == GoalState.paused)
          FilledButton.icon(
            onPressed: idle ? model.resume : null,
            icon: pane ? null : const Icon(Icons.play_arrow),
            label: Text(strings.resumeGoal),
          ),
        if (!archived)
          OutlinedButton.icon(
            onPressed: idle ? model.archive : null,
            icon: pane ? null : const Icon(Icons.archive_outlined),
            label: Text(strings.archiveGoal),
          ),
        if (archived)
          FilledButton.icon(
            onPressed: idle ? model.restore : null,
            icon: pane ? null : const Icon(Icons.unarchive_outlined),
            label: Text(strings.restoreGoal),
          ),
        if (!pane)
          TextButton.icon(
            onPressed: idle ? () => _confirmDelete(context, model, goal) : null,
            icon: const Icon(Icons.delete_outline),
            label: Text(strings.deleteGoal),
          ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.small = false});
  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: small
          ? Theme.of(context).textTheme.labelLarge
          : Theme.of(context).textTheme.headlineSmall,
    ),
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
