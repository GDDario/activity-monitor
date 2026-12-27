import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';

/// The checkbox that completes or reopens one occurrence from a list.
class CompletionControl extends StatelessWidget {
  const CompletionControl({
    super.key,
    required this.aggregate,
    required this.actions,
    this.enabled = true,
  });
  final TaskAggregate aggregate;
  final TaskActionsViewModel actions;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = TaskLocalizations.of(context);
    final occurrence = aggregate.occurrence;
    final completed = occurrence.completed;
    return Semantics(
      checked: completed,
      child: IconButton(
        tooltip:
            '${l.text(completed ? 'reopen' : 'markDone')}: '
            '${aggregate.task.title.value}',
        onPressed: !enabled || actions.isPending(occurrence.id)
            ? null
            : () => actions.perform(
                completed ? TaskAction.reopen : TaskAction.complete,
                aggregate,
              ),
        icon: Icon(
          completed
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          color: ActivityPalette.of(context).completionInk,
        ),
      ),
    );
  }
}
