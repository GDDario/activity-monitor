import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/app/dependencies/people_dependencies.dart';
import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/domain/models/person.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/people/people_localizations.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';

/// Returns the person the editor saved.
Future<Person?> editPerson(
  BuildContext context,
  WidgetRef ref,
  Person? person,
) async {
  PersonEditorViewModel? model;
  try {
    model = await ref.read(personEditorFactoryProvider)(person);
    if (context.mounted) await PersonEditorSheet.show(context, model);
    return model.savedPerson;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(PeopleLocalizations.of(context).text('unavailable')),
        ),
      );
    }
    return null;
  } finally {
    model?.dispose();
  }
}

class PersonEditorSheet extends StatelessWidget {
  const PersonEditorSheet({super.key, required this.model});
  final PersonEditorViewModel model;
  static Future<void> show(BuildContext context, PersonEditorViewModel model) {
    if (isWideWindow(context)) {
      return showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => Dialog(
          backgroundColor: ActivityPalette.of(context).surface,
          clipBehavior: Clip.antiAlias,
          insetPadding: editorDialogInset,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Theme(
              data: wideDialogTheme(Theme.of(context)),
              child: PersonEditorSheet(model: model),
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => PersonEditorSheet(model: model),
    );
  }

  Future<void> _close(BuildContext context) async {
    if (model.state.saving) return;
    final l = PeopleLocalizations.of(context);
    final discard =
        !model.state.dirty ||
        await confirm(
          context,
          title: l.text('discard'),
          body: l.text('discardBody'),
          cancel: l.text('keep'),
          action: l.text('discardAction'),
          filled: false,
        );
    if (context.mounted && discard) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = PeopleLocalizations.of(context), s = model.state;
      // A dialog on wide windows, a bottom sheet otherwise; decided on opening.
      final dialog = context.findAncestorWidgetOfExactType<Dialog>() != null;
      final header = Row(
        children: [
          const Icon(Icons.person_add_alt_outlined),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l.text(s.draft.expectedRevision == null ? 'create' : 'edit'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          IconButton(
            tooltip: l.text('close'),
            onPressed: s.saving ? null : () => _close(context),
            icon: const Icon(Icons.close),
          ),
        ],
      );
      final fields = <Widget>[
        TextFormField(
          key: const ValueKey('person-name'),
          initialValue: s.draft.name,
          enabled: !s.saving,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            filled: true,
            fillColor: ActivityPalette.of(context).inputSurface,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: ActivityPalette.of(context).outline,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: ActivityPalette.of(context).outline,
              ),
            ),
            labelText: l.text('name'),
            errorText: s.showErrors && s.draft.errors.containsKey('name')
                ? l.text('invalid')
                : null,
          ),
          onChanged: (v) => model.change(name: v),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const ValueKey('person-role'),
          initialValue: s.draft.role,
          enabled: !s.saving,
          decoration: InputDecoration(
            filled: true,
            fillColor: ActivityPalette.of(context).inputSurface,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: ActivityPalette.of(context).outline,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: ActivityPalette.of(context).outline,
              ),
            ),
            labelText: l.text('role'),
            errorText: s.showErrors && s.draft.errors.containsKey('role')
                ? l.text('invalid')
                : null,
          ),
          onChanged: (v) => model.change(role: v),
        ),
        const SizedBox(height: 24),
        Text(
          l.text('categories'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in PersonCategory.values)
              FilterChip(
                label: Text(l.text(c.name)),
                selected: s.draft.categories.contains(c),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                backgroundColor: ActivityPalette.of(context).inputSurface,
                selectedColor: ActivityPalette.of(context).primary,
                checkmarkColor: ActivityPalette.of(context).onPrimary,
                labelStyle: TextStyle(
                  color: s.draft.categories.contains(c)
                      ? ActivityPalette.of(context).onPrimary
                      : ActivityPalette.of(context).primary,
                ),
                onSelected: s.saving
                    ? null
                    : (selected) {
                        final categories = {...s.draft.categories};
                        selected ? categories.add(c) : categories.remove(c);
                        model.change(categories: categories);
                      },
              ),
          ],
        ),
        if (s.failure != null) ...[
          const SizedBox(height: 16),
          Text(
            l.text(
              s.failure == PeopleFailure.staleRevision
                  ? 'stale'
                  : 'unavailable',
            ),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ];
      final save = FilledButton(
        onPressed: s.saving
            ? null
            : () async {
                if (await model.save() && context.mounted) {
                  Navigator.pop(context);
                }
              },
        child: BusyLabel(
          busy: s.saving,
          label: l.text('save'),
          busyLabel: l.text('saving'),
        ),
      );
      return PopScope(
        canPop: !s.saving && !s.dirty,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _close(context);
        },
        child: dialog
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 20, 16, 4),
                    child: header,
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: fields,
                      ),
                    ),
                  ),
                  EditorDialogActions(
                    cancelLabel: l.text('cancel'),
                    onCancel: s.saving ? null : () => _close(context),
                    action: save,
                  ),
                ],
              )
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .92,
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    24 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 24),
                      ...fields,
                      const SizedBox(height: 24),
                      save,
                      TextButton(
                        onPressed: s.saving ? null : () => _close(context),
                        child: Text(l.text('cancel')),
                      ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}
