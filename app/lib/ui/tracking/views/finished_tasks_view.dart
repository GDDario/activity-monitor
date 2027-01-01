import 'dart:async';
import 'dart:math';
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/lasting_context.dart';
import 'package:app/ui/core/widgets/named_values.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';
import 'package:app/ui/tracking/views/tracking_page_state.dart';
import 'package:app/ui/tracking/widgets/task_history_table.dart';

String _day(BuildContext context, TrackingStrings l, DateTime? at) => at == null
    ? l.text('noActivity')
    : MaterialLocalizations.of(context).formatShortDate(at.toLocal());

/// The finished tasks with the selected one beside the list (REQ-DSK-017).
class FinishedTasksView extends ConsumerStatefulWidget {
  const FinishedTasksView({super.key});

  @override
  ConsumerState<FinishedTasksView> createState() => _FinishedTasksViewState();
}

class _FinishedTasksViewState extends ConsumerState<FinishedTasksView>
    with TrackingPageState {
  String? _selected;
  int _index = 0;

  /// How often the list was read; the pane reads its task again with it.
  int _reads = 0;

  @override
  Future<void> read(TrackingViewModel model) async {
    await model.loadFinished();
    _reads++;
  }

  /// A selection that left the list moves to the task in its place.
  @override
  void sync() {
    final tasks = model!.finished;
    var index = tasks.indexWhere((t) => t.id == _selected);
    if (index < 0) index = min(_index, tasks.length - 1);
    _index = max(index, 0);
    _selected = index < 0 ? null : tasks[index].id;
  }

  void _select(String id) => setState(() {
    _selected = id;
    sync();
  });

  Future<void> _openDetails(String id) async {
    await openTaskTracking(context, ref, id);
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(taskChangesProvider, (_, change) {
      change.whenData((_) => unawaited(reload()));
    });
    final l = TrackingStrings.of(context);
    return ApplicationShell(
      destination: AppDestination.finishedTasks,
      phrase: l.text('finishedPhrase'),
      fillsBody: true,
      child: ListenableBuilder(
        listenable: Listenable.merge([model]),
        builder: (context, _) {
          if (pending(context, l.text('finishedUnavailable'))
              case final pending?) {
            return pending;
          }
          final task = model!.finished
              .where((t) => t.id == _selected)
              .firstOrNull;
          return SplitView(
            widths: SplitWidths.standard,
            list: (context, hasRoom) => SingleChildScrollView(
              key: const PageStorageKey('finished-tasks'),
              primary: false,
              padding: isWideWindow(context)
                  ? const EdgeInsets.fromLTRB(32, 24, 32, 40)
                  : const EdgeInsets.all(20),
              child: _list(context, l, hasRoom),
            ),
            details: task == null
                ? null
                : _FinishedPane(
                    key: ValueKey(task.id),
                    task: task,
                    reads: _reads,
                    onOpen: () => _openDetails(task.id),
                    onReopened: reload,
                  ),
          );
        },
      ),
    );
  }

  Widget _list(BuildContext context, TrackingStrings l, bool hasRoom) {
    final model = this.model!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isWideWindow(context)) ...[
          ScreenTitleBar(
            title: l.text('finished'),
            phrase: l.text('finishedPhrase'),
          ),
          const SizedBox(height: 16),
        ],
        if (model.failure != null) ...[
          Text(l.text('finishedUnavailable')),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: retry(context),
          ),
        ],
        if (model.finished.isEmpty)
          Text(l.tr('No finished tasks.', 'Nenhuma tarefa finalizada.'))
        else
          _FinishedTable(
            tasks: model.finished,
            selected: hasRoom ? _selected : null,
            selectable: hasRoom,
            onTap: (task) {
              _select(task.id);
              if (!hasRoom) unawaited(_openDetails(task.id));
            },
          ),
      ],
    );
  }
}

/// Title, type and last activity; without room for columns, the last two are
/// said under the title.
class _FinishedTable extends StatelessWidget {
  const _FinishedTable({
    required this.tasks,
    required this.selected,
    required this.selectable,
    required this.onTap,
  });
  final List<FinishedTask> tasks;
  final String? selected;
  final bool selectable;
  final ValueChanged<FinishedTask> onTap;

  static const _flex = [44, 24, 32];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final l = TrackingStrings.of(context);
      final palette = ActivityPalette.of(context);
      final theme = Theme.of(context).textTheme;
      final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
      final columns = constraints.maxWidth >= 440 * scale;
      final line = BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      );
      Widget cell(int column, Widget child, {bool header = false}) => Expanded(
        flex: _flex[column],
        child: Semantics(
          role: header ? SemanticsRole.columnHeader : SemanticsRole.cell,
          container: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: child,
          ),
        ),
      );
      final heading = theme.labelMedium?.copyWith(color: palette.subtleText);
      final value = theme.bodyMedium?.copyWith(color: palette.mutedInk);
      return Semantics(
        role: SemanticsRole.table,
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: line,
              child: Semantics(
                role: SemanticsRole.row,
                container: true,
                explicitChildNodes: true,
                child: Row(
                  children: [
                    const SizedBox(width: 3),
                    for (final (i, name) in [
                      l.text('taskColumn'),
                      l.text('type'),
                      l.text('lastActivity'),
                    ].indexed)
                      if (i == 0 || columns)
                        cell(i, Text(name, style: heading), header: true),
                  ],
                ),
              ),
            ),
            for (final task in tasks)
              Semantics(
                key: ValueKey('finished-row-${task.id}'),
                role: SemanticsRole.row,
                container: true,
                explicitChildNodes: true,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  // The whole row answers the pointer; the title is its button.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => onTap(task),
                    child: Material(
                      color: task.id == selected
                          ? palette.selectedBadge.withValues(alpha: .6)
                          : Colors.transparent,
                      child: DecoratedBox(
                        decoration: line,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Row(
                            children: [
                              // Marks the selection by more than the row's color.
                              Container(
                                width: 3,
                                height: 40,
                                color: task.id == selected
                                    ? palette.primary
                                    : Colors.transparent,
                              ),
                              cell(
                                0,
                                MergeSemantics(
                                  child: Semantics(
                                    button: true,
                                    selected: selectable
                                        ? task.id == selected
                                        : null,
                                    child: InkWell(
                                      onTap: () => onTap(task),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 40,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              task.title,
                                              style: theme.bodyMedium?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (!columns)
                                              Text(
                                                '${l.type(task.type)}, ${_day(context, l, task.lastActivity)}',
                                                style: value,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (columns) ...[
                                cell(1, Text(l.type(task.type), style: value)),
                                cell(
                                  2,
                                  Text(
                                    _day(context, l, task.lastActivity),
                                    style: value,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Owns the ViewModel of one selected task.
class _FinishedPane extends ConsumerStatefulWidget {
  const _FinishedPane({
    super.key,
    required this.task,
    required this.reads,
    required this.onOpen,
    required this.onReopened,
  });
  final FinishedTask task;
  final int reads;
  final VoidCallback onOpen, onReopened;

  @override
  ConsumerState<_FinishedPane> createState() => _FinishedPaneState();
}

class _FinishedPaneState extends ConsumerState<_FinishedPane> {
  TrackingViewModel? _model;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_create());
  }

  Future<void> _create() async {
    if (_failed) setState(() => _failed = false);
    try {
      final model = await ref.read(trackingFactoryProvider)();
      if (!mounted) return model.dispose();
      setState(() => _model = model);
      await model.load(widget.task.id);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(_FinishedPane old) {
    super.didUpdateWidget(old);
    if (old.reads != widget.reads) unawaited(_model?.refresh());
  }

  @override
  void dispose() {
    _model?.dispose();
    super.dispose();
  }

  Future<void> _reopen() async {
    final model = _model!;
    final lasting = lastingContext(context);
    if (!await confirmLifecycle(context, finished: true)) return;
    if (!mounted) {
      // Narrowing the window took the pane, and its model, away.
      if (lasting.mounted) await reopenTask(lasting, widget.task.id);
      return;
    }
    await model.lifecycle(finish: false);
    if (mounted && model.failure == null) widget.onReopened();
  }

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context);
    return Semantics(
      key: const ValueKey('finished-pane'),
      container: true,
      explicitChildNodes: true,
      label: l.text('details'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
        child: ListenableBuilder(
          listenable: Listenable.merge([_model]),
          builder: (context, _) => _content(context, l),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, TrackingStrings l) {
    final model = _model, detail = model?.detail;
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final progress = model?.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        Semantics(
          header: true,
          child: Text(
            detail?.title ?? widget.task.title,
            style: theme.headlineMedium?.copyWith(color: palette.primary),
          ),
        ),
        if (_failed || model?.failure != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                detail == null
                    ? l.text('finishedUnavailable')
                    : l.error(model!.failure),
              ),
              TextButton.icon(
                onPressed: model == null
                    ? _create
                    : () => model.load(widget.task.id),
                icon: const Icon(Icons.refresh),
                label: Text(l.text('retry')),
              ),
            ],
          )
        else if (detail == null || model!.busy)
          const LinearProgressIndicator(),
        if (detail != null) ...[
          NamedValues(
            nameWidth: 108,
            values: [
              (l.text('type'), l.type(detail.setup.type)),
              if (progress != null)
                (
                  l.text('progressValue'),
                  _amounts(l, detail.setup, progress.done, progress.total),
                ),
              (
                l.text('lastActivity'),
                _day(context, l, widget.task.lastActivity),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: widget.onOpen,
                child: Text(l.text('openDetails')),
              ),
              OutlinedButton(
                onPressed: model!.busy ? null : _reopen,
                child: Text(l.text('reopen')),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(l.text('history'), style: theme.titleSmall),
              ),
              if (detail.logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l.text('empty')),
                ),
              for (final log in detail.logs.reversed) _log(context, l, log),
            ],
          ),
        ],
      ],
    );
  }

  String _amounts(
    TrackingStrings l,
    TrackingSetup setup,
    double done,
    double total,
  ) {
    final unit = setup.type.fields
        .where((f) => f.id == mainMetricId(setup))
        .firstOrNull
        ?.measuredUnit;
    String value(double v) => trackingValueText(l, v, unit: unit);
    return '${value(done)} / ${value(total)}';
  }

  Widget _log(BuildContext context, TrackingStrings l, ActivityLog log) {
    final palette = ActivityPalette.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.border)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(_day(context, l, log.recordedAt)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final field in log.type.fields.where(
                  (f) => log.values.containsKey(f.id),
                ))
                  Text(
                    '${l.field(field, builtin: log.type.builtin)}: ${trackingValueText(l, log.values[field.id], builtin: log.type.builtin && field.kind == FieldKind.choice, unit: field.measuredUnit)}',
                    style: TextStyle(color: palette.mutedInk),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
