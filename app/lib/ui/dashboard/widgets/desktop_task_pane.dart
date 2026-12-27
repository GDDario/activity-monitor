import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/flush_text_button.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/widgets/task_facts.dart';

/// The details of Today's selected occurrence, beside the agenda.
class DesktopTaskPane extends StatefulWidget {
  const DesktopTaskPane({
    super.key,
    required this.aggregate,
    required this.actions,
    required this.onSubtask,
    required this.onFocus,
    required this.onEdit,
    required this.onOpen,
    this.checking = false,
    this.streak,
  });
  final TaskAggregate aggregate;
  final TaskActionsViewModel actions;
  final Future<TaskFailure?> Function(SubtaskId id, bool completed) onSubtask;
  final VoidCallback onFocus, onEdit, onOpen;

  /// Whether a subtask is being saved, which holds back the other actions.
  final bool checking;
  final int? streak;

  @override
  State<DesktopTaskPane> createState() => _DesktopTaskPaneState();
}

class _DesktopTaskPaneState extends State<DesktopTaskPane> {
  TaskFailure? _failure;

  Future<void> _check(SubtaskId id, bool completed) async {
    setState(() => _failure = null);
    final failure = await widget.onSubtask(id, completed);
    if (mounted) setState(() => _failure = failure);
  }

  @override
  Widget build(BuildContext context) {
    final l = TaskLocalizations.of(context);
    final home = HomeLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final aggregate = widget.aggregate;
    final task = aggregate.task;
    final occurrence = aggregate.occurrence;
    final window = occurrence.timeWindow;
    final muted = theme.bodyMedium?.copyWith(color: palette.subtleText);
    final heading = theme.labelLarge?.copyWith(fontWeight: FontWeight.w700);
    final subtasks = task.subtasks.where((s) => s.active).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    final pending = widget.checking || widget.actions.isPending(occurrence.id);
    VoidCallback? unlessPending(VoidCallback action) => pending ? null : action;
    void perform(TaskAction action) =>
        widget.actions.perform(action, aggregate);
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Semantics(
                header: true,
                child: Text(
                  task.title.value,
                  style: theme.headlineMedium?.copyWith(color: palette.primary),
                ),
              ),
              Text(
                window == null
                    ? home.text('todayAnyTime')
                    : home.todayBetween(
                        taskTimeOfDay(context, window.startMinute),
                        taskTimeOfDay(context, window.endMinute),
                      ),
                style: muted,
              ),
              if (occurrence.completed)
                Text(
                  occurrence.completedAtUtc == null
                      ? l.text('completed')
                      : '${l.text('completedAt')} ${TimeOfDay.fromDateTime(occurrence.completedAtUtc!.toLocal()).format(context)}',
                  style: muted,
                ),
              if (occurrence.reminder.minutesBefore case final minutes?) ...[
                Text(l.reminder(minutes), style: muted),
                Text(l.text('reminderInactive'), style: muted),
              ],
              if (widget.streak != null &&
                  task.schedule.cadence == TaskCadence.daily &&
                  task.schedule.streakEnabled)
                Text(l.streak(widget.streak!), style: muted),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!occurrence.completed)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.selectedBadge,
                    foregroundColor: palette.badgeInk,
                  ),
                  onPressed: unlessPending(widget.onFocus),
                  child: Text(FocusStrings.of(context).startFocus),
                ),
              OutlinedButton(
                onPressed: unlessPending(widget.onEdit),
                child: Text(l.text('editShort')),
              ),
              if (!occurrence.completed)
                OutlinedButton(
                  onPressed: unlessPending(() => perform(TaskAction.postpone)),
                  child: Text(l.text('postponeShort')),
                ),
              OutlinedButton(
                onPressed: unlessPending(
                  () => perform(
                    occurrence.completed
                        ? TaskAction.reopen
                        : TaskAction.complete,
                  ),
                ),
                child: Text(
                  l.text(occurrence.completed ? 'reopen' : 'markDone'),
                ),
              ),
            ],
          ),
          if (task.notes.trim().isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(l.text('notesHeading'), style: heading),
                Text(task.notes, style: theme.bodyMedium),
              ],
            ),
          if (subtasks.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.text('subtasksHeading'), style: heading),
                for (final subtask in subtasks)
                  CheckboxListTile(
                    key: ValueKey(subtask.id),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    title: Text(subtask.title.value, style: theme.bodyMedium),
                    value: occurrence.subtaskStates[subtask.id] ?? false,
                    onChanged: pending
                        ? null
                        : (value) => _check(subtask.id, value!),
                  ),
                if (_failure case final failure?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l.failure(failure),
                      style: theme.bodySmall?.copyWith(color: palette.error),
                    ),
                  ),
              ],
            ),
          TaskFacts(task: task),
          FlushTextButton(
            child: TextButton(
              onPressed: widget.onOpen,
              child: Text(l.text('openHistory')),
            ),
          ),
          FlushTextButton(
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: palette.highInk),
              onPressed: unlessPending(() => perform(TaskAction.delete)),
              child: Text(l.text('deleteTask')),
            ),
          ),
        ],
      ),
    );
  }
}
