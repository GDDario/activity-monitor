import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/flush_text_button.dart';
import 'package:app/ui/core/widgets/named_values.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/activity_log_view.dart';
import 'package:app/ui/tracking/widgets/metric_chart.dart';
import 'package:app/ui/tracking/widgets/task_history_table.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

/// Where task details shown as a page belong, and how the sidebar leaves them.
typedef TaskDetailsPage = ({AppDestination destination, VoidCallback leave});

/// An action on the opened occurrence, run with the context showing it.
typedef TaskDetailsCompletion = ({
  String label,
  Future<void> Function(BuildContext context) run,
});

/// Asks before a task is finished, or reopened when [finished].
Future<bool> confirmLifecycle(BuildContext context, {required bool finished}) {
  final l = TrackingStrings.of(context), wide = isWideWindow(context);
  return confirm(
    context,
    title: !wide
        ? l.text(finished ? 'reopen' : 'finish')
        : finished
        ? l.tr('Reopen this task?', 'Reabrir esta tarefa?')
        : l.tr('Finish this task?', 'Finalizar esta tarefa?'),
    body: l.tr(
      'Your activity history will be preserved. This changes future occurrences.',
      'Seu histórico será preservado. Esta ação altera ocorrências futuras.',
    ),
    cancel: l.text('cancel'),
    action: !wide ? l.text('save') : l.text(finished ? 'reopen' : 'finish'),
  );
}

/// Task details: a dialog, or with [page] a page of its own.
class TaskTrackingView extends StatefulWidget {
  const TaskTrackingView({
    super.key,
    required this.model,
    this.onEdit,
    this.completion,
    this.page,
    this.onFocus,
    this.aggregate,
    this.goals,
  });
  final TrackingViewModel model;
  final VoidCallback? onEdit;
  final TaskDetailsCompletion? completion;
  final TaskDetailsPage? page;
  final VoidCallback? onFocus;
  final TaskAggregate? aggregate;

  /// What the task contributes to.
  final Widget? goals;
  @override
  State<TaskTrackingView> createState() => _TaskTrackingViewState();
}

class _TaskTrackingViewState extends State<TaskTrackingView> {
  final Map<String, MetricSummary> summaries = {};
  TrackingViewModel get model => widget.model;
  // Keeps the goals while they move between the side column and the list.
  final _goals = GlobalKey();

  /// Leaves the details, unless something else already did.
  void _close() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
      Navigator.pop(context);
    }
  }

  Future<void> record([ActivityLog? log]) async {
    final editor = LogEditorModel(model, original: log);
    try {
      await model.holding(
        () => showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ActivityLogView(model: editor),
        ),
      );
    } finally {
      editor.dispose();
    }
    if (mounted) await model.load(model.detail!.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TrackingStrings.of(context), d = model.detail;
      final page = widget.page;
      if (page == null) {
        return TrackingSurface(
          title: d?.title ?? l.text('details'),
          kicker: d == null ? null : _kicker(context, l, d.setup.type),
          subtitle: _schedule(context),
          busy: model.busy,
          onClose: () => Navigator.pop(context),
          footer: _footer(context, l),
          child: _content(context, l),
        );
      }
      return PopScope(
        canPop: !model.busy,
        child: isWideWindow(context)
            ? _widePage(context, l, page)
            : _narrowPage(context, l),
      );
    },
  );

  void _edit() {
    Navigator.pop(context);
    widget.onEdit!();
  }

  void _focus() {
    Navigator.pop(context);
    widget.onFocus!();
  }

  bool get _offersFocus =>
      widget.onFocus != null && model.detail?.setup.finished != true;

  Widget _footer(BuildContext context, TrackingStrings l) => Wrap(
    spacing: 12,
    runSpacing: 8,
    alignment: WrapAlignment.end,
    children: [
      if (widget.onEdit != null)
        TextButton.icon(
          onPressed: model.busy ? null : _edit,
          icon: const Icon(Icons.edit_outlined),
          label: Text(l.text('edit')),
        ),
      if (widget.completion case final completion?)
        TextButton(
          onPressed: () => completion.run(context),
          child: Text(completion.label),
        ),
      if (model.detail != null)
        FilledButton.icon(
          onPressed: model.busy ? null : () => record(),
          icon: const Icon(Icons.add),
          label: Text(l.text('record')),
        ),
    ],
  );

  Widget _back(BuildContext context) => IconButton(
    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onPressed: model.busy ? null : () => Navigator.maybePop(context),
    icon: const Icon(Icons.chevron_left),
  );

  /// The page in a window narrowed below the desktop layout.
  Widget _narrowPage(BuildContext context, TrackingStrings l) {
    final d = model.detail, theme = Theme.of(context).textTheme;
    final subtitle = _schedule(context);
    return Scaffold(
      appBar: AppBar(
        leading: _back(context),
        title: Text(d?.title ?? l.text('details')),
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: model.busy,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (d != null)
                  Text(
                    _kicker(context, l, d.setup.type),
                    style: theme.labelMedium,
                  ),
                if (subtitle != null) Text(subtitle, style: theme.bodySmall),
                const SizedBox(height: 16),
                _content(context, l),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: _footer(context, l),
        ),
      ),
    );
  }

  /// Task details in a single column, as the dialog shows them.
  Widget _content(BuildContext context, TrackingStrings l) {
    final d = model.detail, progress = model.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._status(context, l),
        if (_offersFocus) _focusCard(context),
        ..._steps(context),
        if (d != null) ...[
          Row(
            children: [
              Icon(
                trackingIcon(d.setup.type.icon),
                color: ActivityPalette.of(context).primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l.type(d.setup.type),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (progress != null)
            _section(context, _progress(context, l, progress)),
          if (d.setup.finishDate case final date?)
            Text('${l.text('finishDate')}: ${_day(context, date)}'),
          for (final (name, value) in _setupValues(l, d.setup))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('$name: $value'),
            ),
          if (d.setup.history.isNotEmpty) _previousSetups(l, d.setup),
          for (final m in model.metrics)
            _section(context, _metric(context, l, m)),
          if (widget.goals case final goals?) ...[
            const SizedBox(height: 20),
            goals,
          ],
          const SizedBox(height: 20),
          Text(
            l.text('history'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          if (d.logs.isEmpty) Text(l.text('empty')),
          for (final log in d.logs.reversed) _logCard(context, l, log),
          const SizedBox(height: 20),
          _lifecycleButton(context, l),
        ],
      ],
    );
  }

  Widget _widePage(
    BuildContext context,
    TrackingStrings l,
    TaskDetailsPage page,
  ) {
    final d = model.detail, palette = ActivityPalette.of(context);
    return ApplicationShell(
      destination: page.destination,
      leave: page.leave,
      leading: _back(context),
      title: d?.title ?? l.text('details'),
      phrase: d == null ? null : _phrase(context, l, d.setup.type),
      headerActions: [
        if (widget.onEdit != null)
          OutlinedButton(
            onPressed: model.busy ? null : _edit,
            child: Text(l.text('edit')),
          ),
        if (widget.completion case final completion?)
          OutlinedButton(
            onPressed: model.busy ? null : () => completion.run(context),
            child: Text(completion.label),
          ),
        if (_offersFocus)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.selectedBadge,
              foregroundColor: palette.badgeInk,
            ),
            onPressed: model.busy ? null : _focus,
            child: Text(FocusStrings.of(context).startFocus),
          ),
      ],
      primaryAction: PrimaryAction(
        label: l.text('record'),
        onPressed: d == null || model.busy ? null : () => record(),
      ),
      fillsBody: true,
      child: AbsorbPointer(
        absorbing: model.busy,
        child: SplitView(
          widths: SplitWidths.standard,
          list: (context, hasRoom) => SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._status(context, l),
                ..._steps(context),
                if (d != null) ...[
                  if ([
                        if (model.progress case final progress?)
                          _progress(context, l, progress, large: true),
                        if (_mainMetric case final main?)
                          _metric(context, l, main, large: true),
                      ]
                      case final figures when figures.isNotEmpty) ...[
                    _blocks(figures),
                    const SizedBox(height: 24),
                  ],
                  _heading(context, l.text('history')),
                  const SizedBox(height: 8),
                  if (d.logs.isEmpty)
                    Text(l.text('empty'))
                  else
                    TaskHistoryTable(
                      logs: d.logs.reversed.toList(),
                      typeId: d.setup.type.id,
                      onEdit: record,
                      onDelete: _delete,
                    ),
                  // The other metrics follow the history, which is used more.
                  if (_otherMetrics case final others
                      when others.isNotEmpty) ...[
                    const SizedBox(height: 32),
                    _blocks([
                      for (final m in others)
                        _metric(context, l, m, large: true),
                    ]),
                  ],
                  if (!hasRoom) ...[
                    const SizedBox(height: 32),
                    _side(context, l, d.setup),
                  ],
                ],
              ],
            ),
          ),
          details: d == null
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
                  child: _side(context, l, d.setup),
                ),
        ),
      ),
    );
  }

  List<Widget> _status(BuildContext context, TrackingStrings l) => [
    LoadingRegion(
      loading: model.busy,
      label: l.tr('Loading…', 'Carregando…'),
      placeholder: const QuietThread(),
      child: const SizedBox.shrink(),
    ),
    if (model.failure != null) ...[
      Text(l.error(model.failure)),
      TextButton(
        onPressed: model.detail == null
            ? null
            : () => model.load(model.detail!.id),
        child: Text(l.text('reload')),
      ),
    ],
  ];

  Widget _heading(BuildContext context, String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(color: ActivityPalette.of(context).primary),
    ),
  );

  /// The metric progress is measured by, else the first with values.
  TrackingMetric? get _mainMetric {
    final metrics = model.metrics;
    final id = mainMetricId(model.detail!.setup);
    return metrics.where((m) => m.id == id).firstOrNull ??
        metrics.where((m) => m.points.isNotEmpty).firstOrNull ??
        metrics.firstOrNull;
  }

  List<TrackingMetric> get _otherMetrics {
    final main = _mainMetric?.id;
    return [
      for (final m in model.metrics)
        if (m.id != main) m,
    ];
  }

  /// Blocks side by side where they fit.
  Widget _blocks(List<Widget> blocks) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        const gap = 48.0;
        final two = constraints.maxWidth >= 560 * scale + gap;
        return Wrap(
          spacing: gap,
          runSpacing: 24,
          children: [
            for (final block in blocks)
              SizedBox(
                width: two
                    ? (constraints.maxWidth - gap) / 2
                    : constraints.maxWidth,
                child: block,
              ),
          ],
        );
      },
    );
  }

  Widget _progress(
    BuildContext context,
    TrackingStrings l,
    TrackingProgress progress, {
    bool large = false,
  }) {
    final theme = Theme.of(context).textTheme;
    // The page reads durations as hours and minutes; the dialog keeps units.
    final unit = large ? _mainMetric?.unit : null;
    String value(double v) => trackingValueText(l, v, unit: unit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large)
          _heading(context, l.text('metrics'))
        else
          Text(l.text('metrics'), style: theme.titleLarge),
        const SizedBox(height: 12),
        Text(
          '${value(progress.done)} / ${value(progress.total)}',
          style: large ? theme.displayLarge : theme.headlineMedium,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: progress.fraction,
          minHeight: large ? 8 : null,
          borderRadius: large ? BorderRadius.circular(4) : null,
          semanticsLabel: l.text('metrics'),
        ),
        const SizedBox(height: 12),
        Text(
          l.tr(
            '${value(progress.remaining)} remaining',
            '${value(progress.remaining)} restantes',
          ),
        ),
        if (progress.pace != null)
          Text(
            l.tr(
              'About ${value(progress.pace!)} per day',
              'Cerca de ${value(progress.pace!)} por dia',
            ),
          ),
        if (progress.overdue)
          Text(
            l.tr(
              'Your target date has passed. Adjust it whenever you need.',
              'Sua data desejada passou. Ajuste quando precisar.',
            ),
          ),
      ],
    );
  }

  /// Setup, goals and the task's lifecycle.
  Widget _side(BuildContext context, TrackingStrings l, TrackingSetup setup) {
    final tasks = TaskLocalizations.of(context);
    final aggregate = widget.aggregate;
    final reminder = aggregate?.occurrence.reminder.minutesBefore;
    final main = setup.type.fields
        .where((f) => f.id == setup.mainMetric)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            _heading(context, l.text('setup')),
            NamedValues(
              nameWidth: 108,
              values: [
                (l.text('type'), l.type(setup.type)),
                ..._setupValues(l, setup, readable: true),
                if (main != null)
                  (
                    l.text('mainMetric'),
                    l.field(main, builtin: setup.type.builtin),
                  ),
                if (setup.target case final target?)
                  (
                    l.text('target'),
                    trackingValueText(l, target, unit: main?.unit),
                  ),
                if (setup.finishDate case final date?)
                  (l.text('finishDate'), _day(context, date)),
                if (aggregate != null)
                  (
                    tasks.text('companions'),
                    aggregate.task.participants.isEmpty
                        ? tasks.text('justYou')
                        : [for (final p in aggregate.task.participants) p.name]
                              .join(', '),
                  ),
                if (reminder != null)
                  (tasks.text('reminder'), tasks.reminder(reminder)),
              ],
            ),
            if (setup.history.isNotEmpty)
              _previousSetups(l, setup, readable: true),
          ],
        ),
        if (widget.goals case final goals?)
          KeyedSubtree(key: _goals, child: goals),
        FlushTextButton(
          child: _lifecycleButton(
            context,
            l,
            color: ActivityPalette.of(context).highInk,
          ),
        ),
      ],
    );
  }

  List<(String, String)> _setupValues(
    TrackingStrings l,
    TrackingSetup setup, {
    bool readable = false,
  }) => [
    for (final f in setup.type.fields.where(
      (f) => f.scope == FieldScope.setup && setup.values.containsKey(f.id),
    ))
      (
        l.field(f, builtin: setup.type.builtin),
        trackingValueText(
          l,
          setup.values[f.id],
          builtin: setup.type.builtin && f.kind == FieldKind.choice,
          unit: readable ? f.unit : null,
        ),
      ),
  ];

  Widget _previousSetups(
    TrackingStrings l,
    TrackingSetup setup, {
    bool readable = false,
  }) => ExpansionTile(
    title: Text(l.tr('Previous setup values', 'Configurações anteriores')),
    children: [
      for (final h in setup.history)
        ListTile(
          title: Text(l.type(h.type)),
          subtitle: Text(
            [
              for (final (name, value) in _setupValues(
                l,
                h,
                readable: readable,
              ))
                '$name: $value',
            ].join('\n'),
          ),
        ),
    ],
  );

  Widget _logCard(
    BuildContext context,
    TrackingStrings l,
    ActivityLog log,
  ) => _section(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          activityDate(context, log),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(l.type(log.type)),
        for (final f in log.type.fields.where(
          (f) => log.values.containsKey(f.id),
        ))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${l.field(f, builtin: log.type.builtin)}: ${trackingValueText(l, log.values[f.id], builtin: log.type.builtin && f.kind == FieldKind.choice)}',
            ),
          ),
        Wrap(
          children: [
            IconButton(
              tooltip: l.text('edit'),
              onPressed: () => record(log),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: l.text('delete'),
              onPressed: () => _delete(log),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ],
    ),
  );

  Future<void> _delete(ActivityLog log) async {
    final l = TrackingStrings.of(context), wide = isWideWindow(context);
    final yes = await confirm(
      context,
      title: l.tr('Delete this activity?', 'Excluir esta atividade?'),
      body: wide
          ? l.tr(
              'This session is removed from the task’s history.',
              'Este registro será removido do histórico da tarefa.',
            )
          : null,
      cancel: l.text('cancel'),
      action: wide
          ? l.tr('Delete activity', 'Excluir atividade')
          : l.text('delete'),
    );
    if (yes) await model.deleteLog(log);
  }

  Widget _lifecycleButton(
    BuildContext context,
    TrackingStrings l, {
    Color? color,
  }) {
    final finished = model.detail!.setup.finished;
    return TextButton.icon(
      style: color == null
          ? null
          : TextButton.styleFrom(foregroundColor: color),
      onPressed: () async {
        if (await confirmLifecycle(context, finished: finished)) {
          await model.lifecycle(finish: !finished);
          if (model.failure == null) _close();
        }
      },
      icon: Icon(finished ? Icons.replay : Icons.flag_outlined),
      label: Text(l.text(finished ? 'reopen' : 'finish')),
    );
  }

  String _phrase(BuildContext context, TrackingStrings l, TaskType type) {
    final cadence = widget.aggregate?.task.schedule.cadence;
    final what = [
      l.type(type),
      if (cadence != null) TaskLocalizations.of(context).text(cadence.name),
    ].join(', ');
    final occurrence = widget.aggregate?.occurrence;
    if (occurrence == null) return what;
    final date = occurrence.effectiveDate, window = occurrence.timeWindow;
    final now = model.clock().toLocal();
    final day = date == LocalDate(now.year, now.month, now.day)
        ? l.tr('Today', 'Hoje')
        : _day(context, date);
    if (window == null) return '$what. $day';
    String time(int minute) =>
        TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);
    final start = time(window.startMinute), end = time(window.endMinute);
    return '$what. $day, ${l.tr('$start to $end', '$start às $end')}';
  }

  String _day(BuildContext context, LocalDate date) =>
      MaterialLocalizations.of(context)
          .formatMediumDate(DateTime(date.year, date.month, date.day));

  String _kicker(BuildContext context, TrackingStrings l, TaskType type) {
    final cadence = widget.aggregate?.task.schedule.cadence;
    return [
      l.type(type),
      if (cadence != null) TaskLocalizations.of(context).text(cadence.name),
    ].join(' · ').toUpperCase();
  }

  String? _schedule(BuildContext context) {
    final occurrence = widget.aggregate?.occurrence;
    if (occurrence == null) return null;
    final date = occurrence.effectiveDate;
    final window = occurrence.timeWindow;
    String time(int minute) =>
        TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);
    return [
      MaterialLocalizations.of(context)
          .formatMediumDate(DateTime(date.year, date.month, date.day)),
      if (window != null)
        '${time(window.startMinute)} – ${time(window.endMinute)}',
    ].join(' · ');
  }

  Widget _focusCard(BuildContext context) {
    final palette = ActivityPalette.of(context), theme = Theme.of(context);
    final focus = FocusStrings.of(context);
    final ink = palette.onContainerAction;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: palette.dark ? palette.primaryContainer : palette.primary,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          leading: CircleAvatar(
            backgroundColor: palette.dark
                ? palette.surface
                : palette.primarySoft,
            child: Icon(Icons.play_arrow_rounded, color: palette.primary),
          ),
          title: Text(
            focus.startFocus,
            style: theme.textTheme.headlineSmall?.copyWith(color: ink),
          ),
          subtitle: Text(
            focus.rhythm,
            style: theme.textTheme.bodySmall?.copyWith(color: ink),
          ),
          onTap: _focus,
        ),
      ),
    );
  }

  List<Widget> _steps(BuildContext context) {
    final aggregate = widget.aggregate;
    if (aggregate == null || aggregate.subtaskTotal == 0) return const [];
    final subtasks = aggregate.task.subtasks.where((s) => s.active).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    final states = aggregate.occurrence.subtaskStates;
    return [
      _section(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              TaskLocalizations.of(context)
                  .subtasks(aggregate.subtaskCompleted, aggregate.subtaskTotal),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: aggregate.subtaskCompleted / aggregate.subtaskTotal,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 8),
            for (final subtask in subtasks)
              Text(
                subtask.title.value,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  decoration: states[subtask.id] == true
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _metric(
    BuildContext context,
    TrackingStrings l,
    TrackingMetric m, {
    bool large = false,
  }) {
    final mode = summaries[m.id] ?? m.summary;
    final value = model.summaryFor(m, mode);
    final label = m.label.endsWith(' · repetitions')
        ? '${m.label.substring(0, m.label.length - ' · repetitions'.length)} · ${l.text('reps')}'
        : m.label.endsWith(' · weight')
        ? '${m.label.substring(0, m.label.length - ' · weight'.length)} · ${l.text('weight')}'
        : m.builtin
        ? l.text(m.label)
        : m.label;
    final unit = m.builtin ? l.text(m.unit) : m.unit;
    String amount(double v) => large && isDurationUnit(m.unit)
        ? l.duration(v)
        : '${l.number(v)} $unit';
    final summary = DropdownButtonFormField<MetricSummary>(
      initialValue: mode,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.text('summary'),
        // The page keeps its blocks compact.
        isDense: large ? true : null,
        contentPadding: large
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : null,
      ),
      items: [
        for (final s in MetricSummary.values)
          DropdownMenuItem(value: s, child: Text(l.text(s.name))),
      ],
      onChanged: (v) {
        if (v != null) setState(() => summaries[m.id] = v);
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _heading(context, label),
              if (value != null)
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(160),
                  child: summary,
                ),
            ],
          )
        else ...[
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          summary,
        ],
        SizedBox(height: large ? 4 : 12),
        Text(
          value == null ? '—' : amount(value),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        if (m.target != null) Text('${l.text('target')}: ${amount(m.target!)}'),
        if (m.points.isNotEmpty) ...[
          MetricChart(
            points: m.points,
            description: label,
            height: large ? 64 : 100,
          ),
          ExpansionTile(
            dense: large ? true : null,
            visualDensity: large ? VisualDensity.compact : null,
            tilePadding: large ? EdgeInsets.zero : null,
            title: Text(l.tr('Chart values', 'Valores do gráfico')),
            children: [
              for (final p in m.points)
                ListTile(
                  dense: true,
                  title: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(p.at.toLocal()),
                  ),
                  trailing: Text(
                    large && isDurationUnit(m.unit)
                        ? l.duration(p.value)
                        : l.number(p.value),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

Widget _section(BuildContext context, Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Material(
    color: ActivityPalette.of(context).surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: ActivityPalette.of(context).border),
    ),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);
