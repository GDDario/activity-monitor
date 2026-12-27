import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

import 'calendar_legend.dart';
import 'calendar_text.dart';

/// The month or week as dates with indicators, scrolled horizontally where
/// seven date targets do not fit.
class CalendarDateGrid extends StatelessWidget {
  const CalendarDateGrid({super.key, required this.model});

  final CalendarViewModel model;

  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context);
    final calendar = model.calendar;
    final days = calendar.visibleDays;
    return _CalendarGridViewport(
      selected: calendar.selected,
      weekMode: calendar.weekMode,
      child: Column(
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
                        ...calendarDayCategories(
                          context,
                          calendarEntriesOn(day, calendar.matchingEntries),
                        ),
                      ].join(', '),
                      child: ExcludeSemantics(
                        child: TextButton(
                          onPressed: () => model.selectDate(day),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            foregroundColor:
                                day.month == calendar.selected.month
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
                                  calendar.matchingEntries.any(
                                    (entry) =>
                                        DateUtils.isSameDay(entry.date, day),
                                  ))
                                const SizedBox(height: 4),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 1,
                                children: [
                                  if (calendar.matchingEntries.any(
                                    (e) =>
                                        DateUtils.isSameDay(e.date, day) &&
                                        e.participantIds.isEmpty,
                                  ))
                                    CalendarIndicator.solo(
                                      selected: DateUtils.isSameDay(
                                        day,
                                        calendar.selected,
                                      ),
                                    ),
                                  if (calendar.matchingEntries.any(
                                    (e) =>
                                        DateUtils.isSameDay(e.date, day) &&
                                        e.participantIds.isNotEmpty,
                                  ))
                                    CalendarIndicator.collaborative(
                                      selected: DateUtils.isSameDay(
                                        day,
                                        calendar.selected,
                                      ),
                                    ),
                                  if (calendar.matchingEntries.any(
                                    (e) =>
                                        DateUtils.isSameDay(e.date, day) &&
                                        e.cadence != CalendarCadence.oneTime,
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
      ),
    );
  }
}

class _CalendarGridViewport extends StatefulWidget {
  const _CalendarGridViewport({
    required this.selected,
    required this.weekMode,
    required this.child,
  });

  final DateTime selected;
  final bool weekMode;
  final Widget child;

  @override
  State<_CalendarGridViewport> createState() => _CalendarGridViewportState();
}

class _CalendarGridViewportState extends State<_CalendarGridViewport> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(covariant _CalendarGridViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.weekMode != widget.weekMode) {
      _revealSelected();
    }
  }

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      if (position.maxScrollExtent == 0) return;
      final gridWidth = position.viewportDimension + position.maxScrollExtent;
      final width = gridWidth / 7;
      final left = (widget.selected.weekday % 7) * width;
      final right = left + width;
      var offset = position.pixels;
      if (left < offset) offset = left;
      if (right > offset + position.viewportDimension) {
        offset = right - position.viewportDimension;
      }
      _scrollController.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Keep whole date targets visible at either edge when revealing selection.
      final viewportWidth = constraints.maxWidth < 336
          ? (constraints.maxWidth / 48).floor() * 48.0
          : constraints.maxWidth;
      return Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: viewportWidth,
          child: Scrollbar(
            controller: _scrollController,
            thumbVisibility: constraints.maxWidth < 336,
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth < 336 ? 336 : constraints.maxWidth,
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    },
  );
}
