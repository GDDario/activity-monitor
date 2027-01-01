import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/daily_overview.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/dashboard/widgets/desktop_today.dart';
import 'package:app/ui/dashboard/widgets/home_agenda.dart';
import 'package:app/ui/dashboard/widgets/home_filters.dart';
import 'package:app/ui/dashboard/widgets/home_header.dart';
import 'package:app/ui/dashboard/widgets/home_summary.dart';
import 'package:app/ui/focus/views/open_focus.dart';
import 'package:app/ui/progress/widgets/week_goals_card.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';
import 'package:app/ui/tracking/widgets/tracking_home_tools.dart';

class DashboardView extends ConsumerWidget {
  const DashboardView({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(todayViewModelProvider),
        actions = ref.watch(taskActionsViewModelProvider);
    final l = TaskLocalizations.of(context),
        home = HomeLocalizations.of(context);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final state = model.state, overview = state.overview;
        final wide = isWideWindow(context);
        TaskEditorRequest request(TaskAggregate aggregate) => TaskEditorRequest(
          date: aggregate.occurrence.effectiveDate,
          taskId: aggregate.task.id,
          occurrenceId: aggregate.occurrence.id,
        );
        void edit(TaskAggregate aggregate) =>
            openTaskEditor(context, request(aggregate));
        void focus(TaskAggregate aggregate) =>
            openFocus(context, aggregate: aggregate);
        void open(TaskAggregate aggregate) => openTaskTracking(
          context,
          ref,
          aggregate.task.id.value,
          aggregate: aggregate,
          onEdit: (context) => openTaskEditor(context, request(aggregate)),
        );
        final createTask = state.isLoading || state.failure != null
            ? null
            : () =>
                  openTaskEditor(context, TaskEditorRequest(date: model.today));
        return ApplicationShell(
          destination: AppDestination.today,
          title: MaterialLocalizations.of(context).formatFullDate(state.now),
          phrase: '${home.greeting(state.now.hour)}. ${home.text('phrase')}.',
          primaryAction: PrimaryAction(
            label: l.text('newTask'),
            onPressed: createTask,
            showsShortcut: true,
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: l.text('createTask'),
            onPressed: createTask,
            backgroundColor: ActivityPalette.of(context).primary,
            foregroundColor: ActivityPalette.of(context).onPrimary,
            child: const Icon(Icons.add),
          ),
          fillsBody: true,
          child: wide
              ? DesktopToday(
                  model: model,
                  actions: actions,
                  onOpen: open,
                  onEdit: edit,
                  onFocus: focus,
                )
              : Stack(
                  children: [
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 192),
                      children: [
                        HomeHeader(now: state.now),
                        const TrackingHomeTools(),
                        const WeekGoalsCard(),
                        const SizedBox(height: 16),
                        HomeFilters(
                          scope: state.scope,
                          companions: overview?.companions ?? [],
                          onSelected: model.setScope,
                        ),
                        const SizedBox(height: 24),
                        LoadingRegion(
                          loading: state.isLoading && overview == null,
                          label: home.text('loadingToday'),
                          placeholder: const _TodayPlaceholder(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (state.failure case final failure?) ...[
                                Text(l.failure(failure)),
                                TextButton.icon(
                                  onPressed: model.load,
                                  icon: const Icon(Icons.refresh),
                                  label: Text(l.text('retry')),
                                ),
                              ] else if (overview != null) ...[
                                HomeSummary(progress: overview.progress),
                                const SizedBox(height: 24),
                                if (overview.entries.isEmpty) ...[
                                  Text(
                                    state.scope == const DailyTaskScope.all()
                                        ? l.text('empty')
                                        : home.text('filterEmpty'),
                                  ),
                                  TextButton(
                                    onPressed: () => model.setScope(
                                      const DailyTaskScope.all(),
                                    ),
                                    child: Text(home.text('reset')),
                                  ),
                                ],
                                HomeAgenda(
                                  sections: overview.sections,
                                  actions: actions,
                                  streaks: state.streaks,
                                  onFocus: focus,
                                  onOpen: open,
                                  onEdit: edit,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: LoadingRegion(
                        loading: state.isLoading && overview != null,
                        label: home.text('refreshingToday'),
                        placeholder: const QuietThread(),
                        child: const SizedBox.shrink(),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 88,
                      child: TaskUndoBanner(model: actions),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _TodayPlaceholder extends StatelessWidget {
  const _TodayPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              spacing: 16,
              children: [
                EmptyRing(size: 60),
                Expanded(
                  child: LoadingPaper(
                    Column(
                      spacing: 8,
                      children: [
                        LoadingBone(.70, 16),
                        LoadingBone(.90, 12),
                        LoadingBone(.55, 12),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          HomeLocalizations.of(context).text('rhythm'),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        LoadingPaper(
          Column(
            spacing: 6,
            children: [
              for (final (titleWidth, pillWidths) in const [
                (.62, [60.0, 44.0]),
                (.48, [72.0]),
                (.74, [52.0, 64.0]),
                (.40, [60.0]),
              ])
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        const SizedBox(width: 24, child: LoadingBone(1, 24)),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              LoadingBone(titleWidth, 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final width in pillWidths)
                                    SizedBox(
                                      width: width,
                                      child: const LoadingBone(1, 18),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
