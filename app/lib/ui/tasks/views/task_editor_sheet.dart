import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/reminder_preference.dart';
import 'package:app/domain/value_objects/time_window.dart';
import 'package:app/domain/value_objects/weekly_days.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/segmented_toggle.dart';
import 'package:app/ui/people/views/person_editor_sheet.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/widgets/task_companion_selector.dart';
import 'package:app/ui/tracking/widgets/task_tracking_setup_panel.dart';

class TaskEditorSheet extends StatefulWidget {
  const TaskEditorSheet({super.key, required this.model, this.stage});

  /// Receives the draft instead of saving it, for a task not stored yet.
  final ValueChanged<TaskDraft>? stage;
  final TaskEditorViewModel model;
  static Future<void> show(
    BuildContext context,
    TaskEditorViewModel model, {
    ValueChanged<TaskDraft>? stage,
  }) async {
    final key = GlobalKey<_TaskEditorSheetState>();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      pageBuilder: (context, _, _) {
        final wide = MediaQuery.sizeOf(context).width >= 600;
        final desktop = isWideWindow(context);
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                key.currentState?.dismiss(),
          },
          child: Focus(
            autofocus: true,
            // Only hosts the Escape shortcut; Tab stays on editor controls.
            skipTraversal: true,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => key.currentState?.dismiss(),
                  ),
                ),
                Padding(
                  padding:
                      (desktop ? editorDialogInset : EdgeInsets.zero) +
                      EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom,
                      ),
                  child: Align(
                    alignment: wide ? Alignment.center : Alignment.bottomCenter,
                    child: Material(
                      color: desktop
                          ? ActivityPalette.of(context).surface
                          : ActivityPalette.of(context).canvas,
                      borderRadius: BorderRadius.circular(desktop ? 16 : 24),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: desktop
                              ? twoColumnDialogWidth
                              : wide
                              ? 560
                              : double.infinity,
                        ),
                        child: Theme(
                          data:
                              (desktop
                                      ? wideDialogTheme(Theme.of(context))
                                      : Theme.of(context))
                                  .copyWith(
                                    dividerTheme: DividerThemeData(
                                      color: ActivityPalette.of(context).outline
                                          .withValues(alpha: .3),
                                      thickness: 1,
                                    ),
                                    inputDecorationTheme: InputDecorationTheme(
                                      floatingLabelBehavior:
                                          FloatingLabelBehavior.always,
                                      filled: true,
                                      fillColor: ActivityPalette.of(context)
                                          .inputSurface,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: ActivityPalette.of(context)
                                              .outline,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: ActivityPalette.of(context)
                                              .outline,
                                        ),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                    ),
                                  ),
                          child: TaskEditorSheet(
                            key: key,
                            model: model,
                            stage: stage,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  State<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<TaskEditorSheet> {
  late final TextEditingController title, notes, tag;
  double dragDistance = 0;
  final titleFocus = FocusNode(),
      notesFocus = FocusNode(),
      tagFocus = FocusNode(),
      scheduleFocus = FocusNode();
  final Map<Object, FocusNode> subtaskFocus = {};
  // Lets each part of the form keep its state when the arrangement changes.
  final _sections = <String, GlobalKey>{};

  Widget _section(String name, List<Widget> children) => Column(
    key: _sections.putIfAbsent(name, GlobalKey.new),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: children,
  );
  TaskEditorViewModel get model => widget.model;
  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: model.state.draft.title);
    notes = TextEditingController(text: model.state.draft.notes);
    tag = TextEditingController();
  }

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    tag.dispose();
    titleFocus.dispose();
    notesFocus.dispose();
    tagFocus.dispose();
    scheduleFocus.dispose();
    for (final node in subtaskFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void focusFirstError() {
    final field = model.firstInvalidField;
    // Tracking fields focus themselves.
    if (field == null || field.startsWith('tracking.')) return;
    FocusNode node;
    if (field == 'title') {
      node = titleFocus;
    } else if (field == 'notes') {
      node = notesFocus;
    } else if (field.startsWith('tags')) {
      node = tagFocus;
    } else if (field.startsWith('subtasks.')) {
      final index = int.tryParse(field.split('.')[1]);
      node = index != null && index < model.state.draft.subtasks.length
          ? subtaskFocus.putIfAbsent(
              model.state.draft.subtasks[index].id,
              FocusNode.new,
            )
          : scheduleFocus;
    } else {
      node = scheduleFocus;
    }
    node.requestFocus();
    final target = node.context;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 200),
      );
    }
  }

  Future<void> dismiss() async {
    final outcome = model.requestDismissal();
    if (outcome == DraftDismissal.blocked) return;
    if (outcome == DraftDismissal.confirmDiscard) {
      final l = TaskLocalizations.of(context);
      final wide = isWideWindow(context);
      final discard = await confirm(
        context,
        title: l.text(wide ? 'discardTitle' : 'unsaved'),
        body: wide ? l.text('discardBody') : null,
        cancel: l.text('keepEditing'),
        action: l.text('discardChanges'),
        filled: false,
      );
      if (!discard || !mounted) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> pickDate({bool shared = false}) async {
    final d = shared ? model.state.draft.startDate : model.state.draft.date;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(d.year, d.month, d.day),
      firstDate: DateTime(1),
      lastDate: DateTime(9999),
    );
    if (picked != null) {
      final selected = LocalDate(picked.year, picked.month, picked.day);
      model.change(
        shared
            ? model.state.draft.copyWith(startDate: selected)
            : model.state.draft.copyWith(date: selected),
      );
    }
  }

  Future<void> pickTime(bool start, {bool occurrence = false}) async {
    final window =
        (occurrence
            ? model.state.draft.occurrenceTimeWindow
            : model.state.draft.timeWindow) ??
        TimeWindow(540, 600);
    final minute = start ? window.startMinute : window.endMinute;
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (value == null) return;
    final next = value.hour * 60 + value.minute;
    try {
      final result = start
          ? window.startingAt(next)
          : TimeWindow(window.startMinute, next);
      model.setInputError(
        occurrence ? 'occurrenceTimeWindow' : 'timeWindow',
        null,
      );
      model.change(
        occurrence
            ? model.state.draft.copyWith(
                occurrenceTimeWindow: result,
                hasOccurrenceOverride: true,
              )
            : model.state.draft.copyWith(timeWindow: result),
      );
    } on ArgumentError {
      model.setInputError(
        occurrence ? 'occurrenceTimeWindow' : 'timeWindow',
        'invalid',
      );
    }
  }

  /// One subtask; [stacked] puts its controls below a full-width title.
  Widget _subtaskRow(
    TaskLocalizations l,
    TaskEditorState state,
    int i, {
    required bool stacked,
  }) {
    final subtask = state.draft.subtasks[i];
    final title = TextFormField(
      key: ValueKey(subtask.id),
      enabled: model.canEdit,
      focusNode: subtaskFocus.putIfAbsent(subtask.id, FocusNode.new),
      initialValue: subtask.title,
      decoration: InputDecoration(
        labelText: l.text('subtaskTitle'),
        errorText:
            (state.isDirty || state.showErrors) &&
                (state.fieldErrors.containsKey('subtasks.$i.title') ||
                    state.fieldErrors.containsKey('subtasks.$i'))
            ? l.text('invalidValue')
            : null,
      ),
      onChanged: (v) => model.changeSubtask(i, title: v),
    );
    final before = [
      ReorderableDragStartListener(
        index: i,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: Icon(Icons.drag_handle),
        ),
      ),
      Checkbox(
        value: subtask.completed,
        onChanged: (v) => model.changeSubtask(i, completed: v),
      ),
    ];
    final after = [
      IconButton(
        tooltip: l.text('moveUp'),
        onPressed: i == 0 ? null : () => model.moveSubtask(i, i - 1),
        icon: const Icon(Icons.arrow_upward),
      ),
      IconButton(
        tooltip: l.text('moveDown'),
        onPressed: i == state.draft.subtasks.length - 1
            ? null
            : () => model.moveSubtask(i, i + 1),
        icon: const Icon(Icons.arrow_downward),
      ),
      IconButton(
        tooltip: l.text('deleteSubtask'),
        onPressed: () => model.removeSubtask(i),
        icon: const Icon(Icons.delete_outline),
      ),
    ];
    if (!stacked) {
      return Row(
        key: ValueKey(subtask.id),
        children: [
          ...before,
          Expanded(child: title),
          ...after,
        ],
      );
    }
    return Padding(
      key: ValueKey(subtask.id),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [...before, ...after],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TaskLocalizations.of(context),
          state = model.state,
          d = state.draft;
      final locked = state.isLoading || state.isSaving;
      final localizations = MaterialLocalizations.of(context);
      final date = DateTime(d.date.year, d.date.month, d.date.day);
      // Keep actions reachable when localized, enlarged headings need more room.
      final scrollHeader =
          MediaQuery.sizeOf(context).width < 360 &&
          MediaQuery.textScalerOf(context).scale(14) > 20;
      final desktop = isWideWindow(context);
      final columns = desktop && editorColumnsFit(context);
      final palette = ActivityPalette.of(context);
      final fill = columns ? palette.surface : palette.inputSurface;
      final underline = UnderlineInputBorder(
        borderSide: BorderSide(color: palette.outline),
      );
      final header = Column(
        children: [
          Padding(
            padding: desktop
                ? const EdgeInsets.fromLTRB(28, 20, 16, 4)
                : const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l
                            .text(
                              (d.participants?.isNotEmpty ?? false)
                                  ? 'sharedTask'
                                  : 'personalTask',
                            )
                            .toUpperCase(),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: ActivityPalette.of(context).mutedInk,
                              letterSpacing: 1,
                            ),
                      ),
                      Text(
                        l.text(d.isNew ? 'createTask' : 'editTask'),
                        style:
                            (desktop
                                    ? Theme.of(context).textTheme.headlineMedium
                                    : Theme.of(context).textTheme.headlineSmall)
                                ?.copyWith(
                                  color: ActivityPalette.of(context).primary,
                                ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.text('close'),
                  onPressed: locked ? null : dismiss,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (!desktop)
            Divider(
              height: 1,
              color: ActivityPalette.of(context).outline.withValues(alpha: .3),
            ),
        ],
      );
      final titleField = _section('title', [
        TextField(
          controller: title,
          style: columns
              ? Theme.of(context).textTheme.headlineMedium
              : Theme.of(context).textTheme.headlineSmall,
          focusNode: titleFocus,
          enabled: model.canEdit,
          decoration: InputDecoration(
            fillColor: ActivityPalette.of(context).surface,
            filled: !columns,
            border: columns ? underline : null,
            enabledBorder: columns ? underline : null,
            contentPadding: columns
                ? const EdgeInsets.symmetric(vertical: 8)
                : null,
            labelText: l.text('title'),
            errorText:
                (state.isDirty || state.showErrors) &&
                    state.fieldErrors.containsKey('title')
                ? l.text('titleRequired')
                : null,
          ),
          onChanged: (v) => model.change(model.state.draft.copyWith(title: v)),
        ),
      ]);
      final notesField = _section('notes', [
        TextField(
          controller: notes,
          focusNode: notesFocus,
          enabled: model.canEdit,
          minLines: 2,
          maxLines: 3,
          decoration: InputDecoration(
            fillColor: columns
                ? ActivityPalette.of(context).inputSurface
                : ActivityPalette.of(context).surface,
            labelText: l.text('notes'),
            errorText:
                (state.isDirty || state.showErrors) &&
                    state.fieldErrors.containsKey('notes')
                ? l.text('invalidValue')
                : null,
          ),
          onChanged: (v) => model.change(model.state.draft.copyWith(notes: v)),
        ),
      ]);
      Widget scheduleHeading(String text, [TextStyle? style]) => Focus(
        focusNode: scheduleFocus,
        child: Text(text, style: style),
      );
      final dates = _section('date', [
        ListTile(
          tileColor: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: Text(
            l.text(switch (d) {
              TaskDraft(cadence: TaskCadence.oneTime) => 'date',
              TaskDraft(isNew: true) => 'startsOn',
              _ => 'occurrenceDate',
            }),
          ),
          subtitle: Text(localizations.formatFullDate(date)),
          trailing: const Icon(Icons.calendar_today),
          onTap: () => pickDate(),
        ),
        if (d.isNew && d.cadence != TaskCadence.oneTime)
          Text(
            l.text(d.cadence == TaskCadence.daily ? 'dailyFrom' : 'weeklyFrom'),
          ),
        if (!d.isNew && d.cadence != TaskCadence.oneTime)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.text('repetitionStart')),
            subtitle: Text(
              localizations.formatFullDate(
                DateTime(d.startDate.year, d.startDate.month, d.startDate.day),
              ),
            ),
            trailing: const Icon(Icons.calendar_today),
            onTap: () => pickDate(shared: true),
          ),
        if (!d.isNew && d.cadence != TaskCadence.oneTime) ...[
          Text(l.text('sharedScope')),
          Text(l.text('futureScope')),
          Text(l.text('occurrenceScope')),
        ],
      ]);
      final times = _section('time', [
        SwitchListTile(
          tileColor: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: Text(l.text('timeWindow')),
          value: d.timeWindow != null,
          onChanged: (enabled) {
            if (!enabled) {
              model.setInputError('timeWindow', null);
            }
            model.change(
              d.copyWith(
                timeWindow: enabled ? TimeWindow(540, 600) : null,
                reminder: enabled ? d.reminder : const ReminderPreference.off(),
              ),
            );
          },
        ),
        if (d.timeWindow case final window?) ...[
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => pickTime(true),
                  child: Text(
                    '${l.text('startTime')}: ${TimeOfDay(hour: window.startMinute ~/ 60, minute: window.startMinute % 60).format(context)}',
                  ),
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => pickTime(false),
                  child: Text(
                    '${l.text('endTime')}: ${TimeOfDay(hour: window.endMinute ~/ 60, minute: window.endMinute % 60).format(context)}',
                  ),
                ),
              ),
            ],
          ),
          Text('${l.text('duration')}: ${l.minutes(window.durationMinutes)}'),
          if (!desktop) const SizedBox(height: 12),
          if (state.fieldErrors.containsKey('timeWindow'))
            Text(
              l.text('invalidWindow'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          DropdownButtonFormField<int?>(
            initialValue: d.reminder.minutesBefore,
            decoration: InputDecoration(labelText: l.text('reminder')),
            items: [
              for (final n in <int?>[null, 0, 5, 15, 30, 60])
                DropdownMenuItem(
                  value: n,
                  child: Text(n == null ? l.text('off') : l.reminder(n)),
                ),
            ],
            onChanged: (v) =>
                model.change(d.copyWith(reminder: ReminderPreference(v))),
          ),
          Text(l.text('reminderInactive')),
        ],
      ]);
      final cadence = _section('cadence', [
        // Compact windows focus the Scheduling heading above instead.
        desktop ? scheduleHeading(l.text('cadence')) : Text(l.text('cadence')),
        const SizedBox(height: 12),
        if (desktop)
          SegmentedToggle<TaskCadence>(
            name: 'cadence',
            values: TaskCadence.values,
            selected: d.cadence,
            label: (cadence) => l.text(cadence.name),
            onChanged: model.setCadence,
            expanded: true,
            tall: true,
          )
        else
          Wrap(
            spacing: 8,
            children: [
              for (final cadence in TaskCadence.values)
                ChoiceChip(
                  label: Text(l.text(cadence.name)),
                  labelStyle: TextStyle(
                    color: ActivityPalette.of(context).badgeInk,
                  ),
                  checkmarkColor: ActivityPalette.of(context).badgeInk,
                  selectedColor: ActivityPalette.of(context).selectedBadge,
                  backgroundColor: ActivityPalette.of(context).inputSurface,
                  selected: d.cadence == cadence,
                  onSelected: (_) => model.setCadence(cadence),
                ),
            ],
          ),
        if (!d.isNew &&
            d.cadence != TaskCadence.oneTime &&
            !d.recurrenceEnabled)
          SwitchListTile(
            title: Text(l.text('enableRepeat')),
            subtitle: Text(l.text('legacyRepeat')),
            value: false,
            onChanged: (v) => model.change(d.copyWith(recurrenceEnabled: v)),
          ),
        if (d.cadence == TaskCadence.weekly) ...[
          Text(l.text('repeatOn')),
          const SizedBox(height: 12),
          if ((state.isDirty || state.showErrors) &&
              state.fieldErrors.containsKey('schedule'))
            Text(
              l.text('invalidValue'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Wrap(
            children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(localizations.narrowWeekdays[day % 7]),
                  labelStyle: TextStyle(
                    color: ActivityPalette.of(context).badgeInk,
                  ),
                  checkmarkColor: ActivityPalette.of(context).badgeInk,
                  selectedColor: ActivityPalette.of(context).selectedBadge,
                  backgroundColor: ActivityPalette.of(context).inputSurface,
                  selected: d.weeklyDays?.contains(day) ?? false,
                  onSelected: (selected) {
                    final mask = d.weeklyDays?.mask ?? 0;
                    model.change(
                      d.copyWith(
                        weeklyDays: WeeklyDays(
                          selected
                              ? mask | (1 << (day - 1))
                              : mask & ~(1 << (day - 1)),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
        if (d.cadence == TaskCadence.daily) ...[
          SwitchListTile(
            title: Text(l.text('streakTracking')),
            value: d.streakEnabled,
            onChanged: (v) => model.change(d.copyWith(streakEnabled: v)),
          ),
        ],
      ]);
      final occurrence = _section('occurrence', [
        if (!d.isNew && d.cadence != TaskCadence.oneTime) ...[
          Text(l.text('occurrenceWindow')),
          const SizedBox(height: 12),
          SwitchListTile(
            title: Text(l.text('occurrenceScope')),
            value: d.hasOccurrenceOverride,
            onChanged: (enabled) => model.change(
              d.copyWith(
                hasOccurrenceOverride: enabled,
                occurrenceTimeWindow: enabled ? d.occurrenceTimeWindow : null,
                occurrenceReminder: enabled
                    ? d.occurrenceReminder
                    : const ReminderPreference.off(),
              ),
            ),
          ),
          if (d.hasOccurrenceOverride) ...[
            SwitchListTile(
              title: Text(l.text('timeWindow')),
              value: d.occurrenceTimeWindow != null,
              onChanged: (enabled) {
                if (!enabled) {
                  model.setInputError('occurrenceTimeWindow', null);
                }
                model.change(
                  d.copyWith(
                    occurrenceTimeWindow: enabled ? TimeWindow(540, 600) : null,
                    occurrenceReminder: enabled
                        ? d.occurrenceReminder
                        : const ReminderPreference.off(),
                  ),
                );
              },
            ),
            if (d.occurrenceTimeWindow case final occurrenceWindow?) ...[
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => pickTime(true, occurrence: true),
                      child: Text(
                        '${l.text('startTime')}: ${TimeOfDay(hour: occurrenceWindow.startMinute ~/ 60, minute: occurrenceWindow.startMinute % 60).format(context)}',
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => pickTime(false, occurrence: true),
                      child: Text(
                        '${l.text('endTime')}: ${TimeOfDay(hour: occurrenceWindow.endMinute ~/ 60, minute: occurrenceWindow.endMinute % 60).format(context)}',
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${l.text('duration')}: ${l.minutes(occurrenceWindow.durationMinutes)}',
              ),
              if (!desktop) const SizedBox(height: 12),
              if (state.fieldErrors.containsKey('occurrenceTimeWindow'))
                Text(
                  l.text('invalidWindow'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              DropdownButtonFormField<int?>(
                initialValue: d.occurrenceReminder.minutesBefore,
                decoration: InputDecoration(labelText: l.text('reminder')),
                items: [
                  for (final n in <int?>[null, 0, 5, 15, 30, 60])
                    DropdownMenuItem(
                      value: n,
                      child: Text(n == null ? l.text('off') : l.reminder(n)),
                    ),
                ],
                onChanged: (v) => model.change(
                  d.copyWith(occurrenceReminder: ReminderPreference(v)),
                ),
              ),
              Text(l.text('reminderInactive')),
            ],
          ],
        ],
        if (state.overlaps == true) Text(l.text('conflictHint')),
      ]);
      final tracking = model.trackingForm == null
          ? null
          : _section('tracking', [TaskTrackingSetupPanel(model: model)]);
      final priority = _section('priority', [
        Text(l.text('priority')),
        const SizedBox(height: 12),
        if (desktop)
          SegmentedToggle<TaskPriority>(
            name: 'priority',
            values: TaskPriority.values,
            selected: d.priority,
            label: (p) => l.text(p.name),
            itemKey: (p) => ValueKey('priority-${p.name}'),
            onChanged: model.canEdit
                ? (p) => model.change(d.copyWith(priority: p))
                : null,
            expanded: true,
            tall: true,
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: ActivityPalette.of(context).surfaceMuted,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child:
                  MediaQuery.sizeOf(context).width < 500 &&
                      MediaQuery.textScalerOf(context).scale(14) > 20
                  ? Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in TaskPriority.values)
                          ChoiceChip(
                            key: ValueKey('priority-${p.name}'),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            label: Text(l.text(p.name)),
                            avatar: Icon(
                              Icons.circle,
                              size: 8,
                              color: switch (p) {
                                TaskPriority.low => ActivityPalette.of(
                                  context,
                                ).mutedInk,
                                TaskPriority.medium => ActivityPalette.of(
                                  context,
                                ).mediumInk,
                                TaskPriority.high => ActivityPalette.of(
                                  context,
                                ).highInk,
                              },
                            ),
                            selected: d.priority == p,
                            selectedColor: ActivityPalette.of(context).surface,
                            labelStyle: TextStyle(
                              color: ActivityPalette.of(context).ink,
                            ),
                            checkmarkColor: ActivityPalette.of(context).primary,
                            side: BorderSide(
                              color: d.priority == p
                                  ? ActivityPalette.of(context).primary
                                  : Colors.transparent,
                            ),
                            onSelected: model.canEdit
                                ? (_) => model.change(d.copyWith(priority: p))
                                : null,
                          ),
                      ],
                    )
                  : SegmentedButton<TaskPriority>(
                      segments: [
                        for (final p in TaskPriority.values)
                          ButtonSegment(
                            value: p,
                            label: Container(
                              key: ValueKey('priority-${p.name}'),
                              padding: EdgeInsets.symmetric(
                                horizontal: columns ? 4 : 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: d.priority == p
                                    ? ActivityPalette.of(context).surface
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 8,
                                    color: switch (p) {
                                      TaskPriority.low => ActivityPalette.of(
                                        context,
                                      ).mutedInk,
                                      TaskPriority.medium => ActivityPalette.of(
                                        context,
                                      ).mediumInk,
                                      TaskPriority.high => ActivityPalette.of(
                                        context,
                                      ).highInk,
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(child: Text(l.text(p.name))),
                                ],
                              ),
                            ),
                          ),
                      ],
                      selected: {d.priority},
                      showSelectedIcon: false,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.padded,
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 0, vertical: 0),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        side: const WidgetStatePropertyAll(BorderSide.none),
                        backgroundColor: const WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                        foregroundColor: WidgetStatePropertyAll(
                          ActivityPalette.of(context).mutedInk,
                        ),
                        textStyle: WidgetStatePropertyAll(
                          Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      onSelectionChanged: (v) =>
                          model.change(d.copyWith(priority: v.first)),
                    ),
            ),
          ),
      ]);
      final tags = _section('tags', [
        Text(l.text('tags')),
        const SizedBox(height: 12),
        if ((state.isDirty || state.showErrors) &&
            state.fieldErrors.keys.any(
              (key) => key == 'tags' || key.startsWith('tags.'),
            ))
          Text(
            l.text('invalidValue'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (var i = 0; i < d.tags.length; i++)
              InputChip(
                label: Text('#${d.tags[i].name}'),
                backgroundColor: ActivityPalette.of(context).primaryContainer,
                labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: ActivityPalette.of(context).onContainerAction,
                ),
                deleteIconColor: ActivityPalette.of(context).onContainerAction,
                onDeleted: () => model.removeTag(i),
              ),
          ],
        ),
        if (!desktop && d.tags.isNotEmpty) const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: tag,
                focusNode: tagFocus,
                enabled: model.canEdit,
                decoration: InputDecoration(labelText: l.text('addTagName')),
              ),
            ),
            IconButton(
              tooltip: l.text('addTag'),
              onPressed: () {
                if (tag.text.trim().isNotEmpty) {
                  model.addTag(tag.text);
                  tag.clear();
                }
              },
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ]);
      final subtasks = _section('subtasks', [
        Text(
          l.text('subtasks'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        if ((state.isDirty || state.showErrors) &&
            state.fieldErrors.containsKey('subtasks'))
          Text(
            l.text('invalidValue'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Text(
          l.subtasks(
            d.subtasks.where((s) => s.completed).length,
            d.subtasks.length,
          ),
        ),
        const SizedBox(height: 12),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (oldIndex, newIndex) =>
              model.moveSubtask(oldIndex, newIndex),
          children: [
            for (var i = 0; i < d.subtasks.length; i++)
              _subtaskRow(l, state, i, stacked: !desktop),
          ],
        ),
        TextButton.icon(
          onPressed: model.addSubtask,
          icon: const Icon(Icons.add),
          label: Text(l.text('addSubtask')),
        ),
      ]);
      final companions = model.loadPeople == null
          ? null
          : _section('companions', [
              Consumer(
                builder: (context, ref, _) => TaskCompanionSelector(
                  key: const ValueKey('companionSection'),
                  model: model,
                  create: () => editPerson(context, ref, null),
                ),
              ),
            ]);
      final saveFailure = !state.isLoadFailed && state.failure != null
          ? Text(l.failure(state.failure!))
          : null;
      const gap = SizedBox(height: 20);
      Widget column(List<Widget?> parts) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.nonNulls.indexed) ...[
            if (i > 0) gap,
            part,
          ],
        ],
      );
      Widget editable(Widget child) =>
          AbsorbPointer(absorbing: !model.canEdit, child: child);
      final compactForm = editable(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scrollHeader) header,
            const SizedBox(height: 12),
            titleField,
            const SizedBox(height: 12),
            notesField,
            const SizedBox(height: 12),
            _EditorCard(
              children: [
                scheduleHeading(
                  l.text('scheduling'),
                  Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                times,
                const SizedBox(height: 12),
                cadence,
                const SizedBox(height: 12),
                dates,
                occurrence,
              ],
            ),
            const SizedBox(height: 12),
            if (tracking != null) _EditorCard(children: [tracking]),
            const SizedBox(height: 12),
            _EditorCard(children: [priority, const SizedBox(height: 12), tags]),
            const SizedBox(height: 12),
            _EditorCard(children: [subtasks]),
            const SizedBox(height: 12),
            if (companions != null) ...[
              const SizedBox(height: 12),
              _EditorCard(
                key: const ValueKey('companionCard'),
                children: [companions],
              ),
            ],
            ?saveFailure,
          ],
        ),
      );
      final what = [titleField, tracking, notesField, subtasks, tags];
      final when = [cadence, dates, times, occurrence, companions, priority];
      final Widget form;
      if (columns) {
        form = EditorColumns(
          left: editable(column(what)),
          right: editable(column(when)),
        );
      } else {
        form = SingleChildScrollView(
          padding: desktop
              ? const EdgeInsets.fromLTRB(28, 12, 28, 24)
              : const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: desktop ? editable(column([...what, ...when])) : compactForm,
        );
      }
      final save = FilledButton(
        onPressed: model.canSave
            ? () async {
                if (widget.stage case final stage?) {
                  stage(model.state.draft);
                  Navigator.pop(context);
                  return;
                }
                final saved = await model.save();
                if (!context.mounted) return;
                if (saved) {
                  Navigator.pop(context);
                } else if (model.state.showErrors) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) focusFirstError();
                  });
                }
              }
            : null,
        child: BusyLabel(
          busy: state.isSaving,
          busyLabel: l.text('saving'),
          label: l.text(
            widget.stage != null
                ? 'addToGoal'
                : d.isNew
                ? 'createTask'
                : 'saveChanges',
          ),
        ),
      );
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) dismiss();
        },
        child: SafeArea(
          child: SizedBox(
            // A wide dialog is as tall as its content, up to the window.
            height: desktop
                ? null
                : (MediaQuery.sizeOf(context).height -
                          MediaQuery.viewInsetsOf(context).bottom) *
                      .88,
            child: Column(
              mainAxisSize: desktop ? MainAxisSize.min : MainAxisSize.max,
              children: [
                if (MediaQuery.sizeOf(context).width < 600)
                  GestureDetector(
                    key: const ValueKey('editorDragHandle'),
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => dragDistance = 0,
                    onVerticalDragUpdate: (details) =>
                        dragDistance += details.delta.dy,
                    onVerticalDragEnd: (_) {
                      if (dragDistance >= 60) dismiss();
                    },
                    child: SizedBox(
                      height: 24,
                      width: double.infinity,
                      child: Center(
                        child: Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: ActivityPalette.of(context).outline
                                .withValues(alpha: .6),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!scrollHeader) header,
                if (state.isLoadFailed && state.failure != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(l.failure(state.failure!)),
                  ),
                Flexible(
                  fit: desktop ? FlexFit.loose : FlexFit.tight,
                  child: form,
                ),
                if (desktop) ...[
                  // Always visible, however far the form is scrolled.
                  if (saveFailure != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 8,
                      ),
                      child: saveFailure,
                    ),
                  EditorDialogActions(
                    cancelLabel: l.text('cancel'),
                    onCancel: locked ? null : dismiss,
                    action: save,
                  ),
                ] else
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      color: ActivityPalette.of(context).surface,
                      border: Border(
                        top: BorderSide(
                          color: ActivityPalette.of(context).border,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: locked ? null : dismiss,
                          child: Text(l.text(d.isNew ? 'cancel' : 'discard')),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: save),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: ActivityPalette.of(context).surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: ActivityPalette.of(context).border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
