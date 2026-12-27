import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';
import 'package:app/ui/progress/widgets/goal_select.dart';

typedef OpenDraftIndicator = Future<Indicator?> Function(
  BuildContext context,
  IndicatorPeriod period,
  Indicator? original,
);

class PanelEditorSheet extends StatefulWidget {
  const PanelEditorSheet({
    super.key,
    required this.model,
    required this.newId,
    this.loadChoices,
    this.openIndicator,
  });

  final PanelEditorViewModel model;
  final String Function() newId;
  final Future<IndicatorChoices> Function()? loadChoices;
  final OpenDraftIndicator? openIndicator;

  @override
  State<PanelEditorSheet> createState() => _PanelEditorSheetState();
}

class _PanelEditorSheetState extends State<PanelEditorSheet> {
  late final _name = TextEditingController(text: model.name);
  final _problem = GlobalKey();
  late Future<IndicatorChoices>? _choices = widget.loadChoices?.call();
  PanelEditorViewModel get model => widget.model;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _chooseTemplate(String? key) {
    final strings = IndicatorStrings.of(context);
    final template = panelTemplates
        .where((item) => item.key == key)
        .firstOrNull;
    model.chooseTemplate(
      template,
      template == null ? strings.emptyPanel : strings.templateName(template),
      widget.newId,
    );
    if (_name.text != model.name) _name.text = model.name;
  }

  Future<void> _edit([Indicator? original]) async {
    final next = await widget.openIndicator?.call(
      context,
      model.period,
      original,
    );
    if (next != null && mounted) model.put(next);
  }

  Future<void> _save() async {
    final panel = await model.save();
    if (!mounted) return;
    if (panel != null) {
      Navigator.pop(context, panel);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_problem.currentContext case final target?) {
        Scrollable.ensureVisible(target, alignment: .4);
      }
    });
  }

  Future<void> _reload() async {
    if (await model.reload() && mounted) _name.text = model.name;
  }

  void _retryChoices() => setState(() {
    _choices = widget.loadChoices?.call();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = IndicatorStrings.of(context);
      final columns = isWideWindow(context) && editorColumnsFit(context);
      return IndicatorEditorFrame(
        maxWidth: twoColumnDialogWidth,
        columns: columns,
        title: model.creating ? strings.newPanel : strings.customizePanel,
        subtitle: model.creating ? strings.newPanelNote : null,
        isDirty: () => model.dirty,
        busy: model.busy,
        action: model.creating ? strings.createPanel : strings.savePanel,
        onSave: model.needsReload ? null : _save,
        child: FutureBuilder<IndicatorChoices>(
          future: _choices,
          builder: (context, snapshot) => _body(
            strings,
            columns,
            snapshot.data,
            unreadable:
                snapshot.connectionState == ConnectionState.done &&
                snapshot.hasError,
          ),
        ),
      );
    },
  );

  Widget _body(
    IndicatorStrings strings,
    bool columns,
    IndicatorChoices? choices, {
    required bool unreadable,
  }) {
    final details = _column([
      if (model.failure case final failure?)
        IndicatorEditorNotice(
          strings.saveFailure(failure),
          key: _problem,
          action: model.needsReload ? strings.reload : null,
          onAction: _reload,
        ),
      if (model.reloadFailure case final failure?)
        IndicatorEditorNotice(
          failure == 'notFound'
              ? strings.panelGone
              : strings.unavailable(hasValues: false),
        ),
      if (unreadable)
        IndicatorEditorNotice(
          strings.unavailable(hasValues: false),
          action: strings.retry,
          onAction: _retryChoices,
        ),
      indicatorNameField(
        key: model.failure == null ? _problem : null,
        strings: strings,
        label: strings.panelName,
        controller: _name,
        onChanged: model.setName,
        invalid: model.nameInvalid,
      ),
      if (model.creating)
        _TemplateContents(model)
      else
        IndicatorEditorField(
          label: strings.defaultPeriod,
          child: _column([
            GoalSelect<IndicatorPeriod>(
              label: strings.defaultPeriod,
              value: model.period,
              options: {
                for (final period in IndicatorPeriod.values)
                  period: strings.period(period),
              },
              onChanged: model.setPeriod,
            ),
            Text(
              strings.defaultPeriodHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ], spacing: 10),
        ),
    ]);
    final main = model.creating
        ? _TemplateChoices(selected: model.template, onChanged: _chooseTemplate)
        : _IndicatorOrder(
            model: model,
            choices: choices,
            edit: _edit,
            add: _edit,
          );
    if (columns) {
      return EditorColumns(
        rightWidth: 280,
        left: FocusTraversalGroup(child: main),
        right: FocusTraversalGroup(child: details),
      );
    }
    return _column(model.creating ? [main, details] : [details, main]);
  }
}

Widget _column(List<Widget> children, {double spacing = 16}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: spacing,
  children: children,
);

class _TemplateChoices extends StatelessWidget {
  const _TemplateChoices({required this.selected, required this.onChanged});

  final PanelTemplate? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final title = theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    final caption = theme.bodySmall?.copyWith(
      color: ActivityPalette.of(context).subtleText,
    );
    return RadioGroup<String>(
      groupValue: selected?.key ?? 'empty',
      onChanged: onChanged,
      child: _column([
        for (final template in panelTemplates)
          IndicatorChoiceCard(
            value: template.key,
            selected: selected == template,
            title: Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(strings.templateName(template), style: title),
                Text(strings.byPeriod(template.period), style: caption),
              ],
            ),
            subtitle: Text(strings.templatePurpose(template), style: caption),
          ),
        IndicatorChoiceCard(
          value: 'empty',
          selected: selected == null,
          title: Text(strings.emptyPanel, style: title),
          subtitle: Text(strings.emptyPurpose, style: caption),
        ),
      ], spacing: 10),
    );
  }
}

class _TemplateContents extends StatelessWidget {
  const _TemplateContents(this.model);

  final PanelEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    return IndicatorEditorField(
      label: strings.templateIndicators,
      child: _column([
        if (model.indicators.isEmpty)
          Text(
            strings.emptyTitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        for (final indicator in model.indicators) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(strings.templateIndicator(indicator, model.period)),
              Text(
                strings.presentation(indicator.view, short: true),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const Divider(height: 1),
        ],
      ], spacing: 8),
    );
  }
}

enum _RowAction { up, down, remove }

class _IndicatorOrder extends StatefulWidget {
  const _IndicatorOrder({
    required this.model,
    required this.choices,
    required this.edit,
    required this.add,
  });

  final PanelEditorViewModel model;
  final IndicatorChoices? choices;
  final ValueChanged<Indicator> edit;
  final VoidCallback add;

  @override
  State<_IndicatorOrder> createState() => _IndicatorOrderState();
}

class _IndicatorOrderState extends State<_IndicatorOrder> {
  final _nodes = <(String, _RowAction), FocusNode>{};
  final _addFocus = FocusNode();
  PanelEditorViewModel get model => widget.model;

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    _addFocus.dispose();
    super.dispose();
  }

  FocusNode _node(String id, _RowAction action) =>
      _nodes.putIfAbsent((id, action), FocusNode.new);

  /// Runs [action] of the row at [index]. Its button may then be gone or
  /// disabled, so a focus that was on it goes to where the keyboard continues.
  void _act(int index, _RowAction action) {
    final id = model.indicators[index].id;
    final focused = _node(id, action).hasFocus;
    switch (action) {
      case _RowAction.up:
        model.move(index, index - 1);
      case _RowAction.down:
        model.move(index, index + 1);
      case _RowAction.remove:
        model.remove(id);
    }
    if (!focused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _after(index, id, action).requestFocus();
    });
  }

  FocusNode _after(int index, String id, _RowAction action) {
    final items = model.indicators;
    if (action == _RowAction.remove) {
      return items.isEmpty
          ? _addFocus
          : _node(items[index.clamp(0, items.length - 1)].id, action);
    }
    final now = items.indexWhere((item) => item.id == id);
    if (now == 0) return _node(id, _RowAction.down);
    if (now == items.length - 1) return _node(id, _RowAction.up);
    return _node(id, action);
  }

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final choices = widget.choices;
    final items = model.indicators;
    return _column([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          IndicatorEditorLabel(strings.orderedIndicators),
          IndicatorEditorLabel(
            strings.outOf(items.length, IndicatorPanel.indicatorLimit),
          ),
        ],
      ),
      if (items.isEmpty)
        Text(strings.emptyBody)
      else
        ReorderableListView(
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          padding: EdgeInsets.zero,
          onReorderItem: model.move,
          children: [
            for (final (index, indicator) in items.indexed)
              _IndicatorRow(
                key: ValueKey(indicator.id),
                index: index,
                count: items.length,
                indicator: indicator,
                title: strings.draftTitle(indicator, model.period, choices),
                subtitle: [
                  // A source not read yet is not a missing one.
                  if (choices != null ||
                      indicator.source.kind == IndicatorSourceKind.everything)
                    strings.sourceChoice(
                      indicator.source,
                      indicator.measure,
                      choices,
                    ),
                  strings.presentation(indicator.view, short: true),
                  if (indicator.wide) strings.wide,
                  if (indicator.period case final period?)
                    strings.currentPeriod(period),
                ].join(' · '),
                focus: (action) => _node(indicator.id, action),
                onAction: (action) => _act(index, action),
                onEdit: () => widget.edit(indicator),
              ),
          ],
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          focusNode: _addFocus,
          onPressed: model.canAdd ? widget.add : null,
          icon: const Icon(Icons.add),
          label: Text(strings.addIndicator),
        ),
      ),
    ], spacing: 12);
  }
}

class _IndicatorRow extends StatelessWidget {
  const _IndicatorRow({
    super.key,
    required this.index,
    required this.count,
    required this.indicator,
    required this.title,
    required this.subtitle,
    required this.focus,
    required this.onAction,
    required this.onEdit,
  });

  final int index, count;
  final Indicator indicator;
  final String title, subtitle;
  final FocusNode Function(_RowAction) focus;
  final ValueChanged<_RowAction> onAction;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final wide = isWideWindow(context);
    final handle = Tooltip(
      message: strings.reorderIndicator,
      // The long press belongs to the drag on touch screens.
      triggerMode: TooltipTriggerMode.manual,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: SizedBox(
          width: 32,
          height: 48,
          child: Icon(
            Icons.drag_indicator,
            size: 18,
            color: ActivityPalette.of(context).subtleText,
          ),
        ),
      ),
    );
    final description = _column([
      Text(
        title,
        style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      Text(subtitle, style: theme.bodySmall),
    ], spacing: 2);
    final actions = Wrap(
      children: [
        IconButton(
          tooltip: strings.moveUp,
          icon: const Icon(Icons.arrow_upward, size: 18),
          focusNode: focus(_RowAction.up),
          onPressed: index == 0 ? null : () => onAction(_RowAction.up),
        ),
        IconButton(
          tooltip: strings.moveDown,
          icon: const Icon(Icons.arrow_downward, size: 18),
          focusNode: focus(_RowAction.down),
          onPressed: index + 1 == count
              ? null
              : () => onAction(_RowAction.down),
        ),
        IconButton(
          tooltip: strings.edit,
          icon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: onEdit,
        ),
        IconButton(
          tooltip: strings.remove,
          icon: const Icon(Icons.delete_outline, size: 18),
          focusNode: focus(_RowAction.remove),
          onPressed: () => onAction(_RowAction.remove),
        ),
      ],
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 4,
            children: [
              if (wide)
                ReorderableDragStartListener(index: index, child: handle)
              else
                ReorderableDelayedDragStartListener(
                  index: index,
                  child: handle,
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 330 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18) {
                      return _column([description, actions], spacing: 0);
                    }
                    return Row(
                      children: [
                        Expanded(child: description),
                        actions,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
