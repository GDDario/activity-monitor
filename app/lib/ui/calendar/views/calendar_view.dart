import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/focus/views/open_focus.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tasks/widgets/task_card.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

class CalendarView extends ConsumerWidget {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(calendarViewModelProvider);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) =>
            _buildCalendar(context, model, ref, constraints.maxWidth),
      ),
    );
  }

  Widget _buildCalendar(
    BuildContext context,
    CalendarViewModel model,
    WidgetRef ref,
    double width,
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
    final entriesByDate = <DateTime, List<CalendarEntry>>{};
    for (final entry in calendar.matchingEntries) {
      (entriesByDate[DateUtils.dateOnly(entry.date)] ??= []).add(entry);
    }
    List<CalendarEntry> entriesOn(DateTime day) =>
        entriesByDate[day] ?? const [];
    final selectedEntries = entriesOn(calendar.selected);

    final inset = ((width - 336) / 2).clamp(0.0, 16.0);
    final outer = width < 336 ? ((width - 310) / 2).clamp(0.0, 5.0) : inset;

    final doneCount = selectedEntries.where((entry) => entry.isDone).length;
    final pendingCount = selectedEntries.length - doneCount;
    void createTask() => openTaskEditor(
      context,
      ref,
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
    return ApplicationShell(
      destination: AppDestination.calendar,
      floatingActionButton: FloatingActionButton(
        tooltip: taskStrings.text('createTask'),
        onPressed: canCreate ? createTask : null,
        backgroundColor: ActivityPalette.of(context).primary,
        foregroundColor: ActivityPalette.of(context).onPrimary,
        child: const Icon(Icons.add),
      ),
      child: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(outer, 16, outer, 192),
            children: [
              ScreenTitleBar(
                title: tr('Calendar', 'Calendário'),
                phrase: tr(
                  'A gentler view ahead',
                  'Uma visão tranquila dos próximos dias',
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _CalendarModeToggle(
                  weekMode: calendar.weekMode,
                  monthLabel: tr('Month', 'Mês'),
                  weekLabel: tr('Week', 'Semana'),
                  onChanged: model.setWeekMode,
                ),
              ),
              const SizedBox(height: 12),
              LoadingRegion(
                loading: model.isLoading,
                label: tr('Loading calendar…', 'Carregando calendário…'),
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
                              child: _MonthHeading(date: calendar.selected),
                            ),
                          ),
                          IconButton(
                            tooltip: calendar.weekMode
                                ? tr('Previous week', 'Semana anterior')
                                : tr('Previous month', 'Mês anterior'),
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
                      Column(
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
                                      selected: DateUtils.isSameDay(
                                        day,
                                        calendar.selected,
                                      ),
                                      label: [
                                        l.formatFullDate(day),
                                        if (entriesOn(
                                          day,
                                        ).any((e) => e.participantIds.isEmpty))
                                          tr(
                                            'Solo / Habit',
                                            'Individual / Hábito',
                                          ),
                                        if (entriesOn(day).any(
                                          (e) => e.participantIds.isNotEmpty,
                                        ))
                                          tr('Collaborative', 'Colaborativo'),
                                        if (entriesOn(day).any(
                                          (e) =>
                                              e.cadence !=
                                              CalendarCadence.oneTime,
                                        ))
                                          tr(
                                            'Cadence active',
                                            'Cadência ativa',
                                          ),
                                      ].join(', '),
                                      child: ExcludeSemantics(
                                        child: TextButton(
                                          onPressed: () =>
                                              model.selectDate(day),
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            foregroundColor:
                                                day.month ==
                                                    calendar.selected.month
                                                ? ActivityPalette.of(context)
                                                      .ink
                                                : Theme.of(context)
                                                      .disabledColor,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                decoration:
                                                    DateUtils.isSameDay(
                                                      day,
                                                      calendar.selected,
                                                    )
                                                    ? BoxDecoration(
                                                        color:
                                                            ActivityPalette.of(
                                                              context,
                                                            ).primary,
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
                                                            color:
                                                                ActivityPalette.of(
                                                                  context,
                                                                ).onPrimary,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          )
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                              if (DateUtils.isSameDay(
                                                    day,
                                                    calendar.selected,
                                                  ) &&
                                                  entriesOn(day).any(
                                                    (entry) =>
                                                        DateUtils.isSameDay(
                                                          entry.date,
                                                          day,
                                                        ),
                                                  ))
                                                const SizedBox(height: 4),
                                              Wrap(
                                                alignment: WrapAlignment.center,
                                                spacing: 1,
                                                children: [
                                                  if (entriesOn(day).any(
                                                    (e) => e
                                                        .participantIds
                                                        .isEmpty,
                                                  ))
                                                    _CalendarIndicator.solo(
                                                      selected:
                                                          DateUtils.isSameDay(
                                                            day,
                                                            calendar.selected,
                                                          ),
                                                    ),
                                                  if (entriesOn(day).any(
                                                    (e) => e
                                                        .participantIds
                                                        .isNotEmpty,
                                                  ))
                                                    _CalendarIndicator.collaborative(
                                                      selected:
                                                          DateUtils.isSameDay(
                                                            day,
                                                            calendar.selected,
                                                          ),
                                                    ),
                                                  if (entriesOn(day).any(
                                                    (e) =>
                                                        e.cadence !=
                                                        CalendarCadence.oneTime,
                                                  ))
                                                    _CalendarIndicator.cadence(
                                                      selected:
                                                          DateUtils.isSameDay(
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
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 4,
                        runSpacing: 8,
                        children: [
                          _LegendItem(
                            indicator: const _CalendarIndicator.solo(),
                            label: tr('Solo / Habit', 'Individual / Hábito'),
                          ),
                          _LegendItem(
                            indicator: const _CalendarIndicator.collaborative(),
                            label: tr('Collaborative', 'Colaborativo'),
                          ),
                          _LegendItem(
                            indicator: const _CalendarIndicator.cadence(),
                            label: tr('Cadence active', 'Cadência ativa'),
                            color: ActivityPalette.of(context).primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (model.isLoading && calendar.data == null)
                const SizedBox.shrink()
              else if (model.hasError)
                Text(
                  tr(
                    'Calendar data is currently unavailable.',
                    'Os dados do calendário estão indisponíveis no momento.',
                  ),
                )
              else ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final item in <(CalendarCadence?, String)>[
                        (null, tr('All Tasks', 'Todas as tarefas')),
                        (
                          CalendarCadence.daily,
                          tr('Daily Habits', 'Hábitos diários'),
                        ),
                        (CalendarCadence.weekly, tr('Weekly', 'Semanal')),
                        (CalendarCadence.oneTime, tr('One-Time', 'Uma vez')),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(item.$2),
                            selected: calendar.cadence == item.$1,
                            selectedColor: ActivityPalette.of(context).primary,
                            backgroundColor: ActivityPalette.of(context)
                                .surfaceMuted,
                            labelStyle: TextStyle(
                              color: calendar.cadence == item.$1
                                  ? ActivityPalette.of(context).onPrimary
                                  : ActivityPalette.of(context).mutedInk,
                            ),
                            showCheckmark: false,
                            side: BorderSide(
                              color: calendar.cadence == item.$1
                                  ? ActivityPalette.of(context).primary
                                  : ActivityPalette.of(context).outline
                                        .withValues(alpha: .4),
                            ),
                            onSelected: (_) => model.setCadence(item.$1),
                          ),
                        ),
                      for (final person in calendar.data!.participants)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(person.name),
                            selected: calendar.participantId == person.id,
                            selectedColor: ActivityPalette.of(context).primary,
                            backgroundColor: ActivityPalette.of(context)
                                .surfaceMuted,
                            labelStyle: TextStyle(
                              color: calendar.participantId == person.id
                                  ? ActivityPalette.of(context).onPrimary
                                  : ActivityPalette.of(context).mutedInk,
                            ),
                            showCheckmark: false,
                            side: BorderSide(
                              color: calendar.participantId == person.id
                                  ? ActivityPalette.of(context).primary
                                  : ActivityPalette.of(context).outline
                                        .withValues(alpha: .4),
                            ),
                            onSelected: (_) =>
                                model.toggleParticipant(person.id),
                          ),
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
                  pt
                      ? '$pendingCount pendentes · $doneCount concluídas'
                      : '$pendingCount pending · $doneCount done',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (final entry in selectedEntries)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: entry.taskAggregate != null
                        ? TaskCard(
                            aggregate: entry.taskAggregate!,
                            onFocus: () => openFocus(
                              context,
                              ref,
                              aggregate: entry.taskAggregate!,
                            ),
                            onOpen: () => openTaskTracking(
                              context,
                              ref,
                              entry.taskAggregate!.task.id.value,
                              aggregate: entry.taskAggregate!,
                              onEdit: () => openTaskEditor(
                                context,
                                ref,
                                TaskEditorRequest(
                                  date: entry
                                      .taskAggregate!
                                      .occurrence
                                      .effectiveDate,
                                  taskId: entry.taskAggregate!.task.id,
                                  occurrenceId:
                                      entry.taskAggregate!.occurrence.id,
                                ),
                              ),
                            ),
                            actions: actions,
                            streak: model
                                .streaks[entry.taskAggregate!.task.id.value],
                            onEdit: () => openTaskEditor(
                              context,
                              ref,
                              TaskEditorRequest(
                                range: visibleRange,
                                date: entry
                                    .taskAggregate!
                                    .occurrence
                                    .effectiveDate,
                                taskId: entry.taskAggregate!.task.id,
                                occurrenceId:
                                    entry.taskAggregate!.occurrence.id,
                              ),
                            ),
                          )
                        : _CalendarEntryCard(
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
      ),
    );
  }
}

class _CalendarModeToggle extends StatelessWidget {
  const _CalendarModeToggle({
    required this.weekMode,
    required this.monthLabel,
    required this.weekLabel,
    required this.onChanged,
  });

  final bool weekMode;
  final String monthLabel;
  final String weekLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelLarge!;
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(labelStyle.fontSize!) *
        (labelStyle.height ?? 1);
    return Stack(
      key: const ValueKey('calendar-mode-toggle'),
      alignment: Alignment.center,
      children: [
        Positioned(
          left: 0,
          right: 0,
          child: SizedBox(
            height: labelHeight + 12,
            child: DecoratedBox(
              key: const ValueKey('calendar-mode-rail'),
              decoration: ShapeDecoration(
                color: ActivityPalette.of(context).surfaceStrong,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: ActivityPalette.of(context).outline
                        .withValues(alpha: .3),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: AnimatedAlign(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeInOutCubic,
                  alignment: weekMode
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: .5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      key: const ValueKey('calendar-mode-indicator'),
                      decoration: ShapeDecoration(
                        color: ActivityPalette.of(context).surface,
                        shape: const StadiumBorder(),
                        shadows: [
                          BoxShadow(
                            color: ActivityPalette.of(context).ink
                                .withValues(alpha: .12),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SegmentedButton<bool>(
          segments: [
            for (final mode in [false, true])
              ButtonSegment(
                value: mode,
                label: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(mode ? weekLabel : monthLabel),
                ),
              ),
          ],
          selected: {weekMode},
          showSelectedIcon: false,
          style: ButtonStyle(
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const WidgetStatePropertyAll(EdgeInsets.all(2)),
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            splashFactory: NoSplash.splashFactory,
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? ActivityPalette.of(context).primary
                  : ActivityPalette.of(context).mutedInk,
            ),
            side: const WidgetStatePropertyAll(BorderSide.none),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            textStyle: WidgetStateProperty.resolveWith(
              (states) => labelStyle.copyWith(
                decoration: states.contains(WidgetState.focused)
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
          onSelectionChanged: (selection) => onChanged(selection.single),
        ),
      ],
    );
  }
}

class _CalendarEntryCard extends StatelessWidget {
  const _CalendarEntryCard({required this.entry, required this.participants});

  final CalendarEntry entry;
  final List<CalendarParticipant> participants;

  @override
  Widget build(BuildContext context) {
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    final cadence = switch (entry.cadence) {
      CalendarCadence.daily => pt ? 'Hábito diário' : 'Daily Habit',
      CalendarCadence.weekly => pt ? 'Semanal' : 'Weekly',
      CalendarCadence.oneTime => pt ? 'Uma vez' : 'One-Time',
    };
    final names = participants
        .where((person) => entry.participantIds.contains(person.id))
        .map((person) => person.name)
        .join(', ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cadence,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: ActivityPalette.of(context).primary),
            ),
            const SizedBox(height: 8),
            Text(entry.title, style: Theme.of(context).textTheme.headlineSmall),
            if (names.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(names, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarIndicator extends StatelessWidget {
  const _CalendarIndicator.solo({bool selected = false})
    : kind = 0,
      icon = Icons.circle,
      size = selected ? 10 : 8;
  const _CalendarIndicator.collaborative({bool selected = false})
    : kind = 1,
      icon = Icons.square_rounded,
      size = selected ? 10 : 8;
  const _CalendarIndicator.cadence({bool selected = false})
    : kind = 2,
      icon = Icons.sync,
      size = selected ? 14 : 12;
  final int kind;
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return ExcludeSemantics(
      child: Icon(
        icon,
        size: size,
        color: switch (kind) {
          0 => palette.soloIndicator,
          1 => palette.secondary,
          _ => palette.primary,
        },
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.indicator, required this.label, this.color});
  final Widget indicator;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      indicator,
      const SizedBox(width: 2),
      Flexible(
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color ?? ActivityPalette.of(context).mutedInk,
            height: 14 / 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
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
