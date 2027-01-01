import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/named_values.dart';
import 'package:app/ui/core/widgets/segmented_toggle.dart';
import 'package:app/ui/focus/views/open_focus.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';
import 'package:app/ui/people/views/person_editor_sheet.dart';
import 'package:app/ui/people/widgets/people_table.dart';
import 'package:app/ui/people/widgets/person_initials.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tasks/widgets/task_card.dart';
import 'package:app/ui/tasks/widgets/task_facts.dart';
import 'package:app/ui/tasks/widgets/task_menu.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

/// A person and their shared activities, in the compact sheet or in the wide
/// pane. The owner of [model] starts its first load; saved changes reload it
/// here.
class PersonDetailContent extends ConsumerWidget {
  const PersonDetailContent({
    super.key,
    required this.model,
    required this.directory,
    required this.person,
    this.pane = false,
    required this.frame,
  });
  final PersonDetailViewModel model;
  final PeopleViewModel directory;
  final Person person;
  final bool pane;

  /// Lays the parts out, as items of the sheet's list or a column of the pane.
  final Widget Function(List<Widget> children) frame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      taskChangesProvider,
      (_, v) => v.whenData((_) => unawaited(model.load())),
    );
    ref.listen(
      peopleChangesProvider,
      (_, v) => v.whenData((_) => unawaited(model.load())),
    );
    final actions = ref.watch(taskActionsViewModelProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([model, directory]),
      builder: (context, _) {
        final l = PeopleLocalizations.of(context);
        final s = model.state, page = s.activities;
        final saved =
            directory.state.snapshot?.people
                .where((p) => p.id == person.id)
                .firstOrNull ??
            person;
        final heading = Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontSize: 18);
        return frame([
          if (pane) ...[
            ..._identity(context, ref, saved),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l.text('history'),
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(color: ActivityPalette.of(context).primary),
                  ),
                ),
                if (page != null && page.total > 0)
                  Text(
                    l.range(page.page, page.total),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: ActivityPalette.of(context).subtleText,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              container: true,
              explicitChildNodes: true,
              label: l.text('order'),
              child: SegmentedToggle(
                name: 'person-order',
                values: const [false, true],
                selected: s.ascending,
                label: (ascending) => l.text(ascending ? 'oldest' : 'newest'),
                expanded: true,
                onChanged: (ascending) => model.load(ascending: ascending),
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => editPerson(context, ref, saved),
                icon: const Icon(Icons.edit_outlined),
                label: Text(l.text('edit')),
              ),
            ),
            Text(l.text('history'), style: heading),
            const SizedBox(height: 12),
            _orderChips(context),
            const SizedBox(height: 16),
          ],
          LoadingRegion(
            loading: s.loading && page == null,
            label: l.text('loadingHistory'),
            placeholder: const LoadingRows(),
            child: const SizedBox.shrink(),
          ),
          if (s.failure != null) ...[
            Text(l.text('unavailable')),
            TextButton(onPressed: model.load, child: Text(l.text('retry'))),
          ] else if (page != null) ...[
            LoadingRegion(
              loading: s.loading,
              label: l.text('loadingHistory'),
              placeholder: const QuietThread(),
              child: const SizedBox.shrink(),
            ),
            // The pane says the range beside its heading.
            if (!pane || page.total == 0) Text(l.range(page.page, page.total)),
            for (final entry in page.entries)
              if (pane)
                _row(context, ref, actions, entry)
              else
                ..._card(context, ref, actions, entry),
            if (!pane || page.pages > 1) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: page.page > 0
                        ? () => model.load(page: page.page - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                    label: Text(l.text('previous')),
                  ),
                  TextButton.icon(
                    onPressed: page.page + 1 < page.pages
                        ? () => model.load(page: page.page + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                    label: Text(l.text('next')),
                  ),
                ],
              ),
            ],
          ],
        ]);
      },
    );
  }

  List<Widget> _identity(BuildContext context, WidgetRef ref, Person saved) {
    final l = PeopleLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final stats = directory.state.snapshot?.stats[saved.id];
    return [
      Row(
        spacing: 16,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 28,
              backgroundColor: palette.selectedBadge,
              child: Text(
                personInitials(saved.name),
                textScaler: TextScaler.noScaling,
                style: theme.headlineSmall?.copyWith(color: palette.badgeInk),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    saved.name,
                    style: theme.headlineMedium?.copyWith(
                      color: palette.primary,
                    ),
                  ),
                ),
                if (saved.role.isNotEmpty)
                  Text(
                    saved.role,
                    style: theme.bodyMedium?.copyWith(
                      color: palette.subtleText,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l.text('edit'),
            onPressed: () => editPerson(context, ref, saved),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
        ],
      ),
      const SizedBox(height: 24),
      NamedValues(
        nameWidth: 112,
        values: [
          (l.text('categoriesColumn'), personCategories(l, saved)),
          (l.text('todayColumn'), l.todayShared(stats?.active ?? 0)),
        ],
      ),
    ];
  }

  Widget _orderChips(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final s = model.state;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (ascending, label) in [(false, 'newest'), (true, 'oldest')])
          ChoiceChip(
            label: Text(l.text(label)),
            selected: s.ascending == ascending,
            selectedColor: palette.primary,
            backgroundColor: palette.surfaceMuted,
            checkmarkColor: palette.onPrimary,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            labelStyle: TextStyle(
              color: s.ascending == ascending
                  ? palette.onPrimary
                  : palette.primary,
            ),
            onSelected: s.loading
                ? null
                : (_) => model.load(ascending: ascending),
          ),
      ],
    );
  }

  void _edit(BuildContext context, TaskAggregate entry) => openTaskEditor(
    context,
    TaskEditorRequest(
      date: entry.occurrence.effectiveDate,
      taskId: entry.task.id,
      occurrenceId: entry.occurrence.id,
    ),
  );

  void _open(BuildContext context, WidgetRef ref, TaskAggregate entry) =>
      openTaskTracking(
        context,
        ref,
        entry.task.id.value,
        aggregate: entry,
        onEdit: (context) => _edit(context, entry),
      );

  List<Widget> _card(
    BuildContext context,
    WidgetRef ref,
    TaskActionsViewModel actions,
    TaskAggregate entry,
  ) => [
    const SizedBox(height: 16),
    Text(
      PeopleLocalizations.of(context)
          .date(context, entry.occurrence.effectiveDate.toString()),
    ),
    const SizedBox(height: 4),
    TaskCard(
      aggregate: entry,
      onOpen: () => _open(context, ref, entry),
      actions: actions,
      onEdit: () => _edit(context, entry),
    ),
  ];

  /// The pane's pointer row: title, date and state, with the actions behind a
  /// menu.
  Widget _row(
    BuildContext context,
    WidgetRef ref,
    TaskActionsViewModel actions,
    TaskAggregate entry,
  ) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final occurrence = entry.occurrence;
    final date = occurrence.effectiveDate;
    final window = occurrence.timeWindow;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: () => _open(context, ref, entry),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.task.title.value,
                          style: theme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            MaterialLocalizations.of(context).formatShortDate(
                              DateTime(date.year, date.month, date.day),
                            ),
                            if (window != null)
                              taskTimeOfDay(context, window.startMinute),
                            if (occurrence.completed)
                              TaskLocalizations.of(context).text('completed'),
                          ].join(' · '),
                          style: theme.bodySmall?.copyWith(
                            color: palette.subtleText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: actions,
            builder: (context, _) => TaskMenu(
              aggregate: entry,
              actions: actions,
              onFocus: () => openFocus(context, aggregate: entry),
              onEdit: () => _edit(context, entry),
            ),
          ),
        ],
      ),
    );
  }
}
