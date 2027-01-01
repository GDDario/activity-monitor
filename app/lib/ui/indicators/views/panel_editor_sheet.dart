import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';
import 'package:app/ui/indicators/widgets/template_section.dart';

class PanelEditorSheet extends StatefulWidget {
  const PanelEditorSheet({super.key, required this.model, required this.newId});

  final PanelEditorViewModel model;
  final String Function() newId;

  @override
  State<PanelEditorSheet> createState() => _PanelEditorSheetState();
}

class _PanelEditorSheetState extends State<PanelEditorSheet> {
  late final _name = TextEditingController(text: model.name);
  final _problem = GlobalKey();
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = IndicatorStrings.of(context);
      final columns = isWideWindow(context) && editorColumnsFit(context);
      return IndicatorEditorFrame(
        maxWidth: twoColumnDialogWidth,
        columns: columns,
        title: strings.newPanel,
        subtitle: strings.newPanelNote,
        isDirty: () => model.dirty,
        busy: model.busy,
        action: strings.createPanel,
        onSave: model.needsReload ? null : _save,
        child: _body(strings, columns),
      );
    },
  );

  Widget _body(IndicatorStrings strings, bool columns) {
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
      indicatorNameField(
        key: model.failure == null ? _problem : null,
        strings: strings,
        label: strings.panelName,
        controller: _name,
        onChanged: model.setName,
        invalid: model.nameInvalid,
      ),
      _TemplateContents(model),
    ]);
    final main = _TemplateChoices(
      selected: model.template,
      onChanged: _chooseTemplate,
    );
    if (columns) {
      return EditorColumns(
        rightWidth: 280,
        left: FocusTraversalGroup(child: main),
        right: FocusTraversalGroup(child: details),
      );
    }
    return _column([main, details]);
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
    return RadioGroup<String>(
      groupValue: selected?.key ?? 'empty',
      onChanged: onChanged,
      child: _column([
        for (final group in TemplateGroup.values)
          TemplateSection(
            group: group,
            child: _column([
              for (final template in templatesIn(group))
                _choice(
                  context,
                  value: template.key,
                  selected: selected == template,
                  name: strings.templateName(template),
                  period: strings.byPeriod(template.period),
                  purpose: strings.templatePurpose(template),
                ),
            ], spacing: 10),
          ),
        _choice(
          context,
          value: 'empty',
          selected: selected == null,
          name: strings.emptyPanel,
          purpose: strings.emptyPurpose,
        ),
      ]),
    );
  }

  Widget _choice(
    BuildContext context, {
    required String value,
    required bool selected,
    required String name,
    required String purpose,
    String? period,
  }) {
    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(
      color: ActivityPalette.of(context).subtleText,
    );
    return IndicatorChoiceCard(
      value: value,
      selected: selected,
      title: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            name,
            style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (period != null) Text(period, style: caption),
        ],
      ),
      subtitle: Text(purpose, style: caption),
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
