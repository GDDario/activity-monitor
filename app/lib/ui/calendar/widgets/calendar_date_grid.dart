import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

import 'calendar_legend.dart';
import 'calendar_text.dart';

/// The month or week as dates with indicators, seven to a row.
class CalendarDateGrid extends StatelessWidget {
  const CalendarDateGrid({super.key, required this.model});

  final CalendarViewModel model;

  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context);
    final calendar = model.calendar;
    final days = calendar.visibleDays;
    final entriesByDate = <DateTime, List<CalendarEntry>>{};
    for (final entry in calendar.matchingEntries) {
      (entriesByDate[DateUtils.dateOnly(entry.date)] ??= []).add(entry);
    }
    List<CalendarEntry> entriesOn(DateTime day) =>
        entriesByDate[day] ?? const [];
    return Column(
      children: [
        Row(
          children: [
            for (final weekday in l.narrowWeekdays)
              Expanded(child: Center(child: Text(weekday))),
          ],
        ),
        for (var row = 0; row < days.length; row += 7)
          Row(
            children: [
              for (final day in days.skip(row).take(7))
                Expanded(
                  child: Semantics(
                    button: true,
                    onTap: () => model.selectDate(day),
                    selected: DateUtils.isSameDay(day, calendar.selected),
                    label: [
                      l.formatFullDate(day),
                      ...calendarDayCategories(context, entriesOn(day)),
                    ].join(', '),
                    child: ExcludeSemantics(
                      child: TextButton(
                        onPressed: () => model.selectDate(day),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: day.month == calendar.selected.month
                              ? ActivityPalette.of(context).ink
                              : Theme.of(context).disabledColor,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: const EdgeInsets.all(6),
                              decoration:
                                  DateUtils.isSameDay(day, calendar.selected)
                                  ? BoxDecoration(
                                      color: ActivityPalette.of(context)
                                          .primary,
                                      shape: BoxShape.circle,
                                    )
                                  : null,
                              child: Center(
                                child: Text(
                                  '${day.day}',
                                  style:
                                      DateUtils.isSameDay(
                                        day,
                                        calendar.selected,
                                      )
                                      ? TextStyle(
                                          color: ActivityPalette.of(context)
                                              .onPrimary,
                                          fontWeight: FontWeight.bold,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            if (DateUtils.isSameDay(day, calendar.selected) &&
                                entriesOn(day).isNotEmpty)
                              const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 1,
                              children: [
                                if (entriesOn(day)
                                    .any((e) => e.participantIds.isEmpty))
                                  CalendarIndicator.solo(
                                    selected: DateUtils.isSameDay(
                                      day,
                                      calendar.selected,
                                    ),
                                  ),
                                if (entriesOn(day)
                                    .any((e) => e.participantIds.isNotEmpty))
                                  CalendarIndicator.collaborative(
                                    selected: DateUtils.isSameDay(
                                      day,
                                      calendar.selected,
                                    ),
                                  ),
                                if (entriesOn(day).any(
                                  (e) => e.cadence != CalendarCadence.oneTime,
                                ))
                                  CalendarIndicator.cadence(
                                    selected: DateUtils.isSameDay(
                                      day,
                                      calendar.selected,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
