import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';
import 'package:app/ui/people/views/person_detail_content.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';

class PersonDetailSheet extends ConsumerStatefulWidget {
  const PersonDetailSheet({
    super.key,
    required this.model,
    required this.directory,
    required this.person,
  });
  final PersonDetailViewModel model;
  final PeopleViewModel directory;
  final Person person;
  static Future<void> show(
    BuildContext context,
    PersonDetailViewModel model,
    PeopleViewModel directory,
    Person person,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 700),
    builder: (_) =>
        PersonDetailSheet(model: model, directory: directory, person: person),
  );
  @override
  ConsumerState<PersonDetailSheet> createState() => _PersonDetailSheetState();
}

class _PersonDetailSheetState extends ConsumerState<PersonDetailSheet> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.model.load());
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.watch(taskActionsViewModelProvider);
    return ListenableBuilder(
      listenable: widget.directory,
      builder: (context, _) {
        final l = PeopleLocalizations.of(context),
            person =
                widget.directory.state.snapshot?.people
                    .where((p) => p.id == widget.person.id)
                    .firstOrNull ??
                widget.person;
        return SizedBox(
          height: MediaQuery.sizeOf(context).height * .9,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        person.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: l.text('close'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PersonDetailContent(
                  model: widget.model,
                  directory: widget.directory,
                  person: widget.person,
                  frame: (children) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: children,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: TaskUndoBanner(model: actions),
              ),
            ],
          ),
        );
      },
    );
  }
}
