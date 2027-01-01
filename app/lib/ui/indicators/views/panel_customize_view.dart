import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';
import 'package:app/ui/indicators/widgets/indicator_grid.dart';
import 'package:app/ui/indicators/widgets/indicator_panel_status.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/progress/widgets/goal_select.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

enum _Control { earlier, later, size, edit, menu, first, last, remove }

enum _Menu { first, last, remove }

typedef OpenDraftIndicator = Future<Indicator?> Function(
  BuildContext context,
  IndicatorPeriod period,
  Indicator? original,
);

class PanelCustomizeView extends StatefulWidget {
  const PanelCustomizeView({
    super.key,
    required this.model,
    required this.loadChoices,
    required this.openIndicator,
  });
  final PanelEditorViewModel model;
  final Future<IndicatorChoices> Function() loadChoices;
  final OpenDraftIndicator openIndicator;

  @override
  State<PanelCustomizeView> createState() => _PanelCustomizeViewState();
}

class _PanelCustomizeViewState extends State<PanelCustomizeView> {
  late final _name = TextEditingController(text: model.name);
  late Future<IndicatorChoices> _choices = widget.loadChoices();
  final _problem = GlobalKey();
  final _add = FocusNode();
  final _nodes = <(String, _Control), FocusNode>{};
  final _keys = <String, GlobalKey>{};
  bool _confirming = false;
  PanelEditorViewModel get model => widget.model;

  FocusNode _node(String id, _Control control) =>
      _nodes.putIfAbsent((id, control), FocusNode.new);
  GlobalKey _key(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  @override
  void dispose() {
    _name.dispose();
    _add.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _close() async {
    if (model.busy || _confirming) return;
    _confirming = true;
    final close = await confirmTrackingDiscard(context, model.dirty);
    _confirming = false;
    if (close && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final saved = await model.save();
    if (!mounted) return;
    if (saved != null) {
      Navigator.of(context).pop(saved);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_problem.currentContext case final target?) {
        Scrollable.ensureVisible(target, alignment: .3);
      }
    });
  }

  Future<void> _reload() async {
    if (await model.reload() && mounted) _name.text = model.name;
  }

  Future<void> _edit([Indicator? indicator]) async {
    final next = await widget.openIndicator(context, model.period, indicator);
    if (mounted && next != null) model.put(next);
  }

  void _restore(String? id, _Control control, {bool announce = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final index = model.indicators.indexWhere((i) => i.id == id);
      if (index < 0) {
        _add.requestFocus();
        return;
      }
      if (control == _Control.earlier && index == 0) control = _Control.later;
      if (control == _Control.later && index == model.indicators.length - 1) {
        control = _Control.earlier;
      }
      if (model.indicators.length == 1 &&
          (control == _Control.earlier || control == _Control.later)) {
        control = _Control.menu;
      }
      _node(id!, control).requestFocus();
      if (_key(id).currentContext case final target?) {
        await Scrollable.ensureVisible(target, alignment: .3);
      }
      if (announce && mounted) {
        final strings = IndicatorStrings.of(context);
        await SemanticsService.sendAnnouncement(
          View.of(context),
          strings.position(index + 1, model.indicators.length),
          Directionality.of(context),
        );
      }
    });
  }

  void _move(int index, int to, _Control control) {
    final id = model.indicators[index].id;
    model.move(index, to);
    _restore(id, control, announce: true);
  }

  void _menu(int index, _Menu action) {
    final id = model.indicators[index].id;
    switch (action) {
      case _Menu.first:
        _move(index, 0, _Control.menu);
      case _Menu.last:
        _move(index, model.indicators.length - 1, _Control.menu);
      case _Menu.remove:
        model.remove(id);
        _restore(
          model.indicators.isEmpty
              ? null
              : model
                    .indicators[index.clamp(0, model.indicators.length - 1)]
                    .id,
          _Control.menu,
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = IndicatorStrings.of(context);
      final wide = isWideWindow(context);
      return PopScope(
        canPop: !model.busy && !model.dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
          child: FocusScope(
            autofocus: true,
            child: Scaffold(
              backgroundColor: ActivityPalette.of(context).canvas,
              body: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) => Center(
                    child: SizedBox(
                      width: _panelWidth(constraints.maxWidth, wide: wide),
                      // Without the groups, Tab misses the header when the
                      // tiles are scrolled past it.
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FocusTraversalGroup(child: _header(strings)),
                          Expanded(
                            child: FocusTraversalGroup(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: _body(strings, wide: wide),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  /// The width the saved panel has beside the navigation, so that both have the
  /// same rows.
  double _panelWidth(double window, {required bool wide}) => math.max(
    0,
    window -
        (wide
            ? DesktopSidebar.width + 2 * indicatorWidePadding
            : 2 * indicatorCompactPadding),
  );

  Widget _header(IndicatorStrings strings) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(
          strings.customizePanel,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Wrap(
          spacing: 12,
          children: [
            TextButton(
              onPressed: model.busy ? null : _close,
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: model.busy || model.needsReload ? null : _save,
              child: Text(strings.savePanel),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _body(IndicatorStrings strings, {required bool wide}) {
    final name = indicatorNameField(
      key: model.failure == null ? _problem : null,
      strings: strings,
      label: strings.panelName,
      controller: _name,
      onChanged: model.setName,
      invalid: model.nameInvalid,
    );
    final period = IndicatorEditorField(
      label: strings.defaultPeriod,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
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
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ..._notices(strings),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(child: name),
              Expanded(child: period),
            ],
          )
        else ...[
          name,
          period,
        ],
        FutureBuilder<IndicatorChoices>(
          future: _choices,
          builder: (context, snapshot) => Column(
            spacing: 16,
            children: [
              if (snapshot.hasError)
                IndicatorEditorNotice(
                  strings.unavailable(hasValues: false),
                  action: strings.retry,
                  onAction: () => setState(() {
                    _choices = widget.loadChoices();
                  }),
                ),
              IndicatorGrid(
                compact: !wide,
                tiles: [
                  for (final (index, indicator) in model.indicators.indexed)
                    (
                      wide: indicator.wide,
                      child: _tile(indicator, index, snapshot.data),
                    ),
                ],
              ),
            ],
          ),
        ),
        _addTile(strings),
      ],
    );
  }

  List<Widget> _notices(IndicatorStrings strings) => [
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
    if (model.readingsUnavailable)
      IndicatorUnavailable(
        hasValues: model.readings.isNotEmpty,
        onRetry: model.refresh,
      ),
  ];

  Widget _addTile(IndicatorStrings strings) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          TextButton.icon(
            focusNode: _add,
            onPressed: model.canAdd && !model.busy ? () => _edit() : null,
            icon: const Icon(Icons.add),
            label: Text(strings.addIndicator),
          ),
          if (!model.canAdd)
            Text(strings.indicatorLimit, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _tile(Indicator indicator, int index, IndicatorChoices? choices) {
    final strings = IndicatorStrings.of(context);
    final title = strings.draftTitle(indicator, model.viewed, choices);
    final reading = model.readings[indicator.id];
    final menu = MenuAnchor(
      childFocusNode: _node(indicator.id, _Control.menu),
      menuChildren: [
        MenuItemButton(
          focusNode: _node(indicator.id, _Control.first),
          semanticsLabel: strings.firstNamed(title),
          onPressed: index == 0 ? null : () => _menu(index, _Menu.first),
          child: Text(strings.moveToFirst),
        ),
        MenuItemButton(
          focusNode: _node(indicator.id, _Control.last),
          semanticsLabel: strings.lastNamed(title),
          onPressed: index == model.indicators.length - 1
              ? null
              : () => _menu(index, _Menu.last),
          child: Text(strings.moveToLast),
        ),
        MenuItemButton(
          focusNode: _node(indicator.id, _Control.remove),
          semanticsLabel: strings.removeNamed(title),
          onPressed: () => _menu(index, _Menu.remove),
          child: Text(strings.remove),
        ),
      ],
      builder: (context, controller, child) => IconButton(
        focusNode: _node(indicator.id, _Control.menu),
        tooltip: strings.optionsNamed(title),
        onPressed: model.busy
            ? null
            : () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && controller.isOpen) {
                      final target = index != 0
                          ? _Control.first
                          : model.indicators.length == 1
                          ? _Control.remove
                          : _Control.last;
                      _node(indicator.id, target).requestFocus();
                    }
                  });
                }
              },
        icon: const Icon(Icons.more_horiz),
      ),
    );
    final controls = Wrap(
      children: [
        IconButton(
          focusNode: _node(indicator.id, _Control.earlier),
          tooltip: strings.moveEarlier(title),
          onPressed: index == 0 || model.busy
              ? null
              : () => _move(index, index - 1, _Control.earlier),
          icon: const Icon(Icons.arrow_back),
        ),
        IconButton(
          focusNode: _node(indicator.id, _Control.later),
          tooltip: strings.moveLater(title),
          onPressed: index == model.indicators.length - 1 || model.busy
              ? null
              : () => _move(index, index + 1, _Control.later),
          icon: const Icon(Icons.arrow_forward),
        ),
        if (!requiresWideIndicator(indicator.view))
          IconButton(
            focusNode: _node(indicator.id, _Control.size),
            tooltip: strings.changeSize(title, indicator.wide),
            onPressed: model.busy
                ? null
                : () {
                    model.setWide(indicator.id, !indicator.wide);
                    _restore(indicator.id, _Control.size, announce: true);
                  },
            icon: Icon(indicator.wide ? Icons.width_normal : Icons.width_full),
          ),
        IconButton(
          focusNode: _node(indicator.id, _Control.edit),
          tooltip: strings.editNamed(title),
          onPressed: model.busy ? null : () => _edit(indicator),
          icon: const Icon(Icons.edit_outlined),
        ),
      ],
    );
    return FocusTraversalGroup(
      key: _key(indicator.id),
      child: reading == null
          ? Card(
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: 120,
                        child: Center(
                          child: model.readingsUnavailable
                              ? Text(strings.unavailable(hasValues: false))
                              : const IndicatorLoading(),
                        ),
                      ),
                      controls,
                    ],
                  ),
                  Positioned(top: 4, right: 4, child: menu),
                ],
              ),
            )
          : IndicatorTile(
              key: ValueKey(indicator.id),
              reading: reading,
              title: title,
              footer: controls,
              menu: menu,
            ),
    );
  }
}
