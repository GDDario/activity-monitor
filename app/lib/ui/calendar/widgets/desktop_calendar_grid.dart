import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

import 'calendar_legend.dart';
import 'calendar_text.dart';

/// The month or week as cells naming their tasks. Each cell names as many as
/// its height holds and counts the others.
class DesktopCalendarGrid extends StatelessWidget {
  const DesktopCalendarGrid({
    super.key,
    required this.model,
    required this.today,
    required this.height,
  });
  final CalendarViewModel model;
  final DateTime today;

  /// The room to fill. Cells that would not hold one title keep their minimum
  /// height and the page scrolls.
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final l = MaterialLocalizations.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final calendar = model.calendar;
    final days = calendar.visibleDays;
    final entriesByDate = <DateTime, List<CalendarEntry>>{};
    for (final entry in calendar.matchingEntries) {
      (entriesByDate[DateUtils.dateOnly(entry.date)] ??= []).add(entry);
    }
    final header = 16 * scale + 17;
    final cell = max(
      12 + 64 * scale,
      ((height - header - 2) / (days.length ~/ 7)).floorToDouble(),
    );
    final line = BorderSide(color: palette.border);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.all(1),
      child: Column(
        children: [
          Container(
            height: header,
            decoration: BoxDecoration(border: Border(bottom: line)),
            child: Row(
              children: [
                for (final day in days.take(7))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Text(
                        // The full date starts with the weekday's name.
                        l.formatFullDate(day).split(',').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.labelMedium?.copyWith(
                          color: palette.subtleText,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var row = 0; row < days.length; row += 7)
            SizedBox(
              height: cell,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final day in days.skip(row).take(7))
                    Expanded(
                      child: _DayCell(
                        key: ValueKey(
                          'day-${day.year}-${day.month}-${day.day}',
                        ),
                        day: day,
                        height: cell,
                        entries:
                            entriesByDate[DateUtils.dateOnly(day)] ?? const [],
                        selected: DateUtils.isSameDay(day, calendar.selected),
                        today: DateUtils.isSameDay(day, today),
                        adjacent:
                            !calendar.weekMode &&
                            day.month != calendar.selected.month,
                        // A month condenses daily habits unless asked for them.
                        condensesHabits:
                            !calendar.weekMode &&
                            calendar.cadence != CalendarCadence.daily,
                        onTap: () => model.selectDate(day),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.day,
    required this.height,
    required this.entries,
    required this.selected,
    required this.today,
    required this.adjacent,
    required this.condensesHabits,
    required this.onTap,
  });
  final DateTime day;
  final double height;
  final List<CalendarEntry> entries;
  final bool selected, today, adjacent, condensesHabits;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    String tr(String en, String br) => calendarText(context, en, br);
    final listed = calendarByTime([
      for (final entry in entries)
        if (!condensesHabits || entry.cadence != CalendarCadence.daily) entry,
    ]);
    final habits = entries.length - listed.length;
    final line = 20 * scale + 2;
    final room = height - 8 - 28 * scale;
    final shown = habits == 0 && listed.length * line <= room
        ? listed.length
        : ((room - 16 * scale) / line).floor().clamp(0, listed.length);
    final more = listed.length - shown;
    final rest = [
      if (more > 0) tr('+$more more', '+$more mais'),
      if (habits > 0)
        tr('$habits daily', '$habits ${habits == 1 ? 'diário' : 'diários'}'),
    ].join(' · ');
    final count = entries.length;
    final number = Text(
      '${day.day}',
      style: theme.bodySmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: today
            ? palette.onPrimary
            : adjacent
            ? palette.subtleText
            : palette.ink,
      ),
    );
    Widget content = Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              key: today ? const ValueKey('today') : null,
              width: 28 * scale,
              height: 28 * scale,
              alignment: Alignment.center,
              decoration: today
                  ? BoxDecoration(
                      color: palette.primary,
                      shape: BoxShape.circle,
                    )
                  : null,
              child: number,
            ),
          ),
          for (final entry in listed.take(shown)) _title(context, entry, scale),
          const Spacer(),
          if (rest.isNotEmpty)
            SizedBox(
              height: 16 * scale,
              // Shrinks rather than losing a count.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  rest,
                  style: theme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w400,
                    color: palette.subtleText,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (selected) {
      // An outline, so that the selection is not told by color alone.
      content = DecoratedBox(
        key: const ValueKey('selection'),
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: palette.primary, width: 2),
        ),
        child: content,
      );
    }
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      onTap: onTap,
      label: [
        MaterialLocalizations.of(context).formatFullDate(day),
        if (today) tr('Today', 'Hoje'),
        ...calendarDayCategories(context, entries),
        tr(
          '$count ${count == 1 ? 'task' : 'tasks'}',
          '$count ${count == 1 ? 'tarefa' : 'tarefas'}',
        ),
      ].join(', '),
      child: ExcludeSemantics(
        child: Material(
          color: selected
              ? palette.selectedBadge.withValues(alpha: .5)
              : Colors.transparent,
          child: InkWell(
            onTap: onTap,
            focusColor: palette.primary.withValues(alpha: .16),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: BorderDirectional(
                  end: BorderSide(color: palette.border),
                  bottom: BorderSide(color: palette.border),
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context, CalendarEntry entry, double scale) {
    final palette = ActivityPalette.of(context);
    return Container(
      height: 20 * scale,
      margin: const EdgeInsets.only(top: 2),
      child: Row(
        spacing: 4,
        children: [
          CalendarMarker(shared: entry.participantIds.isNotEmpty),
          Expanded(
            child: Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w400,
                height: 20 / 12,
                color: entry.isDone ? palette.subtleText : palette.ink,
                decoration: entry.isDone ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (entry.cadence != CalendarCadence.oneTime)
            Icon(Icons.sync, size: 12, color: palette.primary),
        ],
      ),
    );
  }
}
