import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/tile_layout.dart';
import 'package:app/ui/indicators/widgets/indicator_grid.dart';
import 'package:app/ui/indicators/widgets/template_section.dart';

const _gap = 16.0;

class PanelTemplates extends StatelessWidget {
  const PanelTemplates({super.key, this.onUse, this.onStartEmpty});

  final ValueChanged<PanelTemplate>? onUse;
  final VoidCallback? onStartEmpty;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        Semantics(
          header: true,
          child: Text(
            strings.firstTitle,
            style: theme.headlineMedium?.copyWith(color: palette.primary),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 610),
          child: Text(strings.firstBody),
        ),
        LayoutBuilder(builder: _groups),
      ],
    );
  }

  Widget _groups(BuildContext context, BoxConstraints constraints) {
    final strings = IndicatorStrings.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = constraints.maxWidth;
    final columns = ((width + _gap) / (270 * scale + _gap)).floor().clamp(1, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _gap,
      children: [
        // Each level has one template, so the levels can share a row.
        _CardGrid(
          width: width,
          columns: columns,
          children: [
            for (final group in TemplateGroup.values)
              if (group != TemplateGroup.subject)
                for (final template in templatesIn(group))
                  TemplateSection(
                    group: group,
                    child: _card(strings, template),
                  ),
          ],
        ),
        TemplateSection(
          group: TemplateGroup.subject,
          child: _CardGrid(
            width: width,
            // Four cards in three columns would leave one alone.
            columns: columns == 3 ? 2 : columns,
            children: [
              for (final template in templatesIn(TemplateGroup.subject))
                _card(strings, template),
            ],
          ),
        ),
        _TemplateCard(
          title: strings.emptyPanel,
          purpose: strings.emptyPurpose,
          actionLabel: strings.startEmpty,
          onPressed: onStartEmpty,
        ),
      ],
    );
  }

  Widget _card(IndicatorStrings strings, PanelTemplate template) {
    final use = onUse;
    return _TemplateCard(
      title: strings.templateName(template),
      purpose: strings.templatePurpose(template),
      period: strings.byPeriod(template.period),
      indicators: [
        for (final indicator in template.buildIndicators(() => 'preview'))
          strings.templateIndicator(indicator, template.period),
      ],
      actionLabel: strings.usePanel,
      onPressed: use == null ? null : () => use(template),
    );
  }
}

class _CardGrid extends StatelessWidget {
  const _CardGrid({
    required this.width,
    required this.columns,
    required this.children,
  });

  final double width;
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    spacing: _gap,
    children: [
      for (final row in indicatorRows(
        List.filled(children.length, false),
        columns,
      ))
        IndicatorGridRow(
          width: width,
          gap: _gap,
          tiles: [
            for (final tile in row)
              (fraction: tile.fraction, child: children[tile.index]),
          ],
        ),
    ],
  );
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.title,
    required this.purpose,
    required this.actionLabel,
    required this.onPressed,
    this.period,
    this.indicators = const [],
  });

  final String title, purpose, actionLabel;
  final String? period;
  final List<String> indicators;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final muted = theme.bodySmall?.copyWith(color: palette.subtleText);
    return Card(
      color: period == null ? palette.canvas : null,
      child: LayoutBuilder(
        builder: (context, constraints) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      title,
                      style: theme.headlineSmall?.copyWith(
                        color: palette.primary,
                      ),
                    ),
                    if (period case final period?) Text(period, style: muted),
                  ],
                ),
              ),
              Text(purpose, style: theme.bodyMedium),
              if (indicators.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final indicator in indicators)
                      Text('•  $indicator', style: muted),
                  ],
                ),
              if (constraints.hasBoundedHeight)
                const Spacer()
              else
                const SizedBox.shrink(),
              OutlinedButton(onPressed: onPressed, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}
