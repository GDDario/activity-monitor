import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';

/// The actions of one occurrence, behind a menu button at the end of its row.
class TaskMenu extends StatelessWidget {
  const TaskMenu({
    super.key,
    required this.aggregate,
    required this.actions,
    required this.onFocus,
    required this.onEdit,
    this.enabled = true,
  });
  final TaskAggregate aggregate;
  final TaskActionsViewModel actions;
  final VoidCallback onFocus, onEdit;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = TaskLocalizations.of(context);
    final completed = aggregate.occurrence.completed;
    return PopupMenuButton<String>(
      tooltip: l.text('actions'),
      enabled: enabled && !actions.isPending(aggregate.occurrence.id),
      onSelected: (value) => switch (value) {
        'focus' => onFocus(),
        'edit' => onEdit(),
        _ => actions.perform(TaskAction.values.byName(value), aggregate),
      },
      itemBuilder: (_) => [
        if (!completed)
          PopupMenuItem(
            value: 'focus',
            child: Text(FocusStrings.of(context).startFocus),
          ),
        PopupMenuItem(
          value: completed ? 'reopen' : 'complete',
          child: Text(l.text(completed ? 'reopen' : 'markDone')),
        ),
        PopupMenuItem(value: 'edit', child: Text(l.text('edit'))),
        if (!completed)
          PopupMenuItem(value: 'postpone', child: Text(l.text('postpone'))),
        PopupMenuItem(value: 'delete', child: Text(l.text('delete'))),
      ],
    );
  }
}
