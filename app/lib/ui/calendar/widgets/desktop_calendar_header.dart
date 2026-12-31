import 'package:material_ui/material_ui.dart';

import 'package:app/ui/calendar/view_models/calendar_view_model.dart';

import 'calendar_mode_toggle.dart';
import 'calendar_text.dart';

/// Previous, next, Today and Month/Week for the wide header (REQ-DSK-012).
List<Widget> calendarHeaderActions(
  BuildContext context,
  CalendarViewModel model,
  DateTime Function() clock,
) {
  String tr(String en, String br) => calendarText(context, en, br);
  final week = model.calendar.weekMode;
  return [
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: week
              ? tr('Previous week', 'Semana anterior')
              : tr('Previous month', 'Mês anterior'),
          onPressed: () => model.move(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: week
              ? tr('Next week', 'Próxima semana')
              : tr('Next month', 'Próximo mês'),
          onPressed: () => model.move(1),
          icon: const Icon(Icons.chevron_right),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => model.selectDate(clock().toLocal()),
          child: Text(tr('Today', 'Hoje')),
        ),
      ],
    ),
    CalendarModeToggle(
      weekMode: week,
      monthLabel: tr('Month', 'Mês'),
      weekLabel: tr('Week', 'Semana'),
      onChanged: model.setWeekMode,
    ),
  ];
}
