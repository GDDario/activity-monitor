import '../../core/widgets/loaders.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:material_ui/material_ui.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/domain/use_cases/build_people_directory.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';

class TaskCompanionSelector extends StatefulWidget {
  const TaskCompanionSelector({super.key, required this.model, this.create});
  final Future<Person?> Function()? create;
  final TaskEditorViewModel model;
  @override
  State<TaskCompanionSelector> createState() => _TaskCompanionSelectorState();
}

class _TaskCompanionSelectorState extends State<TaskCompanionSelector> {
  String query = '';
  bool creating = false;
  Future<void> createPerson() async {
    setState(() => creating = true);
    try {
      final person = await widget.create!();
      if (!mounted || person == null) return;
      setState(() => query = '');
      await widget.model.includePerson(person);
    } finally {
      if (mounted) setState(() => creating = false);
    }
  }

  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final model = widget.model,
        l = PeopleLocalizations.of(context),
        selected = model.state.draft.participants ?? <TaskParticipant>[];
    if (model.loadPeople == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              expanded = !expanded;
              query = '';
            }),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Icon(
                    Icons.group_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l.text('companions'),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          selected.isEmpty
                              ? l.text('justYou')
                              : '${l.text('with')} ${selected.map((p) => p.name).join(', ')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(expanded ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
        if (!expanded)
          const SizedBox.shrink()
        else ...[
          const SizedBox(height: 8),
          Text(
            l.text('taskWide'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (widget.create != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.person_add_outlined),
                label: Text(l.text('create')),
                onPressed: creating || model.peopleLoading || !model.canEdit
                    ? null
                    : createPerson,
              ),
            ),
          LoadingRegion(
            loading: model.peopleLoading,
            label: l.text('loadingPeople'),
            placeholder: const LoadingRows(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.peopleFailure != null) ...[
                  Text(l.text('unavailable')),
                  TextButton(
                    onPressed: model.refreshPeople,
                    child: Text(l.text('reload')),
                  ),
                  if (selected.isNotEmpty)
                    Text(
                      '${l.text('selected')}: ${selected.map((p) => p.name).join(', ')}',
                    ),
                ] else if (model.people.isEmpty)
                  Text(l.text('noPeople'))
                else ...[
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      labelText: l.text('selectPeople'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in model.people.where(
                        (p) =>
                            peopleSearchKey(p.name)
                                .contains(peopleSearchKey(query)),
                      ))
                        FilterChip(
                          key: ValueKey('companion-${p.id}'),
                          label: Text(p.name),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          labelStyle: TextStyle(
                            color: selected.any((s) => s.id == p.id)
                                ? ActivityPalette.of(context).onPrimary
                                : Theme.of(context).colorScheme.primary,
                          ),
                          selectedColor: Theme.of(context).colorScheme.primary,
                          checkmarkColor: ActivityPalette.of(context).onPrimary,
                          selected: selected.any((s) => s.id == p.id),
                          onSelected: !model.canEdit
                              ? null
                              : (on) {
                                  final next = selected
                                      .where((s) => s.id != p.id)
                                      .toList();
                                  if (on) {
                                    next.add(TaskParticipant(p.id, p.name));
                                  }
                                  model.change(
                                    model.state.draft.copyWith(
                                      participants: next,
                                    ),
                                  );
                                },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
