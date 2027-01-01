import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/field_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/widgets/tracking_fields_form.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

List<(String, List<TaskType>)> typeSections(
  TrackingStrings l,
  List<TaskType> types,
) => [
  (
    l.tr('Custom', 'Personalizados'),
    types.where((t) => !t.hidden && !t.builtin).toList(),
  ),
  (
    l.tr('Built-in', 'Padrão'),
    types.where((t) => !t.hidden && t.builtin).toList(),
  ),
  (l.tr('Hidden', 'Ocultos'), types.where((t) => t.hidden).toList()),
];

class TypeManagerView extends StatelessWidget {
  const TypeManagerView({super.key, required this.model});
  final TrackingViewModel model;
  Future<void> edit(BuildContext context, TaskType? type) async {
    await showTypeEditor(context, model, type);
    await model.loadTypes();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TrackingStrings.of(context);
      return TrackingSurface(
        title: l.text('types'),
        busy: model.busy,
        onClose: () => Navigator.pop(context),
        footer: FilledButton.icon(
          onPressed: model.busy ? null : () => edit(context, null),
          icon: const Icon(Icons.add),
          label: Text(l.text('newType')),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoadingRegion(
              loading: model.busy,
              label: Localizations.localeOf(context).languageCode == 'pt'
                  ? 'Carregando…'
                  : 'Loading…',
              placeholder: const QuietThread(),
              child: const SizedBox.shrink(),
            ),
            if (model.failure != null) ...[
              Text(l.error(model.failure)),
              TextButton(
                onPressed: model.loadTypes,
                child: Text(l.text('reload')),
              ),
            ],
            for (final section in typeSections(l, model.types))
              if (section.$2.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 12),
                  child: Semantics(
                    header: true,
                    child: Text(
                      '${section.$1} (${section.$2.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: ActivityPalette.of(context).surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: ActivityPalette.of(context).border),
                  ),
                  child: Column(
                    children: [
                      for (final type in section.$2) ...[
                        if (type != section.$2.first)
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        _typeRow(context, type),
                      ],
                    ],
                  ),
                ),
              ],
          ],
        ),
      );
    },
  );
  Widget _typeRow(BuildContext context, TaskType type) {
    final l = TrackingStrings.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: type.hidden
                      ? ActivityPalette.of(context).surfaceMuted
                      : ActivityPalette.of(context).primaryContainer,
                ),
                child: Icon(
                  trackingIcon(type.icon),
                  color: type.hidden
                      ? ActivityPalette.of(context).mutedInk
                      : ActivityPalette.of(context).onContainerAction,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.type(type),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (type.group != null) l.group(type.group),
                        '${l.text('fields')} · ${type.fields.length}',
                      ].join('  /  '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: ActivityPalette.of(context).mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!type.builtin || type.id != generalTaskType().id) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                if (!type.builtin)
                  TextButton.icon(
                    onPressed: model.busy ? null : () => edit(context, type),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(l.text('edit')),
                  ),
                if (type.id != generalTaskType().id)
                  TextButton.icon(
                    onPressed: model.busy ? null : () => model.visibility(type),
                    icon: Icon(
                      type.hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    label: Text(l.text(type.hidden ? 'restore' : 'hide')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the form of [type], or of a new one, saved through [owner]. Returns
/// the id of the saved type, or null when canceled.
Future<String?> showTypeEditor(
  BuildContext context,
  TrackingViewModel owner, [
  TaskType? type,
]) async {
  final editor = TypeEditorModel(newId: owner.newId, original: type);
  try {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TypeEditor(model: editor, owner: owner),
    );
    return saved == true ? editor.id : null;
  } finally {
    editor.dispose();
  }
}

class _TypeEditor extends StatelessWidget {
  const _TypeEditor({required this.model, required this.owner});
  final TypeEditorModel model;
  final TrackingViewModel owner;
  Future<void> close(BuildContext context) async {
    if (await confirmTrackingDiscard(context, model.dirty) && context.mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TrackingStrings.of(context);
      return TrackingSurface(
        title: l.text(model.original == null ? 'newType' : 'editType'),
        busy: model.busy,
        dirty: model.dirty,
        onClose: () => close(context),
        footer: FilledButton(
          onPressed: model.busy
              ? null
              : () async {
                  if (await model.save(owner.saveType) && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
          child: Text(l.text('save')),
        ),
        child: TypeEditorForm(model: model),
      );
    },
  );
}

/// The draft of one custom type: its name, group, icon and fields. With [pane],
/// it is laid out as the details pane of the task types page.
class TypeEditorForm extends StatelessWidget {
  const TypeEditorForm({super.key, required this.model, this.pane = false});
  final TypeEditorModel model;
  final bool pane;

  Future<void> field(BuildContext context, int? index) async {
    final editor = FieldEditorModel(
      newId: model.newId,
      original: index == null ? null : model.fields[index],
    );
    TrackingField? result;
    try {
      result = await showDialog<TrackingField>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _FieldEditor(model: editor),
      );
    } finally {
      editor.dispose();
    }
    if (result != null) model.setField(result, index);
  }

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final name = TextFormField(
      initialValue: model.name,
      decoration: InputDecoration(
        labelText: l.text('name'),
        errorText: model.failure != null && model.name.trim().isEmpty
            ? l.error('required')
            : null,
      ),
      onChanged: (v) => model.change(name: v),
    );
    final group = TextFormField(
      initialValue: model.group,
      decoration: InputDecoration(labelText: l.text('group')),
      onChanged: (v) => model.change(group: v),
    );
    final icon = DropdownButtonFormField<String>(
      initialValue: model.icon,
      isExpanded: true,
      decoration: InputDecoration(labelText: l.text('icon')),
      items: [
        for (final icon in trackingIcons)
          DropdownMenuItem(
            value: icon,
            child: pane
                ? Row(
                    spacing: 8,
                    children: [
                      Icon(trackingIcon(icon), size: 20),
                      Flexible(
                        child: Text(
                          l.text(icon),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  )
                : Icon(trackingIcon(icon), semanticLabel: l.text(icon)),
          ),
      ],
      onChanged: (v) => model.change(icon: v),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        name,
        const SizedBox(height: 16),
        if (pane)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: group),
              Expanded(child: icon),
            ],
          )
        else ...[
          group,
          const SizedBox(height: 16),
          icon,
        ],
        const SizedBox(height: 24),
        if (pane)
          Semantics(
            header: true,
            child: Text(l.text('fields'), style: theme.titleSmall),
          )
        else
          Text(l.text('fields'), style: theme.titleLarge),
        if (pane && model.fields.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.text('noFieldsYet')),
          ),
        for (final (i, f) in model.fields.indexed)
          if (pane)
            TypeFieldRow(
              label: f.label,
              meta: typeFieldMeta(l, f),
              actions: _fieldActions(context, l, i),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(f.label),
                    Text('${l.text(f.scope.name)} · ${l.text(f.kind.name)}'),
                    Wrap(children: _fieldActions(context, l, i)),
                  ],
                ),
              ),
            ),
        Align(
          alignment: pane ? AlignmentDirectional.centerStart : Alignment.center,
          child: TextButton.icon(
            onPressed: () => field(context, null),
            icon: const Icon(Icons.add),
            label: Text(l.text('addField')),
          ),
        ),
        if (model.failure != null)
          Text(
            l.error(model.failure),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  List<Widget> _fieldActions(BuildContext context, TrackingStrings l, int i) =>
      [
        IconButton(
          tooltip: l.text('edit'),
          onPressed: () => field(context, i),
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: l.text('moveUp'),
          onPressed: i == 0 ? null : () => model.move(i, i - 1),
          icon: const Icon(Icons.arrow_upward),
        ),
        IconButton(
          tooltip: l.text('moveDown'),
          onPressed: i == model.fields.length - 1
              ? null
              : () => model.move(i, i + 1),
          icon: const Icon(Icons.arrow_downward),
        ),
        IconButton(
          tooltip: l.text('remove'),
          onPressed: () => model.remove(i),
          icon: const Icon(Icons.delete_outline),
        ),
      ];
}

/// Where a field shows, what it holds and whether it is required.
String typeFieldMeta(TrackingStrings l, TrackingField field) => [
  l.text(field.scope.name),
  l.kind(field.kind),
  if (field.required) l.text('required').toLowerCase(),
].join(', ');

/// One field of a type in the details pane.
class TypeFieldRow extends StatelessWidget {
  const TypeFieldRow({
    super.key,
    required this.label,
    required this.meta,
    this.actions = const [],
  });
  final String label, meta;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(meta, style: theme.bodySmall?.copyWith(color: palette.subtleText)),
      ],
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The actions move under the text when they leave it no room.
          if (constraints.maxWidth - 48 * actions.length < 150 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                Wrap(children: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              ...actions,
            ],
          );
        },
      ),
    );
  }
}

class _FieldEditor extends StatelessWidget {
  const _FieldEditor({required this.model});
  final FieldEditorModel model;

  /// Marks an empty value after an attempt to save.
  String? _missing(TrackingStrings l, String value) =>
      model.failure != null && value.trim().isEmpty
      ? l.error('required')
      : null;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TrackingStrings.of(context);
      return TrackingSurface(
        title: l.text(
          isWideWindow(context) && model.original == null
              ? 'addField'
              : 'fields',
        ),
        dirty: true,
        maxWidth: 520,
        onClose: () async {
          if (await confirmTrackingDiscard(context, true) && context.mounted) {
            Navigator.pop(context);
          }
        },
        footer: FilledButton(
          onPressed: () {
            final f = model.build();
            if (f != null) Navigator.pop(context, f);
          },
          child: Text(l.text('save')),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              initialValue: model.label,
              decoration: InputDecoration(
                labelText: l.text('label'),
                errorText: _missing(l, model.label),
              ),
              onChanged: (v) => model.change(label: v),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<FieldKind>(
              initialValue: model.kind,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.text('kind')),
              items: [
                for (final kind in FieldKind.values)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(
                      kind == FieldKind.date
                          ? l.tr('Date', 'Data')
                          : l.text(kind.name),
                    ),
                  ),
              ],
              onChanged: (v) => model.change(kind: v),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<FieldScope>(
              initialValue: model.scope,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.text('scope')),
              items: [
                for (final scope in FieldScope.values)
                  DropdownMenuItem(
                    value: scope,
                    child: Text(l.text(scope.name)),
                  ),
              ],
              onChanged: (v) => model.change(scope: v),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.text('required')),
              value: model.required,
              onChanged: (v) => model.change(required: v),
            ),
            if (model.kind == FieldKind.choice)
              TextFormField(
                initialValue: model.choices,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: l.text('choices'),
                  errorText: _missing(l, model.choices),
                ),
                onChanged: (v) => model.change(choices: v),
              ),
            if (model.kind == FieldKind.number ||
                model.kind == FieldKind.duration) ...[
              TextFormField(
                initialValue: model.unit,
                decoration: InputDecoration(
                  labelText: l.text('unit'),
                  helperText: model.kind == FieldKind.duration
                      ? l.tr('Seconds when empty', 'Segundos, se vazio')
                      : null,
                ),
                onChanged: (v) => model.change(unit: v),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<MetricSummary>(
                initialValue: model.summary,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.text('summary')),
                items: [
                  for (final s in MetricSummary.values)
                    DropdownMenuItem(value: s, child: Text(l.text(s.name))),
                ],
                onChanged: (v) => model.change(summary: v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: model.target,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: l.text('target')),
                onChanged: (v) => model.change(target: v),
              ),
            ],
            if (model.structured) ...[
              const SizedBox(height: 16),
              Text(
                l.tr(
                  'Starting entries for new sessions',
                  'Itens iniciais para novas atividades',
                ),
              ),
              TrackingFieldsForm(
                key: ValueKey(model.kind),
                model: model.templateModel,
              ),
            ],
            if (model.failure != null)
              Text(
                l.error(model.failure),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      );
    },
  );
}
