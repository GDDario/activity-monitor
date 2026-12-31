import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

import 'calendar_text.dart';

/// What the indicators of the grid stand for.
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key, this.titles = false});

  /// Whether it explains the markers beside titles, not the date indicators.
  final bool titles;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 8,
    children: [
      _LegendItem(
        indicator: titles
            ? const CalendarMarker(shared: false)
            : const CalendarIndicator.solo(),
        label: calendarText(context, 'Solo / Habit', 'Individual / Hábito'),
      ),
      _LegendItem(
        indicator: titles
            ? const CalendarMarker(shared: true)
            : const CalendarIndicator.collaborative(),
        label: calendarText(context, 'Collaborative', 'Colaborativo'),
      ),
      _LegendItem(
        indicator: const CalendarIndicator.cadence(),
        label: calendarText(context, 'Cadence active', 'Cadência ativa'),
        color: ActivityPalette.of(context).primary,
      ),
    ],
  );
}

/// The mark beside a title in a day cell: a disc for a solo entry, a diamond
/// for a collaborative one.
class CalendarMarker extends StatelessWidget {
  const CalendarMarker({super.key, required this.shared});

  final bool shared;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final icon = Icon(
      shared ? Icons.square : Icons.circle,
      key: ValueKey('marker-${shared ? 'shared' : 'solo'}'),
      size: shared ? 7 : 8,
      color: shared ? palette.secondary : palette.soloIndicator,
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 10,
        child: Center(
          child: shared ? Transform.rotate(angle: pi / 4, child: icon) : icon,
        ),
      ),
    );
  }
}

class CalendarIndicator extends StatelessWidget {
  const CalendarIndicator.solo({super.key, bool selected = false})
    : kind = 0,
      icon = Icons.circle,
      size = selected ? 10 : 8;
  const CalendarIndicator.collaborative({super.key, bool selected = false})
    : kind = 1,
      icon = Icons.square_rounded,
      size = selected ? 10 : 8;
  const CalendarIndicator.cadence({super.key, bool selected = false})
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
