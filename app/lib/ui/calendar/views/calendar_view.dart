import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/focus/views/open_focus.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tasks/widgets/task_card.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';
import 'package:app/ui/calendar/widgets/calendar_date_grid.dart';
import 'package:app/ui/calendar/widgets/calendar_entry_card.dart';
import 'package:app/ui/calendar/widgets/calendar_filters.dart';
import 'package:app/ui/calendar/widgets/calendar_legend.dart';
import 'package:app/ui/calendar/widgets/calendar_mode_toggle.dart';
import 'package:app/ui/calendar/widgets/calendar_text.dart';
import 'package:app/ui/calendar/widgets/desktop_calendar.dart';
import 'package:app/ui/calendar/widgets/desktop_calendar_header.dart';

class CalendarView extends ConsumerWidget {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(calendarViewModelProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        model,
        // Says when the day changes, for the mark of today.
        if (isWideWindow(context)) ref.watch(todayViewModelProvider),
      ]),
      builder: (context, _) => _buildCalendar(context, model, ref),
    );
  }

  Widget _buildCalendar(
    BuildContext context,
    CalendarViewModel model,
    WidgetRef ref,
  ) {
    final actions = ref.watch(taskActionsViewModelProvider);
    final taskStrings = TaskLocalizations.of(context);
    final l = MaterialLocalizations.of(context);
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    String tr(String en, String br) => pt ? br : en;
    final calendar = model.calendar;
    final days = calendar.visibleDays;
    final visibleRange = LocalDateRange(
      LocalDate(days.first.year, days.first.month, days.first.day),
      LocalDate(days.last.year, days.last.month, days.last.day),
    );
    final selectedEntries = calendar.selectedEntries;

    final doneCount = selectedEntries.where((entry) => entry.isDone).length;
    final pendingCount = selectedEntries.length - doneCount;
    void createTask() => openTaskEditor(
      context,
      TaskEditorRequest(
        range: visibleRange,
        date: LocalDate(
          calendar.selected.year,
          calendar.selected.month,
          calendar.selected.day,
        ),
      ),
    );
    final canCreate = !model.hasError && !model.isLoading;
    final wide = isWideWindow(context);
    TaskEditorRequest editRequest(
      TaskAggregate aggregate, {
      bool range = true,
    }) => TaskEditorRequest(
      range: range ? visibleRange : null,
      date: aggregate.occurrence.effectiveDate,
      taskId: aggregate.task.id,
      occurrenceId: aggregate.occurrence.id,
    );
    void edit(TaskAggregate aggregate) =>
        openTaskEditor(context, editRequest(aggregate));
    void open(TaskAggregate aggregate) => openTaskTracking(
      context,
      ref,
      aggregate.task.id.value,
      aggregate: aggregate,
      onEdit: (context) =>
          openTaskEditor(context, editRequest(aggregate, range: false)),
    );
    void focus(TaskAggregate aggregate) =>
        openFocus(context, aggregate: aggregate);
    final title = tr('Calendar', 'Calendário');
    final phrase = tr(
      'A gentler view ahead',
      'Uma visão tranquila dos próximos dias',
    );
    final clock = ref.read(taskClockProvider);
    return ApplicationShell(
      destination: AppDestination.calendar,
      title: calendarPeriod(context, calendar),
      phrase: phrase,
      headerActions: wide ? calendarHeaderActions(context, model, clock) : [],
      fillsBody: true,
      primaryAction: PrimaryAction(
        label: taskStrings.text('newTask'),
        onPressed: canCreate ? createTask : null,
        showsShortcut: true,
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: taskStrings.text('createTask'),
        onPressed: canCreate ? createTask : null,
        backgroundColor: ActivityPalette.of(context).primary,
        foregroundColor: ActivityPalette.of(context).onPrimary,
        child: const Icon(Icons.add),
      ),
      child: wide
          ? DesktopCalendar(
              model: model,
              actions: actions,
              today: clock().toLocal(),
              onCreate: canCreate ? createTask : null,
              onFocus: focus,
              onEdit: edit,
              onOpen: open,
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                // Narrow windows give the grid the room that seven dates need.
                final width = constraints.maxWidth;
                final inset = ((width - 336) / 2).clamp(0.0, 16.0);
                final outer = width < 336
                    ? ((width - 310) / 2).clamp(0.0, 5.0)
                    : inset;
                return Stack(
                  children: [
                    ListView(
                      padding: EdgeInsets.fromLTRB(outer, 16, outer, 192),
                      children: [
                        ScreenTitleBar(title: title, phrase: phrase),
                        const SizedBox(height: 16),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: CalendarModeToggle(
                            weekMode: calendar.weekMode,
                            monthLabel: tr('Month', 'Mês'),
                            weekLabel: tr('Week', 'Semana'),
                            onChanged: model.setWeekMode,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LoadingRegion(
                          loading: model.isLoading,
                          label: tr(
                            'Loading calendar…',
                            'Carregando calendário…',
                          ),
                          placeholder: const QuietThread(),
                          child: const SizedBox.shrink(),
                        ),
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: width >= 400 ? 16 : 0,
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsetsDirectional.only(
                                          start: width >= 400 ? 0 : 16,
                                        ),
                                        child: _MonthHeading(
                                          date: calendar.selected,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: calendar.weekMode
                                          ? tr(
                                              'Previous week',
                                              'Semana anterior',
                                            )
                                          : tr(
                                              'Previous month',
                                              'Mês anterior',
                                            ),
                                      onPressed: () => model.move(-1),
                                      icon: const Icon(Icons.chevron_left),
                                    ),
                                    IconButton(
                                      tooltip: calendar.weekMode
                                          ? tr('Next week', 'Próxima semana')
                                          : tr('Next month', 'Próximo mês'),
                                      onPressed: () => model.move(1),
                                      icon: const Icon(Icons.chevron_right),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                CalendarDateGrid(model: model),
                                const SizedBox(height: 16),
                                const CalendarLegend(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (model.isLoading && calendar.data == null)
                          const SizedBox.shrink()
                        else if (model.hasError) ...[
                          Text(
                            tr(
                              'Calendar data is currently unavailable.',
                              'Os dados do calendário estão indisponíveis no momento.',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: OutlinedButton(
                              onPressed: model.load,
                              child: Text(tr('Try again', 'Tentar novamente')),
                            ),
                          ),
                        ] else ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final chip in calendarFilterChips(
                                  context,
                                  model,
                                ))
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: chip,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            tr('Selected agenda', 'Agenda selecionada'),
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          Text(
                            l.formatFullDate(calendar.selected),
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            TaskLocalizations.of(context)
                                .counts(pendingCount, doneCount),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          for (final entry in selectedEntries)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: entry.taskAggregate != null
                                  ? TaskCard(
                                      aggregate: entry.taskAggregate!,
                                      onFocus: () =>
                                          focus(entry.taskAggregate!),
                                      onOpen: () => open(entry.taskAggregate!),
                                      actions: actions,
                                      streak:
                                          model.streaks[entry
                                              .taskAggregate!
                                              .task
                                              .id
                                              .value],
                                      onEdit: () => edit(entry.taskAggregate!),
                                    )
                                  : CalendarEntryCard(
                                      entry: entry,
                                      participants: calendar.data!.participants,
                                    ),
                            ),
                          if (selectedEntries.isEmpty)
                            Text(
                              tr(
                                'No entries for this day and these filters.',
                                'Nenhuma atividade para este dia e filtros.',
                              ),
                            ),
                        ],
                      ],
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 88,
                      child: TaskUndoBanner(model: actions),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _MonthHeading extends StatelessWidget {
  const _MonthHeading({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final formatted = MaterialLocalizations.of(context).formatMonthYear(date);
    final year = date.year.toString();
    final yearIndex = formatted.lastIndexOf(year);
    final monthStyle = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(color: ActivityPalette.of(context).primary);
    final yearStyle = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: ActivityPalette.of(context).outlineText);
    if (yearIndex < 0) return Text(formatted, style: monthStyle);
    return Text.rich(
      TextSpan(
        style: monthStyle,
        children: [
          TextSpan(text: formatted.substring(0, yearIndex)),
          TextSpan(
            text: formatted.substring(yearIndex, yearIndex + year.length),
            style: yearStyle,
          ),
          TextSpan(text: formatted.substring(yearIndex + year.length)),
        ],
      ),
    );
  }
}
