import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

import 'calendar_text.dart';

/// The cadence and participant filters. A [quiet] chip has no surface until
/// selected. Nothing is offered without data.
List<Widget> calendarFilterChips(
  BuildContext context,
  CalendarViewModel model, {
  bool quiet = false,
}) {
  final data = model.calendar.data;
  if (data == null) return const [];
  final calendar = model.calendar;
  final palette = ActivityPalette.of(context);
  Widget chip(String label, bool selected, VoidCallback onSelected) =>
      FilterChip(
        label: Text(label),
        selected: selected,
        selectedColor: palette.primary,
        backgroundColor: quiet ? Colors.transparent : palette.surfaceMuted,
        labelStyle: TextStyle(
          color: selected ? palette.onPrimary : palette.mutedInk,
        ),
        showCheckmark: false,
        side: quiet
            ? BorderSide.none
            : BorderSide(
                color: selected
                    ? palette.primary
                    : palette.outline.withValues(alpha: .4),
              ),
        onSelected: (_) => onSelected(),
      );
  return [
    for (final (cadence, en, br) in const [
      (null, 'All Tasks', 'Todas as tarefas'),
      (CalendarCadence.daily, 'Daily Habits', 'Hábitos diários'),
      (CalendarCadence.weekly, 'Weekly', 'Semanal'),
      (CalendarCadence.oneTime, 'One-Time', 'Uma vez'),
    ])
      chip(
        calendarText(context, en, br),
        calendar.cadence == cadence,
        () => model.setCadence(cadence),
      ),
    for (final person in data.participants)
      chip(
        person.name,
        calendar.participantId == person.id,
        () => model.toggleParticipant(person.id),
      ),
  ];
}
