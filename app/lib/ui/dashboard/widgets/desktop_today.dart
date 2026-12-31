import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/daily_overview.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/widgets/task_menu.dart';
import 'package:app/ui/tasks/widgets/task_row.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';
import 'package:app/ui/tracking/widgets/tracking_home_tools.dart';

import 'desktop_quick_add.dart';
import 'desktop_summary.dart';
import 'desktop_task_pane.dart';
import 'home_filters.dart';

/// Today on wide windows: the agenda with the selected task beside it
/// (REQ-DSK-010).
class DesktopToday extends StatelessWidget {
  const DesktopToday({
    super.key,
    required this.model,
    required this.actions,
    required this.onOpen,
    required this.onEdit,
    required this.onFocus,
  });
  final TodayViewModel model;
  final TaskActionsViewModel actions;
  final ValueChanged<TaskAggregate> onOpen, onEdit, onFocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: actions,
    builder: (context, _) {
      final selected = model.selected;
      return SplitView(
        widths: SplitWidths.standard,
        list: (context, hasRoom) => UndoBarOverlay(
          actions: actions,
          child: SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.fromLTRB(
              32,
              24,
              32,
              UndoBarOverlay.inset(context),
            ),
            child: _agenda(context, hasRoom),
          ),
        ),
        details: selected == null
            ? null
            : DesktopTaskPane(
                key: ValueKey(selected.occurrence.id),
                aggregate: selected,
                actions: actions,
                streak: model.state.streaks[selected.task.id],
                checking: model.isChecking(selected.occurrence.id),
                onSubtask: (id, completed) =>
                    model.toggleSubtask(selected, id, completed),
                onFocus: () => onFocus(selected),
                onEdit: () => onEdit(selected),
                onOpen: () => onOpen(selected),
              ),
      );
    },
  );

  Widget _agenda(BuildContext context, bool hasRoom) {
    final l = TaskLocalizations.of(context);
    final home = HomeLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final state = model.state, overview = model.agenda;
    const gap = SizedBox(height: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TrackingHomeTools(),
        if (overview != null) ...[
          DesktopSummary(progress: overview.progress),
          gap,
        ],
        HomeFilters(
          key: const ValueKey('filters'),
          scope: state.scope,
          companions: overview?.companions ?? const [],
          onSelected: model.setScope,
          wrap: true,
        ),
        gap,
        DesktopQuickAdd(
          key: const ValueKey('quickAdd'),
          enabled: state.failure == null,
          onSubmit: model.quickAdd,
          draft: model.quickAddDraft,
          onDraft: (text) => model.quickAddDraft = text,
        ),
        gap,
        if (overview == null && state.isLoading)
          LoadingRegion(
            loading: true,
            label: home.text('loadingToday'),
            placeholder: const LoadingRows(),
            child: const SizedBox.shrink(),
          )
        else if (state.failure case final failure?) ...[
          Text(l.failure(failure)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: model.load,
              icon: const Icon(Icons.refresh),
              label: Text(l.text('retry')),
            ),
          ),
        ] else if (overview != null) ...[
          if (overview.entries.isEmpty) ...[
            if (overview.scope == const DailyTaskScope.all())
              Text(l.text('empty'))
            else ...[
              Text(home.text('filterEmpty')),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => model.setScope(const DailyTaskScope.all()),
                  child: Text(home.text('reset')),
                ),
              ),
            ],
          ],
          for (final section in overview.sections) ...[
            Container(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      home.section(section.period),
                      style: theme.headlineSmall,
                    ),
                  ),
                  Text(
                    home.tasks(section.entries.length),
                    style: theme.labelMedium?.copyWith(
                      color: palette.subtleText,
                    ),
                  ),
                ],
              ),
            ),
            for (final aggregate in section.entries)
              DesktopTaskRow(
                key: ValueKey(aggregate.occurrence.id),
                aggregate: aggregate,
                actions: actions,
                enabled: !model.isChecking(aggregate.occurrence.id),
                timed: section.entries.any(
                  (a) => a.occurrence.timeWindow != null,
                ),
                selected: hasRoom
                    ? aggregate.occurrence.id == model.selected?.occurrence.id
                    : null,
                onTap: () {
                  model.select(aggregate.occurrence.id);
                  if (!hasRoom) onOpen(aggregate);
                },
                // Without the pane, the row keeps its actions.
                trailing: hasRoom
                    ? null
                    : TaskMenu(
                        aggregate: aggregate,
                        actions: actions,
                        enabled: !model.isChecking(aggregate.occurrence.id),
                        onFocus: () => onFocus(aggregate),
                        onEdit: () => onEdit(aggregate),
                      ),
              ),
            gap,
          ],
        ],
      ],
    );
  }
}
