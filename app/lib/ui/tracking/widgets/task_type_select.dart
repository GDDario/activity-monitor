import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/tracking/tracking_strings.dart';

/// One type at the first level, or a heading with its types.
typedef TaskTypeNode = ({String? heading, List<TaskType> types});

/// [types] as the rows of the tree: in catalog order, each heading where its
/// first type is, and hidden types only when [current].
List<TaskTypeNode> taskTypeTree(
  List<TaskType> types, {
  required TaskType current,
  required TrackingStrings strings,
}) {
  final nodes = <TaskTypeNode>[];
  final headings = <String, List<TaskType>>{};
  for (final type in types) {
    if (type.hidden && type.id != current.id) continue;
    if (type.group == null) {
      nodes.add((heading: null, types: [type]));
      continue;
    }
    // Names are unique ignoring case, as they are read.
    final heading = strings.group(type.group);
    final siblings = headings.putIfAbsent(heading.toLowerCase(), () {
      final list = <TaskType>[];
      nodes.add((heading: heading, types: list));
      return list;
    });
    siblings.add(type);
  }
  return nodes;
}

/// Large text on a narrow window would break words, as in dialog titles.
Widget _wholeWords(BuildContext context, Widget child) =>
    MediaQuery.withClampedTextScaling(
      maxScaleFactor: MediaQuery.sizeOf(context).width < 360
          ? 1.7
          : double.infinity,
      child: child,
    );

/// The field of the task type and the tree it opens.
class TaskTypeSelect extends StatefulWidget {
  const TaskTypeSelect({
    super.key,
    required this.types,
    required this.current,
    required this.onSelected,
    required this.onCreate,
    this.enabled = true,
  });
  final List<TaskType> types;
  final TaskType current;
  final ValueChanged<TaskType> onSelected;
  final VoidCallback onCreate;
  final bool enabled;

  @override
  State<TaskTypeSelect> createState() => _TaskTypeSelectState();
}

class _TaskTypeSelectState extends State<TaskTypeSelect> {
  final _menu = MenuController();
  final _focus = FocusNode(debugLabel: 'task type');

  @override
  void didUpdateWidget(TaskTypeSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _menu.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _menu.close();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle() => _menu.isOpen ? _menu.close() : _menu.open();

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent || !widget.enabled) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown && !_menu.isOpen) {
      _menu.open();
    } else if (event.logicalKey == LogicalKeyboardKey.escape && _menu.isOpen) {
      _menu.close();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => RawMenuAnchor(
    controller: _menu,
    consumeOutsideTaps: true,
    // However it closes, the keyboard goes back to the field.
    onClose: _focus.requestFocus,
    overlayBuilder: _overlay,
    builder: (context, menu, _) => _wholeWords(
      context,
      Builder(builder: (context) => _closedField(context, menu.isOpen)),
    ),
  );

  Widget _closedField(BuildContext context, bool open) {
    final l = TrackingStrings.of(context), type = widget.current;
    final heading = type.group == null ? null : l.group(type.group);
    final onTap = widget.enabled ? _toggle : null;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, _) => Semantics(
          container: true,
          button: true,
          enabled: widget.enabled,
          focusable: widget.enabled,
          focused: _focus.hasPrimaryFocus,
          expanded: open,
          label: l.text('type'),
          value: [l.type(type), ?heading].join(', '),
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            focusNode: _focus,
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: InputDecorator(
              isFocused: _focus.hasPrimaryFocus,
              decoration: InputDecoration(
                labelText: l.text('type'),
                enabled: widget.enabled,
                prefixIcon: Icon(trackingIcon(type.icon)),
                suffixIcon: Icon(open ? Icons.expand_less : Icons.expand_more),
              ),
              child: Text.rich(
                TextSpan(
                  text: l.type(type),
                  children: [
                    if (heading != null)
                      TextSpan(
                        text: ' · $heading',
                        style: TextStyle(
                          color: ActivityPalette.of(context).mutedInk,
                        ),
                      ),
                  ],
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context, RawMenuOverlayInfo info) {
    const gap = 4.0, margin = 8.0;
    // Room for a few rows; with less on both sides, the panel covers the field.
    const room = 220.0;
    final media = MediaQuery.of(context), anchor = info.anchorRect;
    final top = media.padding.top + margin;
    final bottom =
        info.overlaySize.height -
        max(media.padding.bottom, media.viewInsets.bottom) -
        margin;
    final below = bottom - anchor.bottom - gap;
    final above = anchor.top - gap - top;
    final over = below < room && above < room;
    final under = !over && (below >= room || below >= above);
    final height = over
        ? bottom - top
        : under
        ? below
        : above;
    return Positioned(
      left: anchor.left,
      width: anchor.width,
      top: under
          ? anchor.bottom + gap
          : over
          ? top
          : null,
      bottom: under || over ? null : info.overlaySize.height - anchor.top + gap,
      child: TapRegion(
        groupId: info.tapRegionGroupId,
        consumeOutsideTaps: true,
        onTapOutside: (_) => _menu.close(),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: max(0, min(360, height))),
          child: _wholeWords(
            context,
            _TreePanel(
              types: widget.types,
              current: widget.current,
              onClose: _menu.close,
              onSelected: (type) {
                _menu.close();
                widget.onSelected(type);
              },
              onCreate: () {
                _menu.close();
                widget.onCreate();
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The open tree. It is built anew at each opening, so that only the heading of
/// the current type starts expanded.
class _TreePanel extends StatefulWidget {
  const _TreePanel({
    required this.types,
    required this.current,
    required this.onSelected,
    required this.onCreate,
    required this.onClose,
  });
  final List<TaskType> types;
  final TaskType current;
  final ValueChanged<TaskType> onSelected;
  final VoidCallback onCreate, onClose;

  @override
  State<_TreePanel> createState() => _TreePanelState();
}

class _TreePanelState extends State<_TreePanel> {
  final _scroll = ScrollController();
  final _nodes = <Object, FocusNode>{};
  final _expanded = <String>{};
  static const _create = #create;

  List<TaskTypeNode> get _tree => taskTypeTree(
    widget.types,
    current: widget.current,
    strings: TrackingStrings.of(context),
  );

  /// What the keyboard moves through: headings by name, types by identity.
  List<Object> get _rows => [
    for (final node in _tree) ...[
      ?node.heading,
      if (node.heading == null || _expanded.contains(node.heading))
        for (final type in node.types) type.id,
    ],
    _create,
  ];

  FocusNode _node(Object row) => _nodes.putIfAbsent(row, FocusNode.new);

  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    for (final node in _tree) {
      if (node.heading case final heading?
          when node.types.any((t) => t.id == widget.current.id)) {
        _expanded.add(heading);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rows = _rows, id = widget.current.id;
      final row = rows.contains(id) ? id : rows.first;
      _node(row).requestFocus();
      _reveal(row, ScrollPositionAlignmentPolicy.explicit);
    });
  }

  /// Scrolls only the panel: scrolling the editor would close it.
  void _reveal(Object row, ScrollPositionAlignmentPolicy policy) {
    final box = _node(row).context?.findRenderObject();
    if (row == _create || box == null) return;
    _scroll.position.ensureVisible(box, alignment: .5, alignmentPolicy: policy);
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _toggle(String heading) {
    // A collapsed row must not take the keyboard with it.
    _node(heading).requestFocus();
    setState(() {
      if (!_expanded.remove(heading)) _expanded.add(heading);
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final rows = _rows;
    final at = rows.indexWhere((row) => _nodes[row]?.hasPrimaryFocus ?? false);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.tab) {
      widget.onClose();
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final down = key == LogicalKeyboardKey.arrowDown;
      final row = rows[(at + (down ? 1 : -1)).clamp(0, rows.length - 1)];
      _node(row).requestFocus();
      _reveal(
        row,
        down
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      final row = at < 0 ? null : rows[at];
      if (row is String &&
          _tree.any((n) => n.heading == row) &&
          _expanded.contains(row) == (key == LogicalKeyboardKey.arrowLeft)) {
        _toggle(row);
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context);
    final palette = ActivityPalette.of(context);
    final panel = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: Material(
        key: const ValueKey('task-type-panel'),
        color: palette.surface,
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Scrollbar(
                controller: _scroll,
                // Shows that there are more types than those in sight.
                thumbVisibility: true,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    // Ink of its own, so that tints are clipped with the rows.
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final node in _tree)
                            if (node.heading case final heading?) ...[
                              _headingRow(heading),
                              if (_expanded.contains(heading))
                                Container(
                                  margin: const EdgeInsetsDirectional.only(
                                    start: 23,
                                  ),
                                  decoration: BoxDecoration(
                                    border: BorderDirectional(
                                      start: BorderSide(color: palette.border),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final type in node.types)
                                        _typeRow(type),
                                    ],
                                  ),
                                ),
                            ] else
                              _typeRow(node.types.single),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            MergeSemantics(
              child: Semantics(
                button: true,
                child: _row(
                  _create,
                  onTap: widget.onCreate,
                  icon: Icons.add,
                  label: l.text('createTaskType'),
                  style: TextStyle(
                    color: palette.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // Under a Router, the system Back comes here before it reaches the editor.
    if (Router.maybeOf(context)?.backButtonDispatcher == null) return panel;
    return BackButtonListener(
      onBackButtonPressed: () async {
        widget.onClose();
        return true;
      },
      child: panel,
    );
  }

  Widget _headingRow(String heading) {
    final expanded = _expanded.contains(heading);
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: expanded,
        child: _row(
          heading,
          onTap: () => _toggle(heading),
          icon: expanded ? Icons.expand_more : Icons.chevron_right,
          label: heading,
          style: TextStyle(
            color: ActivityPalette.of(context).mutedInk,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _typeRow(TaskType type) {
    final current = type.id == widget.current.id;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: current,
        child: _row(
          type.id,
          onTap: () => widget.onSelected(type),
          icon: trackingIcon(type.icon),
          label: TrackingStrings.of(context).type(type),
          current: current,
          style: current ? const TextStyle(fontWeight: FontWeight.w700) : null,
        ),
      ),
    );
  }

  Widget _row(
    Object row, {
    required VoidCallback onTap,
    required IconData icon,
    required String label,
    TextStyle? style,
    bool current = false,
  }) {
    final palette = ActivityPalette.of(context);
    return Ink(
      color: current ? palette.selectedBadge : null,
      child: InkWell(
        focusNode: _node(row),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: isWideWindow(context) ? 40 : 48,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              spacing: 12,
              children: [
                Icon(icon, size: 20, color: style?.color),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.merge(style),
                  ),
                ),
                if (current) const Icon(Icons.check, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
