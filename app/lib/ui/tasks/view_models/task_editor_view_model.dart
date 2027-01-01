import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/tag_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/weekly_days.dart';
import 'package:app/ui/tracking/view_models/tracking_form_model.dart';

enum DraftDismissal { close, confirmDiscard, blocked }

class TaskPeopleChoices {
  TaskPeopleChoices({
    List<Person> people = const [],
    this.loading = false,
    this.failure,
  }) : people = List.unmodifiable(people);
  final List<Person> people;
  final bool loading;
  final PeopleFailure? failure;
}

class TaskEditorState {
  TaskEditorState({
    required this.draft,
    this.isSaving = false,
    this.isLoading = false,
    this.isLoadFailed = false,
    this.isDirty = false,
    this.hasSaved = false,
    this.showErrors = false,
    this.failure,
    this.overlaps,
    TaskPeopleChoices? peopleChoices,
    Map<String, String> fieldErrors = const {},
  }) : peopleChoices = peopleChoices ?? TaskPeopleChoices(),
       fieldErrors = Map.unmodifiable(fieldErrors);
  final TaskDraft draft;
  final TaskPeopleChoices peopleChoices;
  final bool isSaving, isLoading, isLoadFailed, isDirty, hasSaved, showErrors;
  final TaskFailure? failure;
  final bool? overlaps;
  final Map<String, String> fieldErrors;
}

class TaskEditorViewModel extends ChangeNotifier {
  TaskEditorViewModel({
    required TaskDraft draft,
    required this.newId,
    required Map<String, String> Function(TaskDraft) validate,
    required this._save,
    this._checkOverlap,
    this._load,
    this._loadLogs,
    this.loadPeople,
    this.loadTypes,
  }) : _validate = validate,
       _savedValues = draft.tracking.values,
       _state = TaskEditorState(draft: draft, fieldErrors: validate(draft));

  final Future<List<TaskType>> Function()? loadTypes;
  List<TaskType> types = [];
  String? typesFailure;
  TrackingFormModel? trackingForm;
  void _bindTracking() {
    trackingForm?.dispose();
    final s = state.draft.tracking;
    trackingForm = TrackingFormModel(
      type: s.type,
      scope: FieldScope.setup,
      values: s.values,
    );
    trackingForm!.addListener(() {
      if (canEdit) {
        change(
          state.draft.copyWith(
            tracking: state.draft.tracking.copyWith(
              values: trackingForm!.values,
            ),
          ),
        );
      }
    });
  }

  Future<void> refreshTypes() async {
    if (loadTypes == null || _disposed) return;
    try {
      types = await loadTypes!();
      if (_disposed) return;
      typesFailure = null;
      final current = state.draft.tracking;
      final latest = types.where((t) => t.id == current.type.id).firstOrNull;
      if (latest != null && latest.revision != current.type.revision) {
        _set(
          draft: state.draft.copyWith(tracking: current.refreshType(latest)),
        );
      }
      _bindTracking();
    } catch (_) {
      if (_disposed) return;
      typesFailure = 'storageUnavailable';
    }
    notifyListeners();
  }

  void selectMainMetric(String? id) {
    if (id == null) _inputErrors.remove('trackingTarget');
    final current = state.draft.tracking;
    change(
      state.draft.copyWith(
        tracking: id == null
            ? current.copyWith(clearTarget: true)
            : current.copyWith(mainMetric: id),
      ),
    );
  }

  void changeTrackingTarget(String text) {
    final target = text.trim().isEmpty
        ? null
        : double.tryParse(text.replaceAll(',', '.'));
    if (text.trim().isNotEmpty &&
        (target == null || !target.isFinite || target <= 0)) {
      setInputError('trackingTarget', 'invalid');
      return;
    }
    setInputError('trackingTarget', null);
    final s = state.draft.tracking;
    change(
      state.draft.copyWith(
        tracking: TrackingSetup(
          type: s.type,
          values: s.values,
          mainMetric: s.mainMetric,
          target: target,
          finishDate: s.finishDate,
          closures: s.closures,
          history: s.history,
        ),
      ),
    );
  }

  String? _createdType;

  /// Keeps the type just created until it can be chosen; null lets it go.
  void awaitType(String? id) => _createdType = id;

  /// The type to choose now: the one awaited, once the types hold it. It is
  /// given once, and not at all after another type was picked.
  TaskType? takeAwaitedType() {
    if (!canEdit || typesFailure != null) return null;
    final type = types.where((t) => t.id == _createdType).firstOrNull;
    if (type != null) _createdType = null;
    return type;
  }

  /// The setup values as stored, for a task that already exists.
  Map<String, Object?> _savedValues;

  /// The recorded progress of the task being edited, which its values must fit.
  final Future<List<ActivityLog>> Function(TaskId)? _loadLogs;
  List<ActivityLog> _logs = const [];

  /// [setup] with the saved values in place of the ones that cannot be saved,
  /// which would stay out of sight as a previous setup.
  TrackingSetup _savable(TrackingSetup setup) {
    const prefix = 'tracking.';
    final invalid = [
      for (final field in state.fieldErrors.keys)
        if (field.startsWith(prefix)) field.substring(prefix.length),
    ];
    bool fits(TrackingSetup s) => validateTrackingHistory(s, _logs).isEmpty;
    if (invalid.isEmpty && fits(setup)) return setup;
    final carried = setup.copyWith(
      values: {
        for (final e in setup.values.entries)
          if (!invalid.contains(e.key)) e.key: e.value,
        for (final id in invalid)
          if (_savedValues.containsKey(id)) id: _savedValues[id],
      },
    );
    // Values can depend on each other, such as a start page and the total.
    return fits(carried) ? carried : setup.copyWith(values: _savedValues);
  }

  /// The saved type's setup as it was last left in this edit.
  TrackingSetup? _replaced;

  /// The draft's setup with [next] as its type. Only a saved setup becomes a
  /// previous one, not the types tried on the way.
  TrackingSetup _withType(TaskType next) {
    final current = state.draft.tracking;
    if (next.id == current.type.id) return current.changeType(next);
    if (state.draft.isNew) {
      return TrackingSetup(type: next, finishDate: current.finishDate);
    }
    var replaced = _replaced;
    // Taken again on each leave, to keep what was edited after returning.
    if (replaced == null || current.type.id == replaced.type.id) {
      replaced = _replaced = _savable(current);
    }
    return replaced
        .changeType(next)
        .copyWith(
          finishDate: current.finishDate,
          clearDate: current.finishDate == null,
        );
  }

  void selectType(TaskType type) {
    if (!canEdit) return;
    _createdType = null;
    _inputErrors.remove('trackingTarget');
    change(state.draft.copyWith(tracking: _withType(type)));
    _bindTracking();
    notifyListeners();
  }

  final Future<PeopleResult<PeopleSnapshot>> Function()? loadPeople;
  List<Person> get people => state.peopleChoices.people;
  bool get peopleLoading => state.peopleChoices.loading;
  PeopleFailure? get peopleFailure => state.peopleChoices.failure;
  Future<void> includePerson(Person person) async {
    if (!canEdit) return;
    final draft = state.draft;
    final selected = draft.participants ?? const <TaskParticipant>[];
    if (!selected.any((p) => p.id == person.id)) {
      change(
        draft.copyWith(
          participants: [...selected, TaskParticipant(person.id, person.name)],
        ),
      );
    }
    await refreshPeople();
  }

  Future<void> refreshPeople() async {
    if (loadPeople == null || _disposed || peopleLoading) return;
    _set(
      peopleChoices: TaskPeopleChoices(people: people, loading: true),
      failure: state.failure,
    );
    PeopleResult<PeopleSnapshot> result;
    try {
      result = await loadPeople!();
    } catch (_) {
      result = const PeopleResult.error(PeopleFailure.storageUnavailable);
    }
    if (_disposed) return;
    _set(
      peopleChoices: TaskPeopleChoices(
        people: result.value?.people ?? people,
        failure: result.failure,
      ),
      failure: state.failure,
    );
  }

  final String Function() newId;
  final Map<String, String> Function(TaskDraft) _validate;
  final Future<TaskResult<TaskSaveResult>> Function(TaskDraft) _save;
  final Future<TaskResult<bool>> Function(TaskDraft)? _checkOverlap;
  final Future<TaskResult<TaskAggregate>> Function(TaskId, OccurrenceId)? _load;
  TaskEditorState _state;
  TaskEditorState get state => _state;
  final Map<String, String> _inputErrors = {};
  Timer? _advisoryTimer;
  int _advisorySequence = 0;
  int _loadSequence = 0;
  bool _disposed = false;

  bool get canEdit =>
      !_disposed &&
      !_state.isLoading &&
      !_state.isSaving &&
      !_state.isLoadFailed &&
      !_state.hasSaved;
  bool get canSave =>
      canEdit && typesFailure == null && _state.fieldErrors.isEmpty;
  String? get firstInvalidField => _state.fieldErrors.keys.firstOrNull;

  void _set({
    TaskDraft? draft,
    bool? isSaving,
    bool? isLoading,
    bool? isLoadFailed,
    bool? dirty,
    bool? hasSaved,
    bool? showErrors,
    TaskFailure? failure,
    bool? overlaps,
    bool keepOverlap = true,
    TaskPeopleChoices? peopleChoices,
  }) {
    if (_disposed) return;
    final nextDraft = draft ?? _state.draft;
    _state = TaskEditorState(
      draft: nextDraft,
      peopleChoices: peopleChoices ?? _state.peopleChoices,
      isSaving: isSaving ?? _state.isSaving,
      isLoading: isLoading ?? _state.isLoading,
      isLoadFailed: isLoadFailed ?? _state.isLoadFailed,
      isDirty: dirty ?? _state.isDirty,
      hasSaved: hasSaved ?? _state.hasSaved,
      showErrors: showErrors ?? _state.showErrors,
      failure: failure,
      overlaps: keepOverlap ? (overlaps ?? _state.overlaps) : overlaps,
      fieldErrors: {
        ..._validate(nextDraft),
        ..._inputErrors,
        ...?failure?.fields,
      },
    );
    notifyListeners();
  }

  Future<void> loadExisting(TaskId taskId, OccurrenceId occurrenceId) async {
    final load = _load;
    if (load == null || _state.isSaving || _disposed) return;
    final sequence = ++_loadSequence;
    _replaced = null;
    _advisoryTimer?.cancel();
    _advisorySequence++;
    _set(
      isLoading: true,
      isLoadFailed: false,
      hasSaved: false,
      dirty: false,
      keepOverlap: false,
    );
    TaskResult<TaskAggregate> result;
    var logs = const <ActivityLog>[];
    try {
      result = await load(taskId, occurrenceId);
      logs = await _loadLogs?.call(taskId) ?? const [];
    } catch (_) {
      result = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
    if (_disposed || sequence != _loadSequence) return;
    final aggregate = result.value;
    if (aggregate == null) {
      // A failed edit load must never become an independently writable create draft.
      _set(
        isLoading: false,
        isLoadFailed: true,
        dirty: false,
        failure: result.failure,
      );
      return;
    }
    _inputErrors.clear();
    _savedValues = aggregate.task.tracking.values;
    _logs = logs;
    _set(
      isLoading: false,
      isLoadFailed: false,
      draft: TaskDraft.fromAggregate(aggregate),
      dirty: false,
      hasSaved: false,
      keepOverlap: false,
    );
  }

  Future<TaskResult<bool>> _readAdvisory(TaskDraft draft) async {
    try {
      return await _checkOverlap!(draft);
    } catch (_) {
      return TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
  }

  void change(TaskDraft draft) {
    if (!canEdit) return;
    if (draft.cadence == TaskCadence.oneTime ||
        !draft.hasOccurrenceOverride ||
        draft.occurrenceTimeWindow == null) {
      _inputErrors.remove('occurrenceTimeWindow');
    }
    if (draft.timeWindow == null) _inputErrors.remove('timeWindow');
    _set(draft: draft, dirty: true);
    if (_checkOverlap == null) return;
    _advisoryTimer?.cancel();
    final sequence = ++_advisorySequence;
    _advisoryTimer = Timer(const Duration(milliseconds: 250), () async {
      final result = await _readAdvisory(draft);
      if (!canEdit || sequence != _advisorySequence) return;
      _set(overlaps: result.value, keepOverlap: false, failure: result.failure);
    });
  }

  void setInputError(String field, String? error) {
    if (!canEdit) return;
    if (error == null) {
      _inputErrors.remove(field);
    } else {
      _inputErrors[field] = error;
    }
    _set(dirty: true, showErrors: true);
  }

  void setCadence(TaskCadence cadence) {
    if (!canEdit || cadence == _state.draft.cadence) return;
    final d = _state.draft;
    change(
      d.copyWith(
        cadence: cadence,
        recurrenceEnabled: cadence != TaskCadence.oneTime,
        weeklyDays: cadence == TaskCadence.weekly
            ? WeeklyDays(1 << (d.date.weekday - 1))
            : null,
        streakEnabled: cadence == TaskCadence.daily ? d.streakEnabled : false,
        dayPeriod: cadence == TaskCadence.daily ? d.dayPeriod : null,
      ),
    );
  }

  void addTag(String name) {
    if (!canEdit) return;
    change(
      _state.draft.copyWith(
        tags: [
          ..._state.draft.tags,
          DraftTag(id: TagId(newId()), name: name),
        ],
      ),
    );
  }

  void removeTag(int index) {
    if (!canEdit) return;
    final items = [..._state.draft.tags]..removeAt(index);
    change(_state.draft.copyWith(tags: items));
  }

  void addSubtask() {
    if (!canEdit) return;
    change(
      _state.draft.copyWith(
        subtasks: [
          ..._state.draft.subtasks,
          DraftSubtask(id: SubtaskId(newId()), title: ''),
        ],
      ),
    );
  }

  void changeSubtask(int index, {String? title, bool? completed}) {
    if (!canEdit) return;
    final items = [..._state.draft.subtasks];
    items[index] = items[index].copyWith(title: title, completed: completed);
    change(_state.draft.copyWith(subtasks: items));
  }

  void removeSubtask(int index) {
    if (!canEdit) return;
    final items = [..._state.draft.subtasks]..removeAt(index);
    change(_state.draft.copyWith(subtasks: items));
  }

  void moveSubtask(int index, int target) {
    if (!canEdit) return;
    final items = [..._state.draft.subtasks];
    if (target < 0 || target >= items.length) return;
    final item = items.removeAt(index);
    items.insert(target, item);
    change(_state.draft.copyWith(subtasks: items));
  }

  DraftDismissal requestDismissal() => _state.isSaving
      ? DraftDismissal.blocked
      : _state.isDirty
      ? DraftDismissal.confirmDiscard
      : DraftDismissal.close;

  Future<bool> save() async {
    if (!canEdit) {
      return false;
    }
    _advisoryTimer?.cancel();
    _advisorySequence++;
    if (!canSave) {
      _set(showErrors: true);
      return false;
    }
    final draft = _state.draft;
    _set(isSaving: true);
    TaskResult<TaskSaveResult> result;
    try {
      if (_checkOverlap != null) {
        final advisory = await _readAdvisory(draft);
        if (_disposed) {
          return false;
        }
        _set(overlaps: advisory.value, keepOverlap: false);
      }
      result = await _save(draft);
    } catch (_) {
      result = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
    if (_disposed) {
      return false;
    }
    _set(
      isSaving: false,
      hasSaved: result.isSuccess,
      dirty: result.isSuccess ? false : null,
      failure: result.failure,
      showErrors: result.failure?.code == TaskFailureCode.validation,
    );
    return result.isSuccess;
  }

  @override
  void dispose() {
    _disposed = true;
    _loadSequence++;
    _advisorySequence++;
    _advisoryTimer?.cancel();
    trackingForm?.dispose();
    super.dispose();
  }
}
