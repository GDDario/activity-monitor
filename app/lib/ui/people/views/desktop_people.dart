import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/people_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/core/widgets/summary_fact.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';
import 'package:app/ui/people/views/people_view.dart';
import 'package:app/ui/people/views/person_detail_content.dart';
import 'package:app/ui/people/widgets/people_overview.dart';
import 'package:app/ui/people/widgets/people_table.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';

/// People on wide windows: the table with the selected person beside it
/// (REQ-DSK-013).
class DesktopPeople extends ConsumerWidget {
  const DesktopPeople({
    super.key,
    required this.model,
    required this.people,
    required this.selected,
    required this.search,
    required this.onSelect,
    required this.onClear,
  });
  final PeopleViewModel model;
  final List<Person> people;
  final Person? selected;
  final TextEditingController search;
  final ValueChanged<Person> onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(taskActionsViewModelProvider);
    final person = selected;
    return SplitView(
      widths: SplitWidths.standard,
      list: (context, hasRoom) => UndoBarOverlay(
        actions: actions,
        child: SingleChildScrollView(
          key: const PageStorageKey('people-table'),
          primary: false,
          padding: EdgeInsets.fromLTRB(
            32,
            24,
            32,
            UndoBarOverlay.inset(context),
          ),
          child: _directory(context, ref, hasRoom),
        ),
      ),
      details: person == null
          ? null
          : _PersonPane(
              key: ValueKey(person.id),
              directory: model,
              person: person,
            ),
    );
  }

  Widget _directory(BuildContext context, WidgetRef ref, bool hasRoom) {
    final l = PeopleLocalizations.of(context);
    final s = model.state, snapshot = s.snapshot;
    const gap = SizedBox(height: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.failure != null) ...[
          Text(l.text('unavailable')),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: model.load,
              icon: const Icon(Icons.refresh),
              label: Text(l.text('retry')),
            ),
          ),
        ] else if (snapshot == null)
          LoadingRegion(
            loading: true,
            label: l.text('loadingPeople'),
            placeholder: const LoadingRows(),
            child: const SizedBox.shrink(),
          )
        else ...[
          _Facts(snapshot: snapshot),
          gap,
          _SearchAndFilters(model: model, search: search),
          gap,
          if (people.isEmpty) ...[
            Text(l.text(snapshot.people.isEmpty ? 'empty' : 'noResults')),
            if (snapshot.people.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: onClear,
                  child: Text(l.text('reset')),
                ),
              ),
          ] else
            PeopleTable(
              people: people,
              stats: snapshot.stats,
              year: model.today.year,
              selected: selected?.id,
              selectable: hasRoom,
              onTap: (person) {
                onSelect(person);
                if (!hasRoom) openPerson(context, ref, model, person);
              },
            ),
        ],
      ],
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.snapshot});
  final PeopleSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget fact(String name, String value) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
          child: MergeSemantics(
            child: SummaryFact(name: name, value: value),
          ),
        );
        return Wrap(
          spacing: 40,
          runSpacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            fact(l.text('collaborators'), l.people(snapshot.people.length)),
            fact(l.text('activeShared'), '${snapshot.activeShared}'),
            fact(
              l.text('dynamicFact'),
              snapshot.total == 0
                  ? l.text('noToday')
                  : l.split(snapshot.soloPercent, snapshot.sharedPercent),
            ),
            SizedBox(width: 200, child: WorkDynamicBar(snapshot: snapshot)),
          ],
        );
      },
    );
  }
}

class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({required this.model, required this.search});
  final PeopleViewModel model;
  final TextEditingController search;

  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final state = model.state;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: palette.outline),
    );
    final field = TextField(
      key: const ValueKey('people-search'),
      controller: search,
      onChanged: model.setQuery,
      style: theme.bodyMedium,
      decoration: InputDecoration(
        hintText: l.text('search'),
        hintStyle: theme.bodyMedium?.copyWith(color: palette.subtleText),
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: state.query.isEmpty
            ? null
            : IconButton(
                tooltip: l.text('reset'),
                onPressed: () {
                  search.clear();
                  model.setQuery('');
                },
                icon: const Icon(Icons.clear, size: 20),
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        filled: true,
        fillColor: palette.surface,
        enabledBorder: border,
        border: border,
      ),
    );
    final filters = Semantics(
      container: true,
      explicitChildNodes: true,
      label: l.text('filterPeople'),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final key in [
            'all',
            'frequent',
            'work',
            'household',
            'creative',
            'family',
          ])
            Semantics(
              selected: state.filter == key,
              child: TextButton(
                key: ValueKey('people-filter-$key'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const StadiumBorder(),
                  textStyle: theme.labelLarge,
                  backgroundColor: state.filter == key ? palette.primary : null,
                  foregroundColor: state.filter == key
                      ? palette.onPrimary
                      : palette.mutedInk,
                ),
                onPressed: () => model.setFilter(key),
                child: Text(l.text(key)),
              ),
            ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth >= 960 * scale) {
          return Row(
            spacing: 16,
            children: [
              Expanded(child: field),
              filters,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [field, filters],
        );
      },
    );
  }
}

/// Owns the detail ViewModel of one selection.
class _PersonPane extends ConsumerStatefulWidget {
  const _PersonPane({super.key, required this.directory, required this.person});
  final PeopleViewModel directory;
  final Person person;

  @override
  ConsumerState<_PersonPane> createState() => _PersonPaneState();
}

class _PersonPaneState extends ConsumerState<_PersonPane> {
  PersonDetailViewModel? _model;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_create());
  }

  Future<void> _create() async {
    try {
      final model = await ref.read(personDetailFactoryProvider)(
        widget.person.id,
      );
      if (!mounted) return model.dispose();
      setState(() => _model = model);
      unawaited(model.load());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _model?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = PeopleLocalizations.of(context);
    final model = _model;
    return Semantics(
      key: const ValueKey('person-pane'),
      container: true,
      explicitChildNodes: true,
      label: l.text('details'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
        child: model != null
            ? PersonDetailContent(
                model: model,
                directory: widget.directory,
                person: widget.person,
                pane: true,
                frame: (children) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )
            : _failed
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.text('unavailable')),
                  TextButton(
                    onPressed: () {
                      setState(() => _failed = false);
                      unawaited(_create());
                    },
                    child: Text(l.text('retry')),
                  ),
                ],
              )
            : LoadingRegion(
                loading: true,
                label: l.text('loadingHistory'),
                placeholder: const LoadingRows(),
                child: const SizedBox.shrink(),
              ),
      ),
    );
  }
}
