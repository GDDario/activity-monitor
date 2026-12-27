import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/widgets/segmented_toggle.dart';

/// The Month/Week segmented control.
class CalendarModeToggle extends StatelessWidget {
  const CalendarModeToggle({
    super.key,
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
  Widget build(BuildContext context) => SegmentedToggle(
    name: 'calendar-mode',
    values: const [false, true],
    selected: weekMode,
    label: (week) => week ? weekLabel : monthLabel,
    onChanged: onChanged,
  );
}
