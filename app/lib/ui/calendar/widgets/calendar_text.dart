import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_state.dart';

/// The calendar's own strings, in English or Portuguese.
String calendarText(BuildContext context, String en, String br) =>
    Localizations.localeOf(context).languageCode == 'pt' ? br : en;

/// What a day holds, as said to assistive technology.
List<String> calendarDayCategories(
  BuildContext context,
  Iterable<CalendarEntry> entries,
) => [
  if (entries.any((e) => e.participantIds.isEmpty))
    calendarText(context, 'Solo / Habit', 'Individual / Hábito'),
  if (entries.any((e) => e.participantIds.isNotEmpty))
    calendarText(context, 'Collaborative', 'Colaborativo'),
  if (entries.any((e) => e.cadence != CalendarCadence.oneTime))
    calendarText(context, 'Cadence active', 'Cadência ativa'),
];

/// The entries of [day] among [entries].
List<CalendarEntry> calendarEntriesOn(
  DateTime day,
  List<CalendarEntry> entries,
) => [
  for (final entry in entries)
    if (DateUtils.isSameDay(entry.date, day)) entry,
];

/// Earliest first, then those without a time, otherwise as loaded.
List<CalendarEntry> calendarByTime(List<CalendarEntry> entries) {
  int minute(CalendarEntry e) =>
      e.taskAggregate?.occurrence.timeWindow?.startMinute ?? 24 * 60;
  final indexed = entries.indexed.toList()
    ..sort((a, b) {
      final order = minute(a.$2).compareTo(minute(b.$2));
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, entry) in indexed) entry];
}

/// The month and year shown, or the dates of the week.
String calendarPeriod(BuildContext context, CalendarState calendar) {
  final l = MaterialLocalizations.of(context);
  if (calendar.weekMode) {
    final days = calendar.visibleDays;
    return '${l.formatShortMonthDay(days.first)} – '
        '${l.formatShortDate(days.last)}';
  }
  final month = l.formatMonthYear(calendar.selected);
  return month[0].toUpperCase() + month.substring(1);
}
