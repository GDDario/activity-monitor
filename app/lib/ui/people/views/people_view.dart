import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/app/dependencies/people_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';
import 'package:app/ui/people/widgets/people_overview.dart';
import 'package:app/ui/people/widgets/person_initials.dart';
import 'package:app/ui/people/views/desktop_people.dart';
import 'package:app/ui/people/views/person_editor_sheet.dart';
import 'package:app/ui/people/views/person_detail_sheet.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';

/// Opens [person]'s details over the directory.
Future<void> openPerson(
  BuildContext context,
  WidgetRef ref,
  PeopleViewModel directory,
  Person person,
) async {
  PersonDetailViewModel? detail;
  try {
    detail = await ref.read(personDetailFactoryProvider)(person.id);
    if (context.mounted) {
      await PersonDetailSheet.show(context, detail, directory, person);
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(PeopleLocalizations.of(context).text('unavailable')),
        ),
      );
    }
  } finally {
    detail?.dispose();
  }
}

class PeopleView extends ConsumerStatefulWidget {
  const PeopleView({super.key});
  @override
  ConsumerState<PeopleView> createState() => _PeopleViewState();
}

class _PeopleViewState extends ConsumerState<PeopleView> {
  /// The person last created here, for the wide table to select.
  final _created = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _created.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final id = (await editPerson(context, ref, null))?.id;
    if (mounted && id != null) _created.value = id;
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWideWindow(context);
    final l = PeopleLocalizations.of(context),
        asyncModel = ref.watch(peopleViewModelProvider);
    final model = asyncModel.value;
    return ListenableBuilder(
      listenable: Listenable.merge([model]),
      builder: (context, child) => ApplicationShell(
        destination: AppDestination.people,
        title: l.text('people'),
        phrase: l.text('directory'),
        fillsBody: true,
        primaryAction: PrimaryAction(
          label: l.text('new'),
          onPressed:
              model == null ||
                  asyncModel.isLoading ||
                  asyncModel.hasError ||
                  model.state.loading ||
                  model.state.failure != null
              ? null
              : _create,
        ),
        child: child!,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: LoadingRegion(
              loading: asyncModel.isLoading && !asyncModel.hasValue,
              label: l.text('loadingPeople'),
              placeholder: const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: LoadingRows(),
              ),
              child: asyncModel.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.text('unavailable')),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(peopleViewModelProvider),
                        child: Text(l.text('retry')),
                      ),
                    ],
                  ),
                ),
                data: (model) => _PeopleBody(
                  model: model,
                  created: _created,
                  onCreate: _create,
                ),
              ),
            ),
          ),
          // Wide windows bound it over the table instead.
          if (!wide)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: TaskUndoBanner(
                model: ref.watch(taskActionsViewModelProvider),
              ),
            ),
        ],
      ),
    );
  }
}

class _PeopleBody extends ConsumerStatefulWidget {
  const _PeopleBody({
    required this.model,
    required this.created,
    required this.onCreate,
  });
  final PeopleViewModel model;
  final ValueListenable<String?> created;
  final VoidCallback onCreate;
  @override
  ConsumerState<_PeopleBody> createState() => _PeopleBodyState();
}

class _PeopleBodyState extends ConsumerState<_PeopleBody> {
  late final TextEditingController search = TextEditingController(
    text: widget.model.state.query,
  );

  /// The wide table's selection, and the people listed when it was last made.
  String? _selected, _handled;
  List<String> _listed = const [];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void _clear() {
    search.clear();
    widget.model.setQuery('');
    widget.model.setFilter('all');
  }

  /// Keeps the selection while it is listed, else takes the person after it.
  Person? _resolve(List<Person> people) {
    final byId = {for (final person in people) person.id: person};
    final created = widget.created.value;
    final saved = widget.model.state.snapshot?.people;
    if (created != _handled && (saved?.any((p) => p.id == created) ?? false)) {
      _handled = created;
      if (byId.containsKey(created)) _selected = created;
    }
    if (!byId.containsKey(_selected)) {
      final index = _selected == null ? -1 : _listed.indexOf(_selected!);
      final after = index < 0 ? const <String>[] : _listed.sublist(index + 1);
      final before = index < 0
          ? const <String>[]
          : _listed.sublist(0, index).reversed;
      _selected =
          [...after, ...before].where(byId.containsKey).firstOrNull ??
          people.firstOrNull?.id;
    }
    _listed = [...byId.keys];
    return byId[_selected];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.model, widget.created]),
    builder: (context, _) {
      final model = widget.model,
          s = model.state,
          l = PeopleLocalizations.of(context),
          snapshot = s.snapshot,
          people = model.visible(labels: l.categories);
      if (isWideWindow(context)) {
        return DesktopPeople(
          model: model,
          people: people,
          // A failed load keeps the selection for the retry.
          selected: s.failure != null || snapshot == null
              ? null
              : _resolve(people),
          search: search,
          onSelect: (person) => setState(() => _selected = person.id),
          onClear: _clear,
        );
      }
      return ListView(
        key: const PageStorageKey('people-directory'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 176),
        children: [
          if (!isWideWindow(context)) ...[
            ScreenTitleBar(
              title: l.text('people'),
              phrase: l.text('directory'),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: s.loading || s.failure != null
                    ? null
                    : widget.onCreate,
                icon: const Icon(Icons.add),
                label: Text(l.text('new')),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const ValueKey('people-search'),
            controller: search,
            onChanged: model.setQuery,
            decoration: InputDecoration(
              hintText: l.text('search'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: s.query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l.text('reset'),
                      onPressed: () {
                        search.clear();
                        model.setQuery('');
                      },
                      icon: const Icon(Icons.clear),
                    ),
              filled: true,
              fillColor: ActivityPalette.of(context).inputSurface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: ActivityPalette.of(context).outline,
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 12),
          LoadingRegion(
            loading: s.loading && snapshot == null,
            label: l.text('loadingPeople'),
            placeholder: const LoadingRows(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.failure != null) ...[
                  Text(l.text('unavailable')),
                  TextButton.icon(
                    onPressed: model.load,
                    icon: const Icon(Icons.refresh),
                    label: Text(l.text('retry')),
                  ),
                ] else if (snapshot != null) ...[
                  LoadingRegion(
                    loading: s.loading,
                    label: l.text('loadingPeople'),
                    placeholder: const QuietThread(),
                    child: const SizedBox.shrink(),
                  ),
                  PeopleOverview(snapshot: snapshot),
                  const SizedBox(height: 24),
                  _Filters(selected: s.filter, onSelected: model.setFilter),
                  const SizedBox(height: 16),
                  if (people.isEmpty) ...[
                    Text(
                      l.text(snapshot.people.isEmpty ? 'empty' : 'noResults'),
                    ),
                    if (snapshot.people.isNotEmpty)
                      TextButton(
                        onPressed: _clear,
                        child: Text(l.text('reset')),
                      ),
                  ],
                  for (final person in people)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _PersonCard(
                        person: person,
                        stats: snapshot.stats[person.id] ?? const PersonStats(),
                        onTap: () => openPerson(context, ref, model, person),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _Filters extends StatelessWidget {
  const _Filters({required this.selected, required this.onSelected});
  final String selected;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    final chips = [
      for (final key in [
        'all',
        'frequent',
        'work',
        'household',
        'creative',
        'family',
      ])
        FilterChip(
          key: ValueKey('people-filter-$key'),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          label: Text(l.text(key)),
          selected: selected == key,
          onSelected: (_) => onSelected(key),
          selectedColor: ActivityPalette.of(context).primary,
          labelStyle: TextStyle(
            color: selected == key
                ? ActivityPalette.of(context).onPrimary
                : ActivityPalette.of(context).primary,
          ),
          checkmarkColor: ActivityPalette.of(context).onPrimary,
        ),
    ];
    if (MediaQuery.textScalerOf(context).scale(14) > 20 ||
        MediaQuery.sizeOf(context).width > 700) {
      return Wrap(spacing: 8, runSpacing: 8, children: chips);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 8, children: chips),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.stats,
    required this.onTap,
  });
  final Person person;
  final PersonStats stats;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context), t = Theme.of(context).textTheme;
    final initials = personInitials(person.name);
    return Card(
      color: ActivityPalette.of(context).surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: ActivityPalette.of(context).border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: ActivityPalette.of(context).primarySoft,
                    foregroundColor: ActivityPalette.of(context).primary,
                    child: ExcludeSemantics(child: Text(initials)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(person.name, style: t.headlineSmall),
                        if (person.role.isNotEmpty) Text(person.role),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in person.categories)
                    Chip(
                      label: Text(l.text(c.name)),
                      labelStyle: TextStyle(
                        color: ActivityPalette.of(context).primary,
                      ),
                    ),
                  Chip(
                    avatar: const Icon(Icons.task_alt, size: 18),
                    label: Text(l.active(stats.active)),
                    labelStyle: TextStyle(
                      color: ActivityPalette.of(context).primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                stats.lastDate == null
                    ? l.text('noLast')
                    : '${l.text('last')}: ${l.date(context, stats.lastDate!)} · ${stats.lastTitle}',
                style: t.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
