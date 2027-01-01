import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/progress/widgets/goal_select.dart';

class IndicatorEditorSheet extends StatefulWidget {
  const IndicatorEditorSheet({
    super.key,
    required this.model,
    required this.creating,
    this.directPanel,
  });

  final IndicatorEditorViewModel model;
  final bool creating;

  /// From a tile, saving commits just this edit against the panel revision.
  final PanelEditorViewModel? directPanel;

  @override
  State<IndicatorEditorSheet> createState() => _IndicatorEditorSheetState();
}

class _IndicatorEditorSheetState extends State<IndicatorEditorSheet> {
  late final _name = TextEditingController(text: model.name);
  final _problem = GlobalKey();
  IndicatorEditorViewModel get model => widget.model;
  PanelEditorViewModel? get panel => widget.directPanel;
  bool _gone = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final indicator = model.result();
    if (indicator != null) {
      final direct = panel;
      if (direct == null) {
        Navigator.pop(context, indicator);
        return;
      }
      direct.put(indicator);
      if (await direct.save() != null) {
        if (mounted) Navigator.pop(context, indicator);
        return;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_problem.currentContext case final target?) {
        Scrollable.ensureVisible(target, alignment: .4);
      }
    });
  }

  Future<void> _reload() async {
    final direct = panel!;
    if (!await direct.reload() || !mounted) return;
    final latest = direct.indicators
        .where((item) => item.id == model.id)
        .firstOrNull;
    if (latest == null) {
      setState(() => _gone = true);
    } else {
      model.reset(latest, panelPeriod: direct.period);
      _name.text = model.name;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, panel]),
    builder: (context, _) {
      final strings = IndicatorStrings.of(context);
      final busy = panel?.busy ?? false;
      final ready = model.choices != null && !model.choicesUnavailable;
      return IndicatorEditorFrame(
        title: widget.creating ? strings.addIndicator : strings.editIndicator,
        maxWidth: 560,
        isDirty: () => model.dirty || (panel?.dirty ?? false),
        busy: busy,
        action: widget.creating ? strings.addToPanel : strings.saveIndicator,
        onSave:
            ready &&
                model.source != null &&
                !_gone &&
                !(panel?.needsReload ?? false)
            ? _save
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (_gone) IndicatorEditorNotice(strings.indicatorGone),
            if (panel?.failure case final failure?)
              IndicatorEditorNotice(
                strings.saveFailure(failure),
                key: _problem,
                action: panel!.needsReload ? strings.reload : null,
                onAction: busy ? null : _reload,
              ),
            if (panel?.reloadFailure case final failure?)
              IndicatorEditorNotice(
                failure == 'notFound'
                    ? strings.panelGone
                    : strings.unavailable(hasValues: false),
              ),
            if (model.loading)
              Center(
                child: CircularProgressIndicator(
                  semanticsLabel: strings.loading,
                ),
              )
            else if (model.choicesUnavailable)
              IndicatorEditorNotice(
                strings.unavailable(hasValues: false),
                action: strings.retry,
                onAction: model.load,
              )
            else if (model.choices case final choices?)
              ..._form(context, strings, choices),
          ],
        ),
      );
    },
  );

  List<Widget> _form(
    BuildContext context,
    IndicatorStrings strings,
    IndicatorChoices choices,
  ) {
    final automatic = model.automatic;
    final automaticName = automatic == null
        ? null
        : strings.draftTitle(automatic, model.viewedPeriod, choices);
    final firstTag = model.sources
        .where((option) => option.kind == IndicatorSourceKind.tag)
        .firstOrNull;
    final source = IndicatorEditorField(
      label: strings.from,
      child: GoalSelect<IndicatorSource>(
        label: strings.from,
        value: model.source,
        options: {
          for (final option in model.sources)
            option: strings.sourceChoice(
              option,
              model.measure.measure,
              choices,
            ),
        },
        headings: {?firstTag: strings.tags},
        onChanged: model.sources.isEmpty ? null : model.setSource,
      ),
    );
    final period = IndicatorEditorField(
      label: strings.periodLabel,
      child: GoalSelect<String>(
        label: strings.periodLabel,
        value: model.period?.name ?? 'panel',
        options: {
          'panel': strings.sameAsPanel,
          for (final period in IndicatorPeriod.values)
            period.name: strings.period(period),
        },
        onChanged: (value) => model.setPeriod(
          value == 'panel' ? null : IndicatorPeriod.values.byName(value),
        ),
      ),
    );
    return [
      IndicatorEditorField(
        label: strings.whatToShow,
        child: GoalSelect<IndicatorMeasureChoice>(
          label: strings.whatToShow,
          value: model.measure,
          options: {
            for (final option in model.measures)
              option: strings.measureChoice(option, choices),
          },
          onChanged: model.setMeasure,
        ),
      ),
      if (strings.measureExplanation(model.measure.measure)
          case final explanation?)
        Text(explanation),
      if (!model.periodChoice)
        source
      else
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            if (constraints.maxWidth < 330 * scale) {
              return Column(spacing: 16, children: [source, period]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(child: source),
                Expanded(child: period),
              ],
            );
          },
        ),
      if (model.source?.kind == IndicatorSourceKind.tag)
        Text(strings.tagExplanation),
      if (model.sources.isEmpty) Text(strings.noGoalChoices),
      _PresentationChoices(model),
      if (model.measure.measure != IndicatorMeasure.goal &&
          !model.views.contains(model.view))
        Text(strings.dailyChart),
      if (model.sizeChoice)
        IndicatorEditorField(
          label: strings.size,
          child: GoalSelect<bool>(
            label: strings.size,
            value: model.wide,
            options: {false: strings.small, true: strings.wide},
            onChanged: model.setWide,
          ),
        ),
      indicatorNameField(
        strings: strings,
        label: strings.optionalName,
        controller: _name,
        onChanged: model.setName,
        invalid: model.nameInvalid,
        key: panel?.failure == null ? _problem : null,
        hint: automaticName,
      ),
      _Preview(model),
    ];
  }
}

class _PresentationChoices extends StatelessWidget {
  const _PresentationChoices(this.model);

  final IndicatorEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final views = model.views;
    return IndicatorEditorField(
      label: strings.showAs,
      child: RadioGroup<IndicatorView>(
        groupValue: model.view,
        onChanged: (view) {
          if (view != null) model.setView(view);
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final count = ((constraints.maxWidth + gap) / (108 * scale + gap))
                .floor()
                .clamp(1, views.length);
            final width = (constraints.maxWidth - gap * (count - 1)) / count;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final view in views)
                  SizedBox(
                    width: width,
                    child: IndicatorChoiceCard(
                      value: view,
                      selected: model.view == view,
                      title: Text(
                        strings.presentation(view),
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontSize: 13),
                      ),
                      sample: _PresentationSample(view),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PresentationSample extends StatelessWidget {
  const _PresentationSample(this.view);

  final IndicatorView view;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final icon = switch (view) {
      IndicatorView.number => null,
      IndicatorView.overTime || IndicatorView.ranking => null,
      IndicatorView.progress => Icons.donut_large,
      IndicatorView.list => Icons.format_list_bulleted,
    };
    return SizedBox(
      height: 44,
      child: switch (view) {
        IndicatorView.number => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            IndicatorStrings.of(context).number(312),
            style: Theme.of(context).textTheme.displaySmall
                ?.copyWith(color: palette.primary),
          ),
        ),
        IndicatorView.overTime => Align(
          alignment: AlignmentDirectional.bottomStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              for (final height in [14.0, 26.0, 20.0, 34.0, 10.0])
                _sampleBar(palette.primary, 8, height),
            ],
          ),
        ),
        IndicatorView.ranking => LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              for (final fraction in [1.0, .63, .32])
                _sampleBar(palette.primary, constraints.maxWidth * fraction, 7),
            ],
          ),
        ),
        _ => Icon(icon, size: 42, color: palette.primary),
      },
    );
  }
}

Widget _sampleBar(Color color, double width, double height) => Container(
  width: width,
  height: height,
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(3),
  ),
);

class _Preview extends StatelessWidget {
  const _Preview(this.model);

  final IndicatorEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final palette = ActivityPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: IndicatorEditorField(
          label: strings.preview,
          child: switch (model.preview) {
            final reading? => IndicatorTile(
              reading: reading,
              preview: true,
              title: model.name.trim().isEmpty ? null : model.name.trim(),
            ),
            null when model.previewLoading => Center(
              child: CircularProgressIndicator(
                semanticsLabel: strings.previewLoading,
              ),
            ),
            null when model.previewUnavailable => IndicatorEditorNotice(
              strings.previewUnavailable,
              action: strings.retry,
              onAction: model.refreshPreview,
            ),
            null => Text(strings.chooseSource),
          },
        ),
      ),
    );
  }
}
