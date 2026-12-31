import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/views/indicator_editor_sheet.dart';
import 'package:app/ui/indicators/views/panel_editor_sheet.dart';

Future<void> openNewIndicatorPanel(
  BuildContext context,
  IndicatorsViewModel panels,
) async {
  final model = panels.newPanelEditor();
  final template = panelTemplates.first;
  model.chooseTemplate(
    template,
    IndicatorStrings.of(context).templateName(template),
    panels.newId,
    initial: true,
  );
  final IndicatorPanel? created;
  try {
    created = await showDialog<IndicatorPanel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PanelEditorSheet(model: model, newId: panels.newId),
    );
  } finally {
    model.dispose();
  }
  if (created == null) return;
  panels.showCreatedPanel(created.id);
  if (context.mounted && created.indicators.isEmpty) {
    await openCustomizeIndicatorPanel(context, panels, created);
  }
}

Future<void> openCustomizeIndicatorPanel(
  BuildContext context,
  IndicatorsViewModel panels,
  IndicatorPanel panel,
) async {
  final model = panels.editPanel(panel);
  final viewed = panels.viewedPeriodFor(panel);
  try {
    await showDialog<IndicatorPanel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PanelEditorSheet(
        model: model,
        newId: panels.newId,
        loadChoices: panels.loadEditorChoices,
        openIndicator: (dialog, period, original) => _openIndicator(
          dialog,
          panels,
          period: period,
          viewed: viewed,
          original: original,
        ),
      ),
    );
  } finally {
    model.dispose();
  }
}

Future<void> openTileIndicatorEditor(
  BuildContext context,
  IndicatorsViewModel panels,
  String id,
) async {
  final panel = panels.selectedPanel;
  final original = panel?.indicators.where((item) => item.id == id).firstOrNull;
  if (panel == null || original == null) return;
  final model = panels.editPanel(panel);
  try {
    await _openIndicator(
      context,
      panels,
      period: panel.period,
      viewed: panels.viewedPeriodFor(panel),
      original: original,
      directPanel: model,
    );
  } finally {
    model.dispose();
  }
}

Future<Indicator?> _openIndicator(
  BuildContext context,
  IndicatorsViewModel panels, {
  required IndicatorPeriod period,
  required IndicatorPeriod viewed,
  Indicator? original,
  PanelEditorViewModel? directPanel,
}) async {
  final model = panels.editIndicator(
    panelPeriod: period,
    viewed: viewed,
    original: original,
  );
  try {
    unawaited(model.load());
    return await showDialog<Indicator>(
      context: context,
      barrierDismissible: false,
      builder: (_) => IndicatorEditorSheet(
        model: model,
        creating: original == null,
        directPanel: directPanel,
      ),
    );
  } finally {
    model.dispose();
  }
}
