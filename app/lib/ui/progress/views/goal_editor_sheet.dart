import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/segmented_toggle.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';
import 'package:app/ui/progress/widgets/goal_select.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

/// Opens the editor of a new goal, or of the goal [goalId], and completes when
/// it is closed.
Future<void> openGoalEditor(
  BuildContext context,
  WidgetRef ref, {
  GoalId? goalId,
}) async {
  final GoalEditorViewModel model;
  try {
    model = (await ref.read(goalEditorFactoryProvider.future))(goalId);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ProgressStrings.of(context).unavailable)),
      );
    }
    return;
  }
  try {
    if (!context.mounted) return;
    unawaited(model.load());
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => GoalEditorSheet(model: model),
    );
  } finally {
    model.dispose();
  }
}

/// The goal editor. It closes itself after saving.
class GoalEditorSheet extends StatefulWidget {
  const GoalEditorSheet({super.key, required this.model});
  final GoalEditorViewModel model;

  @override
  State<GoalEditorSheet> createState() => _GoalEditorSheetState();
}

class _GoalEditorSheetState extends State<GoalEditorSheet> {
  /// Marks the first problem of the latest build, to bring it into view.
  final _problem = GlobalKey();
  GoalEditorViewModel get model => widget.model;

  Future<void> _close() async {
    if (await confirmTrackingDiscard(context, model.dirty) && mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _save() async {
    if (await model.save(
      suggestedTitle: _suggestedTitle(ProgressStrings.of(context), model),
    )) {
      if (mounted) Navigator.pop(context);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_problem.currentContext case final target?) {
        Scrollable.ensureVisible(target, alignment: .5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final strings = ProgressStrings.of(context);
      final columns = isWideWindow(context) && editorColumnsFit(context);
      return TrackingSurface(
        maxWidth: twoColumnDialogWidth,
        fillsBody: columns && model.canEdit,
        title: model.creating ? strings.newGoal : strings.editGoal,
        busy: model.saving,
        dirty: model.dirty,
        onClose: _close,
        footer: !model.canEdit
            ? null
            : FilledButton(
                onPressed: model.saving ? null : _save,
                child: BusyLabel(
                  busy: model.saving,
                  label: strings.save,
                  busyLabel: strings.saving,
                ),
              ),
        child: _content(strings, columns),
      );
    },
  );

  Widget _content(ProgressStrings strings, bool columns) {
    return LoadingRegion(
      loading: model.loading,
      label: strings.loading,
      placeholder: const LoadingRows(),
      child: model.loading
          ? const SizedBox.shrink()
          : _loadedContent(strings, columns),
    );
  }

  Widget _loadedContent(ProgressStrings strings, bool columns) {
    if (model.loadFailure case final code?) {
      return _Notice(
        code == 'notFound' ? strings.goalGone : strings.unavailable,
        action: code == 'notFound' ? null : strings.retry,
        onAction: model.load,
      );
    }
    if (!model.canEdit) return _Notice(strings.archivedReadOnly);
    return _Form(
      key: ValueKey(model.filled),
      model: model,
      problem: _problem,
      columns: columns,
    );
  }
}

/// The target as typed, or empty while it cannot be saved.
String _enteredTarget(GoalEditorViewModel model) {
  final draft = model.draft;
  if (model.measureCleared ||
      model.unitCleared ||
      model.errors.containsKey('target')) {
    return '';
  }
  return draft.measure == GoalMeasureKind.time
      ? [
          if (draft.hours.isNotEmpty) '${draft.hours} h',
          if (draft.minutes.isNotEmpty) '${draft.minutes} min',
        ].join(' ')
      : draft.amount.trim();
}

/// The sentence summing up a new goal, once there is enough to say.
String _summary(
  ProgressStrings strings,
  TrackingStrings tracking,
  GoalEditorViewModel model,
) {
  final target = _enteredTarget(model);
  final draft = model.draft;
  if (!draft.byType) {
    return strings.goalSummary(
      draft.measure,
      model.unit,
      target,
      draft.cadence,
      draft.links.length,
      counted: model.counted,
      limit: draft.direction == GoalDirection.atMost,
      reading: draft.reading,
      name: _levelName(strings, model),
    );
  }
  final type = model.sourceType;
  return type == null
      ? ''
      : strings.goalSummaryOfType(
          draft.measure,
          model.unit,
          target,
          draft.cadence,
          tracking.type(type),
          counted: model.counted,
          limit: draft.direction == GoalDirection.atMost,
        );
}

/// The number a level reads, as the summary and title name it.
String? _levelName(ProgressStrings strings, GoalEditorViewModel model) {
  final metric = model.levelMetric;
  return metric == null
      ? null
      : TrackingStrings(strings.pt)
            .metricName(metric.label, builtin: metric.builtin);
}

/// The title a new goal gets if the user leaves it blank.
String _suggestedTitle(ProgressStrings strings, GoalEditorViewModel model) =>
    !model.hasSource
    ? ''
    : strings.goalQuantity(
        model.draft.measure,
        model.unit,
        _enteredTarget(model),
        model.draft.cadence,
        counted: model.counted,
        limit: model.draft.direction == GoalDirection.atMost,
        reading: model.draft.reading,
        name: _levelName(strings, model),
      );

class _Form extends StatelessWidget {
  const _Form({
    super.key,
    required this.model,
    required this.problem,
    required this.columns,
  });
  final GoalEditorViewModel model;
  final GlobalKey problem;

  /// Whether the tasks and the rest of the goal sit side by side.
  final bool columns;

  /// The errors to show: a blank title is none while one will be filled in.
  Map<String, String> _errors(ProgressStrings strings) {
    if (!model.showErrors) return const {};
    final filled =
        model.creating &&
        model.draft.title.trim().isEmpty &&
        _suggestedTitle(strings, model).isNotEmpty;
    return {
      for (final MapEntry(:key, :value) in model.errors.entries)
        if (!filled || key != 'title') key: value,
    };
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final errors = _errors(strings);
    final firstProblem = model.failure != null
        ? 'failure'
        : [
            'tasks',
            'source',
            'measure',
            'unit',
            'field',
            'endDate',
            'target',
            'title',
            'description',
            'startDate',
            for (final span in model.draft.breaks) 'breaks.${span.id}',
          ].where(errors.containsKey).firstOrNull;

    List<Widget> problemOf(String field) => [
      // An unusable measure or unit has a message of its own.
      if (errors[field] case final code?
          when !(field == 'unit' && model.unitCleared))
        _Error(
          strings.fieldError(field, code),
          key: firstProblem == field ? problem : null,
        ),
    ];
    final failure = model.failure;
    final tasks = <Widget>[
      if (failure != null)
        _Notice(
          strings.saveFailure(failure),
          key: firstProblem == 'failure' ? problem : null,
          action: failure == 'storageUnavailable' || failure == 'validation'
              ? null
              : strings.reload,
          onAction: model.reload,
        ),
      _SourceSection(model: model),
      if (model.draft.byType)
        _TypeSection(model: model, problemOf: problemOf)
      else
        _TasksSection(model: model, problemOf: problemOf),
      if (model.creating && model.suggestions.suggestions.isNotEmpty)
        _SuggestionsSection(model: model),
    ];
    final details = <Widget>[
      _MeasureSection(
        model: model,
        problemOf: problemOf,
        unusableKey: firstProblem == 'measure' || firstProblem == 'unit'
            ? problem
            : null,
        showErrors: model.showErrors,
      ),
      _RepetitionSection(model: model, problemOf: problemOf),
      if (!model.measureCleared)
        _TargetSection(model: model, problemOf: problemOf),
      _TitleSection(model: model, problemOf: problemOf),
      _MoreOptions(
        model: model,
        hasError: errors.keys.any(
          (e) =>
              e == 'description' || e == 'startDate' || e.startsWith('breaks.'),
        ),
        problemOf: problemOf,
      ),
    ];
    if (columns) {
      return EditorColumns(left: _column(tasks), right: _column(details));
    }
    return _column([...tasks, ...details]);
  }
}

Widget _column(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: ActivitySpace.md,
  children: children,
);

class _TitleSection extends StatelessWidget {
  const _TitleSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final summary = model.creating
        ? _summary(strings, TrackingStrings.of(context), model)
        : '';
    final suggested = model.creating ? _suggestedTitle(strings, model) : '';
    return _column([
      if (summary.isNotEmpty)
        Semantics(
          liveRegion: true,
          child: Text(summary, style: Theme.of(context).textTheme.titleMedium),
        ),
      TextFormField(
        initialValue: model.draft.title,
        onChanged: model.setTitle,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: strings.titleLabel,
          helperText: suggested.isEmpty ? null : strings.blankTitle(suggested),
          helperMaxLines: 4,
        ),
      ),
      ...problemOf('title'),
    ]);
  }
}

/// What is seldom changed, closed until asked for or needed.
class _MoreOptions extends StatefulWidget {
  const _MoreOptions({
    required this.model,
    required this.hasError,
    required this.problemOf,
  });
  final GoalEditorViewModel model;

  /// It stays open while it holds an error.
  final bool hasError;
  final List<Widget> Function(String) problemOf;

  @override
  State<_MoreOptions> createState() => _MoreOptionsState();
}

class _MoreOptionsState extends State<_MoreOptions> {
  late bool _open =
      !widget.model.creating &&
      (widget.model.draft.description.isNotEmpty ||
          (widget.model.original?.breaks.isNotEmpty ?? false));

  @override
  void didUpdateWidget(_MoreOptions old) {
    super.didUpdateWidget(old);
    // Correcting the error must not close what is being typed in.
    if (widget.hasError) _open = true;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final model = widget.model;
    final open = _open || widget.hasError;
    return _column([
      MergeSemantics(
        child: Semantics(
          expanded: open,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.moreOptions),
            trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => _open = !open),
          ),
        ),
      ),
      if (open) ...[
        TextFormField(
          initialValue: model.draft.description,
          onChanged: model.setDescription,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: strings.descriptionLabel,
            helperText: strings.optional,
          ),
        ),
        ...widget.problemOf('description'),
        _DateButton(
          label: strings.startDate(model.draft.startDate),
          date: model.draft.startDate,
          onPicked: model.setStartDate,
        ),
        ...widget.problemOf('startDate'),
        _BreaksSection(model: model, problemOf: widget.problemOf),
      ],
    ]);
  }
}

class _BreaksSection extends StatelessWidget {
  const _BreaksSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    return _column([
      _Heading(strings.breaks),
      Text(strings.breaksHelp),
      for (final pause in model.original?.breaks ?? const <GoalBreak>[])
        if (pause.kind == GoalBreakKind.pause)
          Text(strings.pause(pause.from, pause.until)),
      for (final span in model.draft.breaks) ...[
        Wrap(
          key: ValueKey('break-${span.id}'),
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: ActivitySpace.sm,
          children: [
            _DateButton(
              label: strings.breakFrom(span.from),
              date: span.from,
              onPicked: (date) => model.editBreak(span.id, from: date),
            ),
            _DateButton(
              label: strings.breakUntil(span.until!),
              date: span.until!,
              onPicked: (date) => model.editBreak(span.id, until: date),
            ),
            IconButton(
              tooltip: strings.removeBreak,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => model.removeBreak(span.id),
            ),
          ],
        ),
        ...problemOf('breaks.${span.id}'),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: model.addBreak,
          icon: const Icon(Icons.add),
          label: Text(strings.addBreak),
        ),
      ),
    ]);
  }
}

class _MeasureSection extends StatelessWidget {
  const _MeasureSection({
    required this.model,
    required this.problemOf,
    required this.unusableKey,
    required this.showErrors,
  });
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  /// Marks the message about an unusable measure as the first problem.
  final Key? unusableKey;
  final bool showErrors;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final draft = model.draft;
    final cleared = model.measureCleared;
    final offered = [
      for (final kind in creatableGoalMeasures)
        if (!model.creating || model.suggestions.measures.contains(kind)) kind,
      if (model.creating &&
          model.suggestions.measures.contains(GoalMeasureKind.level))
        GoalMeasureKind.level,
      // A stored goal may measure what cannot be created here.
      if (!model.creating && !creatableGoalMeasures.contains(draft.measure))
        draft.measure,
    ];
    return _column([
      _Heading(strings.measureLabel),
      GoalSelect<GoalMeasureKind>(
        key: const ValueKey('measure'),
        label: strings.measureLabel,
        value: cleared ? null : draft.measure,
        options: {for (final kind in offered) kind: strings.measure(kind)},
        helps: {for (final kind in offered) kind: strings.measureHelp(kind)},
        onChanged: model.creating ? model.setMeasure : null,
      ),
      if (cleared || model.unitCleared)
        showErrors
            ? _Error(_cleared(strings), key: unusableKey)
            : Semantics(liveRegion: true, child: Text(_cleared(strings)))
      else
        Text(strings.measureHelp(draft.measure)),
      if (!model.creating) Text(strings.measureFixed),
      if (!cleared && draft.measure == GoalMeasureKind.level)
        _LevelSection(model: model),
      if (!cleared && draft.measure == GoalMeasureKind.metric) ...[
        if (draft.byType) ...[
          _FieldSelect(model: model),
          ...problemOf('field'),
        ] else ...[
          GoalSelect<String>(
            key: const ValueKey('unit'),
            label: strings.unitLabel,
            value: draft.unit,
            options: strings.unitNames(model.units),
            onChanged: model.creating ? model.setUnit : null,
          ),
          ...problemOf('unit'),
        ],
      ],
    ]);
  }

  String _cleared(ProgressStrings strings) => model.draft.byType
      ? strings.measureClearedForType
      : model.draft.measure == GoalMeasureKind.level &&
            model.draft.links.length != 1
      ? strings.levelOneTask
      : strings.measureCleared;
}

/// The number a level reads from its task, and which of its readings.
class _LevelSection extends StatelessWidget {
  const _LevelSection({required this.model});
  final GoalEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final draft = model.draft;
    // A saved level may have lost its task.
    final link = draft.links.entries.firstOrNull;
    final option = model.options.where((o) => o.id == link?.key).firstOrNull;
    return _column([
      if (link != null && option != null)
        GoalSelect<String>(
          key: const ValueKey('level-number'),
          label: strings.levelNumber,
          value: link.value,
          options: {
            for (final m in option.metrics)
              m.id: strings.levelMetricName(
                m.label,
                m.unit,
                builtin: m.builtin,
              ),
            if (option.metricRetired) option.metricId!: strings.retiredMetric,
          },
          onChanged: model.canChooseLevelNumber
              ? (id) => model.chooseMetric(option.id, id)
              : null,
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final reading in GoalReading.values)
            _RadioChoice(
              tileKey: ValueKey('reading-${reading.name}'),
              title: strings.reading(reading),
              help: strings.readingHelp(reading),
              selected: draft.reading == reading,
              onTap: model.creating ? () => model.setReading(reading) : null,
            ),
        ],
      ),
    ]);
  }
}

/// One of a few exclusive choices; without [onTap] it cannot be changed.
class _RadioChoice extends StatelessWidget {
  const _RadioChoice({
    required this.tileKey,
    required this.title,
    required this.selected,
    required this.onTap,
    this.help,
  });
  final Key tileKey;
  final String title;
  final String? help;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: selected,
    child: ListTile(
      key: tileKey,
      contentPadding: EdgeInsets.zero,
      enabled: onTap != null,
      selected: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(title),
      subtitle: help == null ? null : Text(help!),
      onTap: onTap,
    ),
  );
}

/// The value of the chosen type that a number adds up, named with its unit.
class _FieldSelect extends StatelessWidget {
  const _FieldSelect({required this.model});
  final GoalEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final tracking = TrackingStrings.of(context);
    final chosen = model.draft.fieldId;
    final options = <String, String>{
      for (final field in model.sourceFields)
        field.field.id: [
          field.type.builtin ? tracking.text(field.label) : field.label,
          if (field.unit.isNotEmpty) '(${strings.unitName(field.unit)})',
        ].join(' '),
    };
    if (!model.creating && chosen != null) {
      options.putIfAbsent(chosen, () => strings.retiredMetric);
    }
    return GoalSelect<String>(
      key: const ValueKey('source-field'),
      label: strings.metricLabel,
      value: chosen,
      options: options,
      onChanged: model.creating ? model.setSourceField : null,
    );
  }
}

class _RepetitionSection extends StatelessWidget {
  const _RepetitionSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final draft = model.draft;
    return _column([
      _Heading(strings.cadenceLabel),
      ..._sideBySide(context, [
        GoalSelect<GoalCadence>(
          key: const ValueKey('cadence'),
          label: strings.cadenceLabel,
          value: draft.cadence,
          options: {for (final c in GoalCadence.values) c: strings.cadence(c)},
          onChanged: model.setCadence,
        ),
        if (draft.cadence == GoalCadence.fixed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (draft.endDate case final end?)
                Row(
                  children: [
                    Flexible(
                      child: _DateButton(
                        label: strings.endDate(end),
                        date: end,
                        onPicked: model.setEndDate,
                      ),
                    ),
                    IconButton(
                      tooltip: strings.removeEndDate,
                      icon: const Icon(Icons.close),
                      onPressed: () => model.setEndDate(null),
                    ),
                  ],
                )
              else
                _DateButton(
                  label: strings.addEndDate,
                  date: draft.startDate.addDays(1),
                  icon: Icons.add,
                  onPicked: model.setEndDate,
                ),
              ...problemOf('endDate'),
            ],
          ),
      ]),
    ]);
  }
}

class _TargetSection extends StatelessWidget {
  const _TargetSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final draft = model.draft;
    final unit = model.unit;
    return _column([
      _Heading(strings.targetHeading),
      // A stored limit may measure what cannot be given one here.
      if (goalMeasureHasDirection(draft.measure) ||
          draft.direction == GoalDirection.atMost)
        SegmentedToggle<GoalDirection>(
          name: 'goal-direction',
          values: GoalDirection.values,
          selected: draft.direction,
          label: strings.direction,
          onChanged: model.creating ? model.setDirection : null,
          expanded: true,
          tall: true,
        ),
      if (draft.measure == GoalMeasureKind.time)
        ..._sideBySide(context, [
          _NumberField(
            label: strings.hours,
            value: draft.hours,
            onChanged: model.setHours,
          ),
          _NumberField(
            label: strings.minutes,
            value: draft.minutes,
            onChanged: model.setMinutes,
          ),
        ])
      else
        _NumberField(
          // A level's target starts over with another unit.
          key: ValueKey((
            draft.measure,
            draft.measure == GoalMeasureKind.level ? unit : null,
          )),
          label: strings.targetAmount,
          value: draft.amount,
          decimal:
              draft.measure == GoalMeasureKind.metric ||
              draft.measure == GoalMeasureKind.level ||
              draft.measure == GoalMeasureKind.completionRate,
          suffix: draft.measure == GoalMeasureKind.completionRate
              ? '%'
              : unit == null || unit.isEmpty
              ? unit
              : strings.unitName(unit),
          onChanged: model.setAmount,
        ),
      ...problemOf('target'),
      if (model.original case final goal?) ...[
        Text(strings.revisionNote),
        Text(
          strings.targetHistory,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final target in goal.targets)
          Text(
            strings.revision(
              target.effectiveFrom,
              strings.revisedTarget(goal.measure, target.target),
            ),
          ),
      ],
    ]);
  }
}

/// Whether the goal counts chosen tasks or every task of a type.
class _SourceSection extends StatelessWidget {
  const _SourceSection({required this.model});
  final GoalEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final byType in const [false, true])
          _RadioChoice(
            tileKey: ValueKey(byType ? 'source-by-type' : 'source-chosen'),
            title: byType ? strings.everyTaskOfType : strings.chosenTasks,
            selected: model.draft.byType == byType,
            onTap: model.creating ? () => model.setByType(byType) : null,
          ),
        if (!model.creating) Text(strings.sourceFixed),
      ],
    );
  }
}

class _TypeSection extends StatelessWidget {
  const _TypeSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final tracking = TrackingStrings.of(context);
    return _column([
      _Heading(strings.typeLabel),
      GoalSelect<String>(
        key: const ValueKey('source-type'),
        label: strings.typeLabel,
        value: model.draft.typeId,
        options: {
          for (final type in model.sourceTypes) type.id: tracking.type(type),
        },
        onChanged: model.creating ? model.setSourceType : null,
      ),
      if (!model.creating && model.sourceType == null)
        Text(strings.sourceProblem(GoalSourceProblem.type)),
      Text(strings.laterTasksCount),
      ...problemOf('source'),
    ]);
  }
}

class _TasksSection extends StatelessWidget {
  const _TasksSection({required this.model, required this.problemOf});
  final GoalEditorViewModel model;
  final List<Widget> Function(String) problemOf;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final typesToCreate = model.typesToCreate;
    return _column([
      _Heading(strings.tasks),
      if (model.creating)
        Builder(
          builder: (context) => OutlinedButton.icon(
            onPressed: () => openTaskEditor(
              context,
              TaskEditorRequest(date: model.draft.startDate),
              stage: model.stageTask,
            ),
            icon: const Icon(Icons.add_task),
            label: Text(strings.createTask),
          ),
        ),
      ...problemOf('tasks'),
      if (typesToCreate.isNotEmpty)
        Text(
          strings.createTaskOfType(
            typesToCreate.map(TrackingStrings.of(context).type),
          ),
        )
      else if (!model.hasTasks && !model.creating)
        Text(strings.noTasksToLink),
      for (final option in model.options)
        _TaskChoice(model: model, option: option),
      if (model.unsharedMeasures.isNotEmpty) _UnsharedMeasures(model: model),
    ]);
  }
}

/// Why the chosen tasks cannot share some measures, and which they can.
class _UnsharedMeasures extends StatelessWidget {
  const _UnsharedMeasures({required this.model});
  final GoalEditorViewModel model;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final shared = model.suggestions.measures.map(strings.measure).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ActivitySpace.sm,
      children: [
        Text(strings.sharedMeasures(shared)),
        for (final (:measure, :tasks) in model.unsharedMeasures) ...[
          Text(strings.unshared(measure)),
          for (final task in tasks)
            Text(
              strings.obstacle(task.title, measure, task.refusal, task.units),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
        if (model.levelNeedsOneTask) Text(strings.levelOneTask),
      ],
    );
  }
}

class _SuggestionsSection extends StatelessWidget {
  const _SuggestionsSection({required this.model});
  final GoalEditorViewModel model;

  @override
  Widget build(BuildContext context) => _column([
    _Heading(ProgressStrings.of(context).suggestions),
    for (final suggestion in model.suggestions.suggestions)
      _SuggestionChoice(model: model, suggestion: suggestion),
  ]);
}

class _SuggestionChoice extends StatelessWidget {
  const _SuggestionChoice({required this.model, required this.suggestion});
  final GoalEditorViewModel model;
  final GoalSuggestion suggestion;

  String _label(BuildContext context, ProgressStrings strings) {
    final label = suggestion.label;
    if (label == null) return strings.measure(suggestion.measure);
    if (!suggestion.builtin) return label;
    const repetitions = ' · repetitions';
    return label.endsWith(repetitions)
        ? '${label.substring(0, label.length - repetitions.length)} · '
              '${strings.repetitions}'
        : TrackingStrings.of(context).text(label);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final draft = model.draft;
    final selected =
        draft.measure == suggestion.measure &&
        model.unit == suggestion.unit &&
        draft.cadence == suggestion.cadence &&
        suggestion.metrics.entries.every(
          (entry) => draft.byType
              ? draft.fieldId == entry.value
              : draft.links[TaskId(entry.key)] == entry.value,
        );
    return ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(_label(context, strings)),
      subtitle: Text(strings.measureHelp(suggestion.measure)),
      onTap: () => model.chooseSuggestion(suggestion),
    );
  }
}

/// Short fields on one row on wide windows, one below the other otherwise.
List<Widget> _sideBySide(BuildContext context, List<Widget> fields) =>
    !isWideWindow(context)
    ? fields
    : [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [for (final field in fields) Expanded(child: field)],
        ),
      ];

/// One task of the picker, with the reason it cannot be chosen.
class _TaskChoice extends StatelessWidget {
  const _TaskChoice({required this.model, required this.option});
  final GoalEditorViewModel model;
  final GoalTaskOption option;

  String? _note(ProgressStrings strings) {
    final refusal = option.refusal;
    final level = model.draft.measure == GoalMeasureKind.level;
    if (option.addsReadings) return strings.addsReadings;
    if (refusal == GoalTaskRefusal.oneTaskOnly) return strings.levelOneTask;
    if (option.retained && (refusal != null || option.metricRetired)) {
      return model.draft.measure == GoalMeasureKind.time
          ? strings.retainedDuration
          : strings.retainedMetric;
    }
    return switch (refusal) {
      GoalTaskRefusal.needsDuration => strings.needsDuration,
      GoalTaskRefusal.noMetric when level => strings.noReadingValue,
      GoalTaskRefusal.noMetric => strings.noMetric,
      GoalTaskRefusal.onlyReadings => strings.onlyReadings,
      GoalTaskRefusal.unitMismatch => strings.unitMismatch(
        option.otherUnits,
        model.draft.unit,
      ),
      GoalTaskRefusal.oneTaskOnly || null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final tracking = TrackingStrings.of(context);
    final note = [
      if (model.isPending(option.id)) strings.newWithGoal,
      // A new goal explains its tasks together, once they are chosen.
      if (!model.creating) ?_note(strings),
    ].join('\n');
    final metrics = {
      for (final m in option.metrics)
        m.id: m.builtin ? tracking.text(m.label) : m.label,
      if (option.metricRetired) option.metricId!: strings.retiredMetric,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          key: ValueKey('task-${option.id.value}'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: option.selected,
          // A selected task can always be unselected.
          onChanged: option.enabled || option.selected
              ? (value) => model.toggleTask(option.id, value!)
              : null,
          title: Text(option.title),
          subtitle: note.isEmpty ? null : Text(note),
        ),
        // A level chooses its number beside the measure.
        if (option.selected &&
            !model.measureCleared &&
            !model.unitCleared &&
            model.draft.measure != GoalMeasureKind.level)
          if (metrics.length > 1)
            GoalSelect<String>(
              key: ValueKey('metric-${option.id.value}'),
              label: strings.metricLabel,
              value: option.metricId,
              options: metrics,
              onChanged: (id) => model.chooseMetric(option.id, id),
            )
          else if (metrics.length == 1)
            Text('${strings.metricLabel}: ${metrics.values.single}'),
      ],
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.decimal = false,
    this.suffix,
  });
  final String label, value;
  final ValueChanged<String> onChanged;
  final bool decimal;
  final String? suffix;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: value,
    onChanged: onChanged,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix?.isEmpty ?? true ? null : suffix,
    ),
  );
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.date,
    required this.onPicked,
    this.icon = Icons.calendar_month_outlined,
  });
  final String label;
  final LocalDate date;
  final ValueChanged<LocalDate> onPicked;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    child: TextButton.icon(
      icon: Icon(icon),
      label: Text(label),
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: DateTime(date.year, date.month, date.day),
          firstDate: DateTime(1900),
          lastDate: DateTime(2200, 12, 31),
        );
        if (picked != null) {
          onPicked(LocalDate(picked.year, picked.month, picked.day));
        }
      },
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(color: ActivityPalette.of(context).primary),
    ),
  );
}

class _Error extends StatelessWidget {
  const _Error(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// A message about the whole editor, with what can be done about it.
class _Notice extends StatelessWidget {
  const _Notice(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(text)),
      if (action case final action?)
        TextButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.refresh),
          label: Text(action),
        ),
    ],
  );
}
