import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';
import 'package:app/ui/tracking/widgets/task_type_select.dart';
import 'package:app/ui/tracking/widgets/tracking_fields_form.dart';

class TaskTrackingSetupPanel extends ConsumerWidget {
  const TaskTrackingSetupPanel({super.key, required this.model});
  final TaskEditorViewModel model;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = TrackingStrings.of(context), s = model.state.draft.tracking;
    // On wide windows the finish date sits with the type's short fields.
    final beside = isWideWindow(context) && model.trackingForm != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (model.typesFailure != null) ...[
          Text(l.text('typesUnavailable')),
          TextButton(
            onPressed: () => _loadTypes(context),
            child: Text(l.text('reload')),
          ),
        ],
        if (model.types.isNotEmpty) ...[
          TaskTypeSelect(
            key: const ValueKey('task-type'),
            types: model.types,
            current: s.type,
            enabled: model.canEdit,
            onSelected: (type) => _choose(context, type),
            onCreate: () => _create(context, ref),
          ),
          const SizedBox(height: 16),
        ],
        if (model.trackingForm case final form?)
          TrackingFieldsForm(
            key: ValueKey('${s.type.id}-${s.type.revision}'),
            model: form,
            fieldErrors: {
              for (final entry in model.state.fieldErrors.entries)
                if (entry.key.startsWith('tracking.') &&
                    (model.state.isDirty || model.state.showErrors))
                  entry.key.substring('tracking.'.length): entry.value,
            },
            sideBySide: true,
            trailing: beside ? _finishField(context, l, s) : null,
          ),
        DropdownButtonFormField<String>(
          key: ValueKey('metric-${s.type.id}-${s.mainMetric}'),
          initialValue: s.mainMetric,
          isExpanded: true,
          decoration: InputDecoration(labelText: l.text('mainMetric')),
          items: [
            DropdownMenuItem(value: null, child: Text(l.text('none'))),
            for (final f in s.type.fields.where(
              (f) =>
                  f.scope == FieldScope.log &&
                  (f.numeric ||
                      f.kind == FieldKind.episodes ||
                      f.kind == FieldKind.checklist),
            ))
              DropdownMenuItem(
                value: f.id,
                child: Text(l.field(f, builtin: s.type.builtin)),
              ),
          ],
          onChanged: model.selectMainMetric,
        ),
        if (s.mainMetric != null) ...[
          const SizedBox(height: 16),
          TextFormField(
            key: ValueKey('target-${s.type.id}'),
            initialValue: TrackingStrings.numericInput(s.target),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.text('target'),
              errorText: model.state.fieldErrors.containsKey('trackingTarget')
                  ? l.error('invalid')
                  : null,
            ),
            onChanged: model.changeTrackingTarget,
          ),
        ],
        if (!beside) ...[
          const SizedBox(height: 16),
          _finishDate(context, l, s),
        ],
        const Divider(height: 24),
      ],
    );
  }

  Future<void> _choose(BuildContext context, TaskType type) async {
    if (type.id == model.state.draft.tracking.type.id) {
      model.awaitType(null);
      return;
    }
    if (!model.state.draft.isNew) {
      final l = TrackingStrings.of(context);
      final approved = await confirm(
        context,
        title: l.tr('Change task type?', 'Alterar tipo de tarefa?'),
        body: l.tr(
          'Future entries will use the new fields. Previous logs and setup values will remain in history.',
          'Novos registros usarão os novos campos. Registros e valores anteriores permanecerão no histórico.',
        ),
        cancel: l.text('cancel'),
        action: isWideWindow(context)
            ? l.tr('Change type', 'Alterar tipo')
            : l.text('save'),
      );
      if (!approved) return;
    }
    model.selectType(type);
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final id = await openTypeCreator(context, ref);
    if (id == null) return;
    model.awaitType(id);
    // The editor may have been closed meanwhile.
    if (context.mounted) await _loadTypes(context);
  }

  /// Reads the types again, then chooses one that was waiting for them.
  Future<void> _loadTypes(BuildContext context) async {
    await model.refreshTypes();
    if (!context.mounted) return;
    final type = model.takeAwaitedType();
    if (type != null) await _choose(context, type);
  }

  String _finishLabel(BuildContext context, LocalDate date) =>
      MaterialLocalizations.of(context)
          .formatMediumDate(DateTime(date.year, date.month, date.day));

  Future<void> _pickFinish(BuildContext context, TrackingSetup s) async {
    final now = DateTime.now();
    final date = s.finishDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: date == null
          ? now
          : DateTime(date.year, date.month, date.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(9999),
    );
    if (picked != null) {
      model.change(
        model.state.draft.copyWith(
          tracking: model.state.draft.tracking.copyWith(
            finishDate: LocalDate(picked.year, picked.month, picked.day),
          ),
        ),
      );
    }
  }

  Widget _removeFinish(TrackingStrings l, TrackingSetup s) => IconButton(
    tooltip: l.text('remove'),
    onPressed: () => model.change(
      model.state.draft.copyWith(tracking: s.copyWith(clearDate: true)),
    ),
    icon: const Icon(Icons.close),
  );

  Widget _finishDate(
    BuildContext context,
    TrackingStrings l,
    TrackingSetup s,
  ) => Row(
    children: [
      Expanded(
        child: TextButton.icon(
          icon: const Icon(Icons.event_outlined),
          label: Text(
            '${l.text('finishDate')}${s.finishDate == null ? '' : ': ${_finishLabel(context, s.finishDate!)}'}',
          ),
          onPressed: () => _pickFinish(context, s),
        ),
      ),
      if (s.finishDate != null) _removeFinish(l, s),
    ],
  );

  /// The finish date as a field beside the others.
  Widget _finishField(
    BuildContext context,
    TrackingStrings l,
    TrackingSetup s,
  ) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _pickFinish(context, s),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: l.text('finishDate'),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: s.finishDate == null
              ? const Icon(Icons.event_outlined)
              : _removeFinish(l, s),
        ),
        child: Text(
          s.finishDate == null ? '—' : _finishLabel(context, s.finishDate!),
        ),
      ),
    ),
  );
}
