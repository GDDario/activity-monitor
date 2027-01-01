import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/core/widgets/segmented_toggle.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';
import 'package:app/ui/indicators/views/indicator_display_view.dart';
import 'package:app/ui/indicators/views/open_indicator_details.dart';
import 'package:app/ui/indicators/widgets/indicator_grid.dart';
import 'package:app/ui/indicators/widgets/indicator_panel_status.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/indicators/widgets/indicator_undo_banner.dart';
import 'package:app/ui/indicators/widgets/panel_templates.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';

class IndicatorsView extends ConsumerStatefulWidget {
  const IndicatorsView({
    super.key,
    this.onNewPanel,
    this.onCustomize,
    this.onEditIndicator,
    this.onOpenProgress,
  });

  final VoidCallback? onNewPanel, onOpenProgress;
  final ValueChanged<IndicatorPanel>? onCustomize;
  final ValueChanged<Indicator>? onEditIndicator;

  @override
  ConsumerState<IndicatorsView> createState() => _IndicatorsViewState();
}

enum _PanelAction { create, customize, duplicate, moveLeft, moveRight, delete }

class _IndicatorsViewState extends ConsumerState<IndicatorsView> {
  final _displayFocus = FocusNode();
  final _customizeFocus = FocusNode();
  bool _writing = false;
  String? _writeFailure;
  IndicatorRemoval? _removal;
  final _tileFocus = <String, FocusNode>{};
  final _openFocus = <String, FocusNode>{};

  @override
  void dispose() {
    for (final node in [..._tileFocus.values, ..._openFocus.values]) {
      node.dispose();
    }
    _displayFocus.dispose();
    _customizeFocus.dispose();
    super.dispose();
  }

  Future<void> _openDisplay(IndicatorsViewModel model, String panelId) async {
    // Keep the launcher in the route's focus history for keyboard and mouse entry.
    _displayFocus.requestFocus();
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) =>
            IndicatorDisplayView(model: model, panelId: panelId),
      ),
    );
    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      _displayFocus.requestFocus();
    }
  }

  Future<void> _write(Future<String?> Function() action) async {
    if (_writing) return;
    setState(() {
      _writing = true;
      _writeFailure = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _writing = false;
      _writeFailure = result;
    });
  }

  Future<void> _remove(IndicatorsViewModel model, String id) async {
    if (_writing) return;
    setState(() {
      _writing = true;
      _writeFailure = null;
    });
    final result = await model.removeIndicator(id);
    if (!mounted) return;
    setState(() {
      _writing = false;
      _writeFailure = result.error;
    });
    final receipt = result.receipt;
    if (receipt == null) return;
    setState(() => _removal = receipt);
    if (model.selectedPanel?.id == receipt.panel.id) {
      final remaining = model.selectedPanel!.indicators;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || model.selectedPanel?.id != receipt.panel.id) return;
        if (remaining.isEmpty) {
          _displayFocus.requestFocus();
        } else {
          final next =
              remaining[receipt.position.clamp(0, remaining.length - 1)];
          _focusTile(next.id);
        }
      });
    }
  }

  Future<String?> _undo(
    IndicatorsViewModel model,
    IndicatorRemoval receipt,
  ) async {
    if (_writing) return 'storageUnavailable';
    setState(() => _writing = true);
    final failure = await model.undoRemoval(receipt);
    if (!mounted) return failure;
    setState(() => _writing = false);
    if (failure == null && model.selectedPanel?.id == receipt.panel.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && model.selectedPanel?.id == receipt.panel.id) {
          _focusTile(receipt.indicator.id);
        }
      });
    }
    return failure;
  }

  /// Shows something over the panel and comes back to the tile it came from.
  Future<void> _openFrom(FocusNode tile, Future<void> Function() open) async {
    tile.requestFocus();
    await open();
    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      tile.requestFocus();
    }
  }

  Future<void> _openEntry(
    IndicatorsViewModel model,
    Indicator indicator,
    IndicatorEntry entry,
  ) {
    final id = entry.id;
    if (id == null) {
      return openIndicatorDetails(context, ref, model, indicator);
    }
    // A ranking of everything groups by task type, any other by task.
    return indicator.source.kind == IndicatorSourceKind.everything
        ? openIndicatorDetails(context, ref, model, indicator, typeId: id)
        : openIndicatorTask(context, ref, id);
  }

  void _focusTile(String id) {
    final node = _tileFocus[id];
    final menu = node?.descendants
        .where((child) => child.canRequestFocus && !child.skipTraversal)
        .firstOrNull;
    (menu ?? node)?.requestFocus();
  }

  Future<void> _panelAction(
    _PanelAction action,
    IndicatorsViewModel model,
    IndicatorPanel panel,
  ) async {
    final strings = IndicatorStrings.of(context);
    switch (action) {
      case _PanelAction.create:
        widget.onNewPanel?.call();
      case _PanelAction.customize:
        widget.onCustomize?.call(panel);
      case _PanelAction.duplicate:
        await _write(() => model.duplicate(strings.duplicateName(panel.name)));
      case _PanelAction.moveLeft:
        await _write(() => model.move(-1));
      case _PanelAction.moveRight:
        await _write(() => model.move(1));
      case _PanelAction.delete:
        final confirmed = await confirm(
          context,
          title: strings.deleteTitle(panel.name),
          body: strings.deleteBody,
          cancel: strings.cancel,
          action: strings.deletePanel,
        );
        if (confirmed && mounted) await _write(() => model.delete(panel));
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncModel = ref.watch(indicatorsViewModelProvider);
    final model = asyncModel.value;
    return ListenableBuilder(
      listenable: Listenable.merge([model]),
      builder: (context, _) => _screen(context, model, asyncModel.hasError),
    );
  }

  Widget _screen(
    BuildContext context,
    IndicatorsViewModel? model,
    bool failed,
  ) {
    final strings = IndicatorStrings.of(context);
    final wide = isWideWindow(context);
    final panel = model?.selectedPanel;
    final panels = model?.panels;
    final VoidCallback? display = _writing || panel == null
        ? null
        : () => _openDisplay(model!, panel.id);
    final VoidCallback? create =
        _writing || panels == null || panels.length >= 30
        ? null
        : widget.onNewPanel;
    return ApplicationShell(
      destination: AppDestination.indicators,
      phrase: strings.phrase,
      fillsBody: true,
      primaryAction: PrimaryAction(
        label: strings.newPanel,
        onPressed: create,
        showsShortcut: true,
      ),
      headerActions: [
        if (panel != null) ...[
          SizedBox(width: 330, child: _PeriodControl(model!)),
          OutlinedButton.icon(
            key: const ValueKey('display-indicators'),
            focusNode: _displayFocus,
            onPressed: display,
            icon: const Icon(Icons.fullscreen),
            label: Text(strings.display),
          ),
        ],
      ],
      child: Stack(
        children: [
          ListView(
            key: panel == null
                ? const ValueKey('indicators-templates')
                : const PageStorageKey('indicators-panel'),
            padding: wide
                ? EdgeInsets.fromLTRB(
                    indicatorWidePadding,
                    panel == null ? 24 : 16,
                    indicatorWidePadding,
                    _removal == null ? 40 : UndoBarOverlay.inset(context),
                  )
                : EdgeInsets.fromLTRB(
                    indicatorCompactPadding,
                    8,
                    indicatorCompactPadding,
                    _removal == null ? 28 : UndoBarOverlay.inset(context),
                  ),
            children: [
              if (!wide)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ScreenTitleBar(
                    title: AppDestination.indicators.localizedLabel(context),
                    phrase: strings.phrase,
                    action: panel == null
                        ? IconButton(
                            tooltip: strings.newPanel,
                            onPressed: create,
                            icon: const Icon(Icons.add),
                          )
                        : IconButton(
                            key: const ValueKey('display-indicators'),
                            focusNode: _displayFocus,
                            tooltip: strings.display,
                            onPressed: display,
                            icon: const Icon(Icons.fullscreen),
                          ),
                  ),
                ),
              if (_writeFailure case final failure?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(strings.actionFailure(failure)),
                  ),
                ),
              if (failed && model == null)
                IndicatorUnavailable(
                  hasValues: false,
                  onRetry: () {
                    if (ref.read(databaseInitializationProvider).hasError) {
                      ref.invalidate(databaseInitializationProvider);
                    }
                    ref.invalidate(indicatorRepositoryProvider);
                    ref.invalidate(loadIndicatorsProvider);
                    ref.invalidate(indicatorsViewModelProvider);
                  },
                ),
              if (model == null && !failed) const IndicatorLoading(),
              if (model != null) ..._panelContent(context, model, wide: wide),
            ],
          ),
          if (_removal case final receipt? when model != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: UndoBarOverlay.maxWidth,
                  ),
                  child: IndicatorUndoBanner(
                    key: ObjectKey(receipt),
                    receipt: receipt,
                    busy: _writing,
                    onUndo: (value) => _undo(model, value),
                    onExpired: () {
                      if (mounted && identical(_removal, receipt)) {
                        setState(() => _removal = null);
                      }
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _panelContent(
    BuildContext context,
    IndicatorsViewModel model, {
    required bool wide,
  }) {
    final strings = IndicatorStrings.of(context);
    final palette = ActivityPalette.of(context);
    final panel = model.selectedPanel;
    final readings = model.readings;
    final unavailable = model.unavailable;
    final panels = model.panels;
    final customize = widget.onCustomize;
    final edit = widget.onEditIndicator;
    final VoidCallback? editPanel =
        customize != null && panel != null && !_writing
        ? () => customize(panel)
        : null;
    return [
      if (panel != null) ...[
        _PanelSwitcher(
          model: model,
          panel: panel,
          wide: wide,
          writing: _writing,
          onNewPanel: widget.onNewPanel,
          onCustomize: editPanel,
          customizeFocus: _customizeFocus,
          onAction: (action) => _panelAction(action, model, panel),
          onSelect: (id) {
            if (_writeFailure != null) setState(() => _writeFailure = null);
            model.selectPanel(id);
          },
        ),
        if (!wide) ...[
          const SizedBox(height: 10),
          _PeriodControl(model, expanded: true),
          const SizedBox(height: 8),
          _PanelDates(model),
        ],
        const SizedBox(height: 12),
      ],
      if (unavailable) ...[
        IndicatorUnavailable(
          hasValues: readings?.isNotEmpty ?? false,
          onRetry: model.load,
        ),
        const SizedBox(height: 12),
      ],
      if (panels?.isEmpty ?? false)
        PanelTemplates(
          onUse: _writing
              ? null
              : (template) => _write(
                  () => model.useTemplate(
                    template,
                    strings.templateName(template),
                  ),
                ),
          onStartEmpty: _writing
              ? null
              : () => _write(() async {
                  final failure = await model.createEmpty(strings.emptyPanel);
                  if (model.selectedPanel case final created?
                      when failure == null && mounted) {
                    widget.onCustomize?.call(created);
                  }
                  return failure;
                }),
        )
      else if (panel?.indicators.isEmpty ?? false)
        Card(
          color: palette.canvas,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  strings.emptyTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(strings.emptyBody),
                OutlinedButton.icon(
                  onPressed: editPanel,
                  icon: const Icon(Icons.add),
                  label: Text(strings.addIndicator),
                ),
              ],
            ),
          ),
        )
      else if (readings != null)
        IndicatorGrid(
          compact: !wide,
          tiles: [
            for (final reading in readings)
              (
                wide: reading.indicator.wide,
                child: _tile(model, reading, edit),
              ),
          ],
        )
      else if (!unavailable)
        const IndicatorLoading(),
    ];
  }

  Widget _tile(
    IndicatorsViewModel model,
    IndicatorReading reading,
    ValueChanged<Indicator>? edit,
  ) {
    final indicator = reading.indicator;
    final target = _openFocus.putIfAbsent(indicator.id, FocusNode.new);
    return IndicatorTile(
      key: ValueKey(indicator.id),
      reading: reading,
      onOpenProgress: widget.onOpenProgress,
      openFocus: target,
      onOpen: () => _openFrom(
        target,
        () => openIndicatorDetails(context, ref, model, indicator),
      ),
      onOpenEntry: (entry) =>
          _openFrom(target, () => _openEntry(model, indicator, entry)),
      menuFocus: _tileFocus.putIfAbsent(indicator.id, FocusNode.new),
      actions: IndicatorTileActions(
        onEdit: _writing || edit == null ? null : () => edit(indicator),
        onRemove: _writing ? null : () => _remove(model, indicator.id),
      ),
    );
  }
}

class _PanelSwitcher extends StatelessWidget {
  const _PanelSwitcher({
    required this.model,
    required this.panel,
    required this.wide,
    required this.writing,
    required this.onNewPanel,
    required this.onCustomize,
    required this.customizeFocus,
    required this.onAction,
    required this.onSelect,
  });

  final IndicatorsViewModel model;
  final IndicatorPanel panel;
  final bool wide, writing;
  final VoidCallback? onNewPanel, onCustomize;
  final FocusNode customizeFocus;
  final ValueChanged<_PanelAction> onAction;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final palette = ActivityPalette.of(context);
    final panels = model.panels!;
    final index = panels.indexWhere((item) => item.id == panel.id);
    final controls = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        if (wide) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: _PanelDates(model),
          ),
          OutlinedButton.icon(
            focusNode: customizeFocus,
            onPressed: onCustomize == null
                ? null
                : () {
                    customizeFocus.requestFocus();
                    onCustomize!();
                  },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(strings.customize),
          ),
        ],
        PopupMenuButton<_PanelAction>(
          enabled: !writing,
          tooltip: strings.panelOptions,
          icon: const Icon(Icons.more_horiz),
          onSelected: onAction,
          itemBuilder: (context) => [
            if (!wide)
              PopupMenuItem(
                value: _PanelAction.create,
                enabled: onNewPanel != null && panels.length < 30,
                child: Text(strings.newPanel),
              ),
            PopupMenuItem(
              value: _PanelAction.customize,
              enabled: onCustomize != null,
              child: Text(strings.customize),
            ),
            PopupMenuItem(
              value: _PanelAction.duplicate,
              enabled: panels.length < 30,
              child: Text(strings.duplicate),
            ),
            PopupMenuItem(
              value: _PanelAction.moveLeft,
              enabled: index > 0,
              child: Text(strings.moveLeft),
            ),
            PopupMenuItem(
              value: _PanelAction.moveRight,
              enabled: index + 1 < panels.length,
              child: Text(strings.moveRight),
            ),
            PopupMenuItem(
              value: _PanelAction.delete,
              child: Text(strings.deletePanel),
            ),
          ],
        ),
      ],
    );
    final choices = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final item in panels)
          Semantics(
            selected: item.id == panel.id,
            child: TextButton(
              key: ValueKey('indicator-panel-${item.id}'),
              style:
                  TextButton.styleFrom(
                    backgroundColor: item.id == panel.id
                        ? palette.primary
                        : null,
                    foregroundColor: item.id == panel.id
                        ? palette.onPrimary
                        : palette.mutedInk,
                    minimumSize: const Size(48, 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    // Keeps a name of several lines inside its shape.
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ).copyWith(
                    // The tint alone hardly shows on the filled choice.
                    side: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.focused)
                          ? BorderSide(color: palette.ink, width: 2)
                          : BorderSide.none,
                    ),
                  ),
              onPressed: writing ? null : () => onSelect(item.id),
              child: Text(item.name),
            ),
          ),
      ],
    );
    return wide
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [choices, controls],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: choices),
              controls,
            ],
          );
  }
}

class _PeriodControl extends StatelessWidget {
  const _PeriodControl(this.model, {this.expanded = false});

  final IndicatorsViewModel model;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final period = model.viewedPeriod!;
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 310 * scale) {
          return Semantics(
            label: strings.periodLabel,
            child: DropdownButton<IndicatorPeriod>(
              isExpanded: expanded,
              value: period,
              items: [
                for (final value in IndicatorPeriod.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(strings.period(value)),
                  ),
              ],
              onChanged: (value) {
                if (value != null) model.selectPeriod(value);
              },
            ),
          );
        }
        return Semantics(
          label: strings.periodLabel,
          child: SegmentedToggle(
            name: 'indicators-period',
            values: IndicatorPeriod.values,
            selected: period,
            label: strings.period,
            onChanged: model.selectPeriod,
            expanded: true,
            tall: true,
            itemKey: (value) => ValueKey('indicator-period-${value.name}'),
          ),
        );
      },
    );
  }
}

class _PanelDates extends StatefulWidget {
  const _PanelDates(this.model);

  final IndicatorsViewModel model;

  @override
  State<_PanelDates> createState() => _PanelDatesState();
}

class _PanelDatesState extends State<_PanelDates> {
  final _previous = FocusNode();
  final _next = FocusNode();
  final _now = FocusNode();

  @override
  void dispose() {
    _previous.dispose();
    _next.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final strings = IndicatorStrings.of(context);
    final span = model.viewedSpan;
    final updated = model.calculatedAt;
    final period = model.viewedPeriod;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: ActivityPalette.of(context).subtleText);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 2,
      children: [
        // The dates stay between their arrows when the rest wraps.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (period != null)
              IconButton(
                focusNode: _previous,
                tooltip: strings.previousPeriod(period),
                onPressed: () {
                  _previous.requestFocus();
                  model.previousPeriod();
                },
                icon: const Icon(Icons.chevron_left),
              ),
            if (span != null)
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: Text(strings.dateRange(span.range), style: style),
                ),
              ),
            if (period != null)
              IconButton(
                focusNode: _next,
                tooltip: strings.nextPeriod(period),
                onPressed: model.asOf == null
                    ? null
                    : () {
                        _next.requestFocus();
                        model.nextPeriod();
                        if (model.asOf == null) _previous.requestFocus();
                      },
                icon: const Icon(Icons.chevron_right),
              ),
          ],
        ),
        if (model.asOf != null)
          TextButton(
            focusNode: _now,
            onPressed: () {
              model.backToNow();
              _previous.requestFocus();
            },
            child: Text(strings.backToNow),
          ),
        if (updated != null)
          Text(
            strings.updatedAt(
              updated,
              use24HourClock: MediaQuery.alwaysUse24HourFormatOf(context),
            ),
            style: style,
          ),
      ],
    );
  }
}
