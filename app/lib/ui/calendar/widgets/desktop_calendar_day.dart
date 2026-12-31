import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/widgets/task_menu.dart';
import 'package:app/ui/tasks/widgets/task_row.dart';

import 'calendar_entry_card.dart';
import 'calendar_text.dart';

/// The selected day: its counts and its tasks, or why there are none.
class DesktopCalendarDay extends StatelessWidget {
  const DesktopCalendarDay({
    super.key,
    required this.model,
    required this.actions,
    required this.onCreate,
    required this.onFocus,
    required this.onEdit,
    required this.onOpen,
  });
  final CalendarViewModel model;
  final TaskActionsViewModel actions;
  final VoidCallback? onCreate;
  final ValueChanged<TaskAggregate> onFocus, onEdit, onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final calendar = model.calendar;
    final entries = calendarByTime(calendar.selectedEntries);
    final done = entries.where((e) => e.isDone).length;
    final data = calendar.data;
    // Saved entries stay while they reload, so that rows keep the focus.
    final loading = data == null || (model.isLoading && entries.isEmpty);
    return Padding(
      key: const ValueKey('selected-day'),
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    MaterialLocalizations.of(context)
                        .formatFullDate(calendar.selected),
                    style: theme.headlineMedium?.copyWith(
                      color: palette.primary,
                    ),
                  ),
                ),
                if (!model.hasError && !loading)
                  Text(
                    calendarText(
                      context,
                      '${entries.length - done} pending · $done done',
                      '${entries.length - done} pendentes · $done concluídas',
                    ),
                    style: theme.bodyMedium?.copyWith(
                      color: palette.subtleText,
                    ),
                  ),
              ],
            ),
          ),
          if (model.hasError)
            ..._state(
              context,
              calendarText(
                context,
                'Calendar data is currently unavailable.',
                'Os dados do calendário estão indisponíveis no momento.',
              ),
              calendarText(context, 'Try again', 'Tentar novamente'),
              model.load,
            )
          else if (loading)
            ..._state(
              context,
              calendarText(
                context,
                'Loading calendar…',
                'Carregando calendário…',
              ),
            )
          else if (entries.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in entries) _row(context, entry, data),
              ],
            )
          else if (calendar.cadence != null || calendar.participantId != null)
            ..._state(
              context,
              calendarText(
                context,
                'No entries for this day and these filters.',
                'Nenhuma atividade para este dia e filtros.',
              ),
              calendarText(context, 'Show all tasks', 'Mostrar todas'),
              _clearFilters,
            )
          else
            ..._state(
              context,
              calendarText(
                context,
                'No tasks for this day. Create a task to begin.',
                'Nenhuma tarefa neste dia. Crie uma tarefa para começar.',
              ),
              TaskLocalizations.of(context).text('createTask'),
              onCreate,
            ),
        ],
      ),
    );
  }

  void _clearFilters() {
    model.setCadence(null);
    if (model.calendar.participantId case final id?) {
      model.toggleParticipant(id);
    }
  }

  List<Widget> _state(
    BuildContext context,
    String message, [
    String? action,
    VoidCallback? onPressed,
  ]) => [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Text(
        message,
        style: TextStyle(color: ActivityPalette.of(context).subtleText),
      ),
    ),
    if (action != null)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(onPressed: onPressed, child: Text(action)),
      ),
  ];

  Widget _row(BuildContext context, CalendarEntry entry, CalendarData data) {
    final aggregate = entry.taskAggregate;
    if (aggregate == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: CalendarEntryCard(entry: entry, participants: data.participants),
      );
    }
    final streak = model.streaks[aggregate.task.id.value];
    return DesktopTaskRow(
      key: ValueKey(aggregate.occurrence.id),
      aggregate: aggregate,
      actions: actions,
      onTap: () => onOpen(aggregate),
      note:
          streak != null &&
              aggregate.task.schedule.cadence == TaskCadence.daily &&
              aggregate.task.schedule.streakEnabled
          ? TaskLocalizations.of(context).streak(streak)
          : null,
      trailing: TaskMenu(
        aggregate: aggregate,
        actions: actions,
        onFocus: () => onFocus(aggregate),
        onEdit: () => onEdit(aggregate),
      ),
    );
  }
}
