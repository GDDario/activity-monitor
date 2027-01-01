import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/indicators/drag_position.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';
import 'package:app/ui/indicators/widgets/indicator_drag_handle.dart';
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

class _PanelCustomizeViewState extends State<PanelCustomizeView>
    with SingleTickerProviderStateMixin {
  late final _name = TextEditingController(text: model.name);
  late Future<IndicatorChoices> _choices = widget.loadChoices();
  final _problem = GlobalKey();
  final _add = FocusNode();
  final _nodes = <(String, _Control), FocusNode>{};
  final _keys = <String, GlobalKey>{};
  final _grid = GlobalKey();
  final _addTileKey = GlobalKey();
  final _viewport = GlobalKey();
  final _scroll = ScrollController();
  final _feedbackVisible = ValueNotifier(false);
  late final Ticker _ticker;
  String? _dragId;
  List<Indicator>? _dragDraft;
  String? _dragName;
  IndicatorPeriod? _dragPeriod;
  Offset? _pointer;
  int? _pointerId;
  IndicatorInsertion? _insertion;
  int? _destination;
  Rect? _mark;
  Duration? _lastTick;
  bool _confirming = false;
  PanelEditorViewModel get model => widget.model;

  FocusNode _node(String id, _Control control) =>
      _nodes.putIfAbsent((id, control), FocusNode.new);
  GlobalKey _key(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_scrollTick);
    model.addListener(_draftChanged);
  }

  @override
  void dispose() {
    model.removeListener(_draftChanged);
    FocusManager.instance.removeEarlyKeyEventHandler(_dragKey);
    _ticker.dispose();
    _scroll.dispose();
    _feedbackVisible.value = false;
    _feedbackVisible.dispose();
    _name.dispose();
    _add.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _close() async {
    if (_dragId != null) {
      _cancelDrag();
      return;
    }
    if (model.busy || _confirming) return;
    _confirming = true;
    final close = await confirmTrackingDiscard(context, model.dirty);
    _confirming = false;
    if (close && mounted) Navigator.of(context).pop();
  }

  void _draftChanged() {
    if (_dragId != null &&
        (model.busy ||
            !identical(_dragDraft, model.indicators) ||
            _dragName != model.name ||
            _dragPeriod != model.period)) {
      _cancelDrag();
    }
  }

  // A tooltip open under the pointer takes Escape before the shortcuts do.
  KeyEventResult _dragKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    _cancelDrag();
    return KeyEventResult.handled;
  }

  void _cancelDrag() {
    if (_dragId == null) return;
    FocusManager.instance.removeEarlyKeyEventHandler(_dragKey);
    _ticker.stop();
    _lastTick = null;
    _feedbackVisible.value = false;
    setState(() {
      _dragId = null;
      _insertion = null;
      _destination = null;
      _mark = null;
    });
  }

  Rect? _rect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _startDrag(String id) {
    if (model.busy || _dragId != null) return;
    _dragDraft = model.indicators;
    _dragName = model.name;
    _dragPeriod = model.period;
    _feedbackVisible.value = true;
    setState(() => _dragId = id);
    FocusManager.instance.addEarlyKeyEventHandler(_dragKey);
    _ticker.start();
    _updateTarget();
  }

  void _updateTarget() {
    if (_dragId == null || _pointer == null) return;
    final grid = _rect(_grid);
    final viewport = _rect(_viewport);
    final rects = [for (final item in model.indicators) _rect(_key(item.id))];
    IndicatorInsertion? insertion;
    int? destination;
    Rect? mark;
    if (grid != null && viewport != null && rects.every((r) => r != null)) {
      final pointer = _pointer!;
      final hit = Rect.fromLTRB(
        grid.left,
        math.max(grid.top, viewport.top),
        grid.right,
        math.min(_rect(_addTileKey)?.top ?? grid.bottom, viewport.bottom),
      );
      if (hit.contains(pointer)) {
        final tiles = rects.cast<Rect>();
        insertion = indicatorInsertion(pointer, tiles);
        destination = indicatorDropIndex(
          pointer,
          tiles,
          model.indicators.indexWhere((item) => item.id == _dragId),
        );
        if (insertion != null) {
          final tile = tiles[insertion.tile].shift(-grid.topLeft);
          mark = insertion.vertical
              ? Rect.fromLTWH(
                  (insertion.after ? tile.right : tile.left) - 1.5,
                  tile.top,
                  3,
                  tile.height,
                )
              : Rect.fromLTWH(
                  tile.left,
                  (insertion.after ? tile.bottom : tile.top) - 1.5,
                  tile.width,
                  3,
                );
        }
      }
    }
    if (insertion != _insertion ||
        destination != _destination ||
        mark != _mark) {
      setState(() {
        _insertion = insertion;
        _destination = destination;
        _mark = mark;
      });
    }
  }

  void _scrollTick(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    final viewport = _rect(_viewport);
    if (previous == null ||
        viewport == null ||
        _pointer == null ||
        !_scroll.hasClients) {
      return;
    }
    final y = _pointer!.dy;
    final double speed;
    if (y < viewport.top + 64 && y >= viewport.top - 64) {
      speed = -600 * ((viewport.top + 64 - y) / 64).clamp(0, 1);
    } else if (y > viewport.bottom - 64 && y <= viewport.bottom + 64) {
      speed = 600 * ((y - viewport.bottom + 64) / 64).clamp(0, 1);
    } else {
      speed = 0;
    }
    final position = _scroll.position;
    final next =
        (position.pixels +
                speed * (elapsed - previous).inMicroseconds / 1000000)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (next != position.pixels) {
      _scroll.jumpTo(next);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateTarget();
      });
    }
  }

  void _finishDrag(String id) {
    if (_dragId != id) return;
    _updateTarget();
    final from = model.indicators.indexWhere((item) => item.id == id);
    final valid = _insertion != null;
    final to = _destination;
    _cancelDrag();
    if (from < 0 || !valid) return;
    if (to != null) model.move(from, to);
    _restore(id, _Control.menu, announce: true);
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
        canPop: _dragId == null && !model.busy && !model.dirty,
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
                              child: SizedBox(
                                key: _viewport,
                                child: SingleChildScrollView(
                                  controller: _scroll,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: _body(strings, wide: wide),
                                ),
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
              Stack(
                key: _grid,
                clipBehavior: Clip.none,
                children: [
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
                  if (_mark case final mark?)
                    Positioned.fromRect(
                      rect: mark,
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: ActivityPalette.of(context).primary,
                        ),
                      ),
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
    key: _addTileKey,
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
    final handle = IndicatorDragHandle(
      label: strings.dragNamed(title),
      enabled: !model.busy && (_dragId == null || _dragId == indicator.id),
      feedback: ValueListenableBuilder<bool>(
        valueListenable: _feedbackVisible,
        builder: (context, visible, _) => visible
            ? IndicatorDragFeedback(
                title: title,
                reading: reading,
                width: math.min(320, _rect(_key(indicator.id))?.width ?? 240),
              )
            : const SizedBox.shrink(),
      ),
      onPointerDown: (event) {
        if (_dragId == null) {
          _pointer = event.position;
          _pointerId = event.pointer;
        }
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointerId) _cancelDrag();
      },
      onStart: () => _startDrag(indicator.id),
      onUpdate: (details) {
        if (_dragId == indicator.id) {
          _pointer = details.globalPosition;
          _updateTarget();
        }
      },
      onEnd: (_, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _finishDrag(indicator.id);
        });
      },
    );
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
      child: Opacity(
        opacity: _dragId == indicator.id ? .45 : 1,
        child: reading == null
            ? Card(
                child: Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 40),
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
                    Positioned(top: 4, left: 4, child: handle),
                  ],
                ),
              )
            : IndicatorTile(
                key: ValueKey(indicator.id),
                reading: reading,
                title: title,
                footer: controls,
                menu: menu,
                leading: handle,
              ),
      ),
    );
  }
}
