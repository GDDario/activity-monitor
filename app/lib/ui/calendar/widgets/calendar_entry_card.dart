import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

/// An entry with no task behind it: shown, without actions.
class CalendarEntryCard extends StatelessWidget {
  const CalendarEntryCard({
    super.key,
    required this.entry,
    required this.participants,
  });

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
