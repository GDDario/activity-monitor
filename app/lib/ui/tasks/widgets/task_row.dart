import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';

import 'completion_control.dart';
import 'task_facts.dart';

/// One occurrence as a compact row of a pointer-sized list.
class DesktopTaskRow extends StatelessWidget {
  const DesktopTaskRow({
    super.key,
    required this.aggregate,
    required this.actions,
    required this.onTap,
    this.selected,
    this.trailing,
    this.note,
    this.enabled = true,
    this.timed = true,
  });
  final TaskAggregate aggregate;
  final TaskActionsViewModel actions;
  final VoidCallback onTap;

  /// `null` where rows cannot be selected.
  final bool? selected;
  final Widget? trailing;

  /// Said after the cadence, such as a streak.
  final String? note;

  /// Whether the occurrence can be completed or reopened now.
  final bool enabled;

  /// Whether the group of rows has a column for the time.
  final bool timed;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final task = aggregate.task;
    final completed = aggregate.occurrence.completed;
    final muted = theme.bodySmall?.copyWith(color: palette.subtleText);
    final time = aggregate.occurrence.timeWindow == null
        ? null
        : taskTimeOfDay(context, aggregate.occurrence.timeWindow!.startMinute);
    final title = Text(
      task.title.value,
      style: theme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: completed ? palette.subtleText : palette.ink,
        decoration: completed ? TextDecoration.lineThrough : null,
      ),
    );
    final high = task.priority == TaskPriority.high
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: palette.highBadge,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Text(
                TaskLocalizations.of(context).text('high'),
                style: theme.labelMedium?.copyWith(color: palette.highInk),
              ),
            ),
          )
        : null;
    final people = task.participants.isEmpty
        ? null
        : Text(task.participants.map((p) => p.name).join(', '), style: muted);
    final cadence = Text(
      [taskCadenceLabel(context, task), ?note].join(' · '),
      style: muted,
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final content = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 440 * scale) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (time != null) Text(time, style: muted),
              title,
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [?high, ?people, cadence],
              ),
            ],
          );
        }
        return Row(
          spacing: 16,
          children: [
            if (timed)
              SizedBox(
                width: 68 * scale,
                child: Text(time ?? '', style: muted),
              ),
            Expanded(child: title),
            ?high,
            SizedBox(width: 88 * scale, child: people),
            SizedBox(width: 84 * scale, child: cadence),
          ],
        );
      },
    );
    return Material(
      color: selected == true
          ? palette.selectedBadge.withValues(alpha: .6)
          : Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.border)),
        ),
        child: Row(
          children: [
            // The bar marks the selection by more than the row's color.
            Container(
              width: 3,
              height: 40,
              color: selected == true ? palette.primary : Colors.transparent,
            ),
            CompletionControl(
              aggregate: aggregate,
              actions: actions,
              enabled: enabled,
            ),
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: selected,
                  child: InkWell(
                    onTap: onTap,
                    focusColor: palette.primary.withValues(alpha: .16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          heightFactor: 1,
                          child: content,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
