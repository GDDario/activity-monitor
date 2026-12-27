import 'package:material_ui/material_ui.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/people/people_localizations.dart';

class PeopleOverview extends StatelessWidget {
  const PeopleOverview({super.key, required this.snapshot});
  final PeopleSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context), t = Theme.of(context).textTheme;
    Widget metric(String heading, String value, String label) => Column(
      children: [
        Text(heading, style: t.labelMedium, textAlign: TextAlign.center),
        Text(
          value,
          style: t.headlineMedium?.copyWith(
            color: ActivityPalette.of(context).primary,
          ),
        ),
        Text(label, style: t.bodySmall, textAlign: TextAlign.center),
      ],
    );
    final cards = [
      metric(
        l.text('collaborators'),
        '${snapshot.people.length}',
        l.text('totalPeople'),
      ),
      metric(
        l.text('active'),
        '${snapshot.activeShared}',
        l.text('activeShared'),
      ),
    ];
    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) =>
                c.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [cards[0], const SizedBox(height: 8), cards[1]],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 8),
                      Expanded(child: cards[1]),
                    ],
                  ),
          ),
          const Divider(height: 24),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(l.text('dynamic'), style: t.labelLarge),
                  if (snapshot.total > 0)
                    Text(
                      '${snapshot.soloPercent}% / ${snapshot.sharedPercent}%',
                      style: t.labelLarge,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.total == 0)
                Text(l.text('noToday'))
              else
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 16,
                  children: [
                    Text('${l.text('solo')} (${snapshot.soloPercent}%)'),
                    Text('${l.text('shared')} (${snapshot.sharedPercent}%)'),
                  ],
                ),
              const SizedBox(height: 8),
              WorkDynamicBar(snapshot: snapshot),
            ],
          ),
        ],
      ),
    );
  }
}

/// Today's solo and collaborative work as two parts of one bar.
class WorkDynamicBar extends StatelessWidget {
  const WorkDynamicBar({super.key, required this.snapshot});
  final PeopleSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    return Semantics(
      label: snapshot.total == 0
          ? l.text('noToday')
          : '${l.text('shared')}: ${snapshot.sharedPercent}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 8,
          child: snapshot.total == 0
              ? ColoredBox(color: ActivityPalette.of(context).outline)
              : Row(
                  children: [
                    if (snapshot.solo > 0)
                      Expanded(
                        flex: snapshot.solo,
                        child: ColoredBox(
                          key: const ValueKey('people-solo-bar'),
                          color: ActivityPalette.of(context).outline,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    if (snapshot.shared > 0)
                      Expanded(
                        flex: snapshot.shared,
                        child: ColoredBox(
                          key: const ValueKey('people-shared-bar'),
                          color: ActivityPalette.of(context).primary,
                          child: const SizedBox.expand(),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ActivityPalette.of(context).surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: ActivityPalette.of(context).border),
    ),
    child: child,
  );
}
