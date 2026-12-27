import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/person.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/people/people_localizations.dart';

import 'person_initials.dart';

String personCategories(PeopleLocalizations l, Person person) =>
    person.categories.isEmpty
    ? l.text('none')
    : [
        for (final category in PersonCategory.values)
          if (person.categories.contains(category)) l.text(category.name),
      ].join(', ');

/// The directory as a table. Columns without room of their own are said under
/// the name.
class PeopleTable extends StatelessWidget {
  const PeopleTable({
    super.key,
    required this.people,
    required this.stats,
    required this.year,
    required this.onTap,
    this.selected,
    this.selectable = true,
  });
  final List<Person> people;
  final Map<String, PersonStats> stats;

  /// Dates of this year are said without it.
  final int year;
  final ValueChanged<Person> onTap;
  final String? selected;
  final bool selectable;

  /// The narrowest table, at normal text size, with one to four columns.
  static const _widths = [0, 300, 460, 590];
  static const _flex = [30, 23, 21, 26];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final l = PeopleLocalizations.of(context);
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final count = _widths
          .where((width) => constraints.maxWidth >= width * scale)
          .length;
      // Categories give way first, then the last activity, then today.
      final columns = [
        0,
        if (count == 4) 1,
        if (count >= 2) 2,
        if (count >= 3) 3,
      ];
      final names = [
        l.text('personColumn'),
        l.text('categoriesColumn'),
        l.text('todayColumn'),
        l.text('last'),
      ];
      final palette = ActivityPalette.of(context);
      return Semantics(
        role: SemanticsRole.table,
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: Semantics(
                role: SemanticsRole.row,
                container: true,
                explicitChildNodes: true,
                child: Row(
                  children: [
                    const SizedBox(width: 3),
                    for (final column in columns)
                      Expanded(
                        flex: _flex[column],
                        child: Semantics(
                          role: SemanticsRole.columnHeader,
                          container: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Text(
                              names[column],
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: palette.subtleText),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            for (final person in people)
              _PersonRow(
                key: ValueKey('person-row-${person.id}'),
                person: person,
                stats: stats[person.id] ?? const PersonStats(),
                columns: columns,
                names: names,
                year: year,
                selected: selectable ? person.id == selected : null,
                onTap: () => onTap(person),
              ),
          ],
        ),
      );
    },
  );
}

class _PersonRow extends StatefulWidget {
  const _PersonRow({
    super.key,
    required this.person,
    required this.stats,
    required this.columns,
    required this.names,
    required this.year,
    required this.selected,
    required this.onTap,
  });
  final Person person;
  final PersonStats stats;
  final List<int> columns;
  final List<String> names;
  final int year;
  final bool? selected;
  final VoidCallback onTap;

  @override
  State<_PersonRow> createState() => _PersonRowState();
}

class _PersonRowState extends State<_PersonRow> {
  bool _hovered = false;

  String _last(BuildContext context) {
    final date = widget.stats.lastDate;
    if (date == null) return PeopleLocalizations.of(context).text('noneYet');
    final day = DateTime.parse(date);
    final material = MaterialLocalizations.of(context);
    final said = day.year == widget.year
        ? material.formatShortMonthDay(day)
        : material.formatShortDate(day);
    return '${widget.stats.lastTitle}, $said';
  }

  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final person = widget.person, selected = widget.selected == true;
    final muted = theme.bodySmall?.copyWith(color: palette.subtleText);
    final values = [
      '',
      personCategories(l, person),
      l.todayShared(widget.stats.active),
      _last(context),
    ];
    final identity = Row(
      spacing: 12,
      children: [
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 18,
            backgroundColor: palette.selectedBadge,
            foregroundColor: palette.badgeInk,
            child: Text(
              personInitials(person.name),
              textScaler: TextScaler.noScaling,
              style: theme.labelMedium?.copyWith(color: palette.badgeInk),
            ),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.name,
                style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (person.role.isNotEmpty) Text(person.role, style: muted),
              for (final column in [1, 2, 3])
                if (!widget.columns.contains(column))
                  Text(
                    // Today's value says what it counts.
                    column == 2
                        ? values[column]
                        : '${widget.names[column]}: ${values[column]}',
                    style: muted,
                  ),
            ],
          ),
        ),
      ],
    );
    Widget cell(int column, Widget child) => Expanded(
      flex: PeopleTable._flex[column],
      child: Semantics(role: SemanticsRole.cell, container: true, child: child),
    );
    return Semantics(
      role: SemanticsRole.row,
      container: true,
      explicitChildNodes: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        // The whole row answers the pointer; the name is its button.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.onTap,
          child: Material(
            color: selected
                ? palette.selectedBadge.withValues(alpha: .6)
                : _hovered
                ? palette.surfaceMuted
                : Colors.transparent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: Row(
                children: [
                  // Marks the selection by more than the row's color.
                  Container(
                    width: 3,
                    height: 40,
                    color: selected ? palette.primary : Colors.transparent,
                  ),
                  for (final column in widget.columns)
                    cell(
                      column,
                      column == 0
                          ? MergeSemantics(
                              child: Semantics(
                                button: true,
                                selected: widget.selected,
                                child: InkWell(
                                  onTap: widget.onTap,
                                  focusColor: palette.primary.withValues(
                                    alpha: .16,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 64,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 8,
                                      ),
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        heightFactor: 1,
                                        child: identity,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                values[column],
                                style: theme.bodyMedium?.copyWith(
                                  color: palette.mutedInk,
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
