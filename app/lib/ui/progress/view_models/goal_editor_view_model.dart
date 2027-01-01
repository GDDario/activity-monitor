import 'package:flutter/foundation.dart';
import 'package:app/domain/models/task.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// What the user has entered. Numbers stay text until saved.
@immutable
class GoalDraft {
  const GoalDraft({
    this.title = '',
    this.description = '',
    this.measure = GoalMeasureKind.time,
    this.direction = GoalDirection.atLeast,
    this.reading = GoalReading.latest,
    this.unit,
    this.cadence = GoalCadence.week,
    required this.startDate,
    this.endDate,
    this.hours = '',
    this.minutes = '',
    this.amount = '',
    this.links = const {},
    this.byType = false,
    this.typeId,
    this.fieldId,
    this.breaks = const [],
  });

  final String title, description;
  final GoalMeasureKind measure;

  /// Whether the target is a minimum or a limit.
  final GoalDirection direction;

  /// Which reading a level takes.
  final GoalReading reading;

  /// Unit of a numeric goal over chosen tasks; empty for metrics without one,
  /// `null` until chosen.
  final String? unit;
  final GoalCadence cadence;
  final LocalDate startDate;

  /// Only used by fixed goals.
  final LocalDate? endDate;

  /// The target of a time goal.
  final String hours, minutes;

  /// The target of any other goal.
  final String amount;

  /// The chosen metric, if the goal is numeric or a level, by linked task.
  final Map<TaskId, String?> links;

  /// Whether the goal counts every task of a type. Each choice keeps its own
  /// entries, and only the one in view is saved.
  final bool byType;
  final String? typeId;

  /// The field a number over a type adds up.
  final String? fieldId;

  /// Breaks the user manages; pauses follow the goal's state and are kept as
  /// stored.
  final List<GoalBreak> breaks;

  GoalDraft copyWith({
    String? title,
    String? description,
    GoalMeasureKind? measure,
    GoalDirection? direction,
    GoalReading? reading,
    String? Function()? unit,
    GoalCadence? cadence,
    LocalDate? startDate,
    LocalDate? Function()? endDate,
    String? hours,
    String? minutes,
    String? amount,
    Map<TaskId, String?>? links,
    bool? byType,
    String? typeId,
    String? Function()? fieldId,
    List<GoalBreak>? breaks,
  }) => GoalDraft(
    title: title ?? this.title,
    description: description ?? this.description,
    measure: measure ?? this.measure,
    direction: direction ?? this.direction,
    reading: reading ?? this.reading,
    unit: unit == null ? this.unit : unit(),
    cadence: cadence ?? this.cadence,
    startDate: startDate ?? this.startDate,
    endDate: endDate == null ? this.endDate : endDate(),
    hours: hours ?? this.hours,
    minutes: minutes ?? this.minutes,
    amount: amount ?? this.amount,
    links: links == null ? this.links : Map.unmodifiable(links),
    byType: byType ?? this.byType,
    typeId: typeId ?? this.typeId,
    fieldId: fieldId == null ? this.fieldId : fieldId(),
    breaks: breaks == null ? this.breaks : List.unmodifiable(breaks),
  );
}

/// A task as the picker offers it.
class GoalTaskOption {
  const GoalTaskOption({
    required this.id,
    required this.title,
    required this.selected,
    required this.retained,
    required this.needsUnit,
    required this.refusal,
    required this.metrics,
    required this.otherUnits,
    required this.metricId,
    required this.addsReadings,
    required this.creating,
  });
  final TaskId id;
  final String title;
  final bool selected;

  /// The stored goal already links this task, so it may stay linked even if it
  /// can no longer provide the measure; its past activity still counts.
  final bool retained;

  /// A numeric goal needs its unit before tasks can be chosen.
  final bool needsUnit;

  /// Why the task cannot provide the measure.
  final GoalTaskRefusal? refusal;

  /// The metrics of the task in the goal's unit.
  final List<TrackingMetric> metrics;

  /// The units of its metrics, when none is the goal's.
  final List<String> otherUnits;
  final String? metricId;
  final bool addsReadings;
  final bool creating;

  bool get enabled =>
      creating ||
      refusal != GoalTaskRefusal.oneTaskOnly &&
          (retained || !needsUnit && refusal == null);

  /// The chosen metric is one the task no longer records.
  bool get metricRetired =>
      metricId != null && !metrics.any((m) => m.id == metricId);
}

/// Creates a goal, or edits the goal [goalId].
///
/// The picker and [save] only accept tasks that can provide the measure
/// (REQ-GOL-018, REQ-GOL-019), because storage does not check it. The state is
/// never changed here, so pauses stay as stored.
class GoalEditorViewModel extends ChangeNotifier {
  GoalEditorViewModel(
    this.goals,
    this.tracking, {
    GoalId? goalId,
    required this.newId,
    required this.clock,
    this.startOfDay = deviceStartOfDay,
  }) : _stored = goalId != null {
    _id = goalId ?? GoalId(newId());
    _draft = GoalDraft(startDate: today);
  }

  final GoalRepository goals;
  final TrackingRepository tracking;
  final String Function() newId;
  final DateTime Function() clock;
  final StartOfDay startOfDay;

  late final GoalId _id;
  bool _stored;
  Goal? _original;
  late GoalDraft _draft;

  /// Whether the user chose what a new goal measures.
  bool _measureChosen = false;

  /// The target entries as loaded, to tell whether the target was changed.
  (String, String, String) _loadedTarget = ('', '', '');
  List<TrackedTask> _tasks = const [];
  final _pending = <TaskId, TaskDraft>{};
  bool isPending(TaskId id) => _pending.containsKey(id);
  TrackedTask _tracked(TaskDraft draft) => (
    id: draft.taskId.value,
    title: draft.title.trim(),
    setup: draft.tracking,
  );
  void stageTask(TaskDraft draft) {
    if (_stored || _saving || !canEdit || !draft.isNew) return;
    _pending[draft.taskId] = draft;
    _tasks = [..._tasks, _tracked(draft)];
    _metrics = {
      ..._metrics,
      draft.taskId: goalRecordedMetrics(draft.tracking, const []),
    };
    _levels = {
      ..._levels,
      draft.taskId: goalLevelMetrics(draft.tracking, const []),
    };
    toggleTask(draft.taskId, true);
  }

  Map<TaskId, List<TrackingMetric>> _metrics = const {};

  /// The numbers a level can read, by task.
  Map<TaskId, List<TrackingMetric>> _levels = const {};
  List<TaskType> _types = const [];

  /// The types a new task can have, with the units each provides.
  Map<TaskType, Set<String>> _typeUnits = const {};
  bool _loading = true, _saving = false, _dirty = false, _showErrors = false;
  bool _disposed = false;
  int _filled = 0;
  String? _loadFailure, _failure;

  LocalDate get today => localDateOf(clock(), startOfDay);
  GoalDraft get draft => _draft;

  /// Changes when the stored goal replaces the draft, so that entry fields can
  /// start over.
  int get filled => _filled;

  /// The stored goal being edited; `null` while creating.
  Goal? get original => _original;
  bool get creating => !_stored;
  List<GoalSuggestionTask> get _chosenTasks => [
    for (final task in _tasks)
      if (_draft.links.containsKey(TaskId(task.id)))
        (
          id: task.id,
          setup: task.setup,
          metrics: _metrics[TaskId(task.id)] ?? const [],
        ),
  ];
  GoalSuggestions get suggestions => goalSuggestions(
    !_draft.byType
        ? _chosenTasks
        : [if (sourceType case final type?) goalTypeSource(type)],
    levels: !_draft.byType,
  );

  /// Whether something is chosen for the goal to count.
  bool get hasSource =>
      _draft.byType ? sourceType != null : _draft.links.isNotEmpty;

  /// The chosen type, while it exists.
  TaskType? get sourceType =>
      _types.where((type) => type.id == _draft.typeId).firstOrNull;

  /// The types a goal can count: those not hidden, and the one already chosen.
  List<TaskType> get sourceTypes => [
    for (final type in _types)
      if (!type.hidden || type.id == _draft.typeId) type,
  ];

  /// The fields of the chosen type that add up.
  List<IndicatorField> get sourceFields => [
    if (sourceType case final type?) ...availableIndicatorFields([type]),
  ];

  IndicatorField? get _sourceField =>
      sourceFields.where((f) => f.field.id == _draft.fieldId).firstOrNull;

  /// The unit of a number: the one chosen, or that of the chosen field or of
  /// the number a level reads.
  String? get unit {
    if (_stored) return _draft.unit;
    if (_draft.byType) return _sourceField?.unit;
    return _draft.measure == GoalMeasureKind.level
        ? levelMetric?.unit
        : _draft.unit;
  }

  /// The number a level reads from its one task, while the task records it.
  TrackingMetric? get levelMetric {
    if (_draft.byType || _draft.links.length != 1) return null;
    final MapEntry(key: id, value: metricId) = _draft.links.entries.single;
    return _levels[id]?.where((m) => m.id == metricId).firstOrNull;
  }

  /// A saved level keeps its number; a newly linked task chooses one.
  bool get canChooseLevelNumber =>
      creating ||
      _draft.links.keys.every((id) => _draft.links[id] != _storedMetric(id));

  /// Whether the chosen tasks have numbers but are too many for a level.
  bool get levelNeedsOneTask =>
      !_stored &&
      !_draft.byType &&
      _draft.links.length > 1 &&
      _chosenTasks.any((t) => hasGoalReading(t.setup, t.metrics));

  /// Whether the chosen tasks cannot all provide the measure. It stays in the
  /// draft, unusable, until another is chosen or those tasks are removed.
  bool get measureCleared =>
      !_stored &&
      // A level needs its one task even before any is chosen.
      (hasSource || _draft.measure == GoalMeasureKind.level) &&
      !suggestions.measures.contains(_draft.measure);

  /// The same for the unit of a number that all of them still record.
  bool get unitCleared =>
      !_stored &&
      !_draft.byType &&
      _draft.links.isNotEmpty &&
      !measureCleared &&
      _draft.measure == GoalMeasureKind.metric &&
      _draft.unit != null &&
      !suggestions.units.contains(_draft.unit);

  /// The measures that some chosen task can provide but not all of them, and
  /// the unusable measure of the draft, with the tasks standing in the way.
  /// A task's units are only listed for a number.
  List<
    ({
      GoalMeasureKind measure,
      List<({String title, GoalTaskRefusal refusal, List<String> units})> tasks,
    })
  >
  get unsharedMeasures {
    if (_stored || _draft.byType) return const [];
    final chosen = _chosenTasks;
    final available = goalSuggestions(chosen).measures;
    final each = [
      for (final task in chosen) goalSuggestions([task]).measures,
    ];
    return [
      for (final kind in creatableGoalMeasures)
        if (chosen.isNotEmpty &&
            !available.contains(kind) &&
            (kind == _draft.measure || each.any((m) => m.contains(kind))))
          (measure: kind, tasks: _obstacles(kind, chosen)),
      if (_draft.measure == GoalMeasureKind.level && measureCleared)
        (
          measure: GoalMeasureKind.level,
          tasks: [
            for (final task in chosen)
              if (!hasGoalReading(task.setup, task.metrics))
                (
                  title: _tasks.firstWhere((t) => t.id == task.id).title,
                  refusal: GoalTaskRefusal.noMetric,
                  units: const <String>[],
                ),
          ],
        ),
    ];
  }

  /// A task without any number to add is to blame before differing units are.
  List<({String title, GoalTaskRefusal refusal, List<String> units})>
  _obstacles(GoalMeasureKind kind, List<GoalSuggestionTask> chosen) {
    final all = _allObstacles(kind, chosen);
    final without = [
      for (final task in all)
        if (task.refusal != GoalTaskRefusal.unitMismatch) task,
    ];
    return without.isEmpty ? all : without;
  }

  List<({String title, GoalTaskRefusal refusal, List<String> units})>
  _allObstacles(GoalMeasureKind kind, List<GoalSuggestionTask> chosen) => [
    for (final task in chosen)
      if (_obstacle(kind, task) case final refusal?)
        (
          title: _tasks.firstWhere((t) => t.id == task.id).title,
          refusal: refusal,
          units: refusal == GoalTaskRefusal.unitMismatch
              ? ({
                  for (final m in task.metrics)
                    if (m.additive) m.unit,
                }.toList()..sort())
              : const <String>[],
        ),
  ];

  /// Tasks with numbers in different units have none of them to blame.
  GoalTaskRefusal? _obstacle(GoalMeasureKind kind, GoalSuggestionTask task) {
    if (kind != GoalMeasureKind.metric) {
      return goalTaskRefusal(kind, null, task.setup, task.metrics);
    }
    if (task.metrics.isEmpty) return GoalTaskRefusal.noMetric;
    return task.metrics.any((m) => m.additive)
        ? GoalTaskRefusal.unitMismatch
        : GoalTaskRefusal.onlyReadings;
  }

  /// What a number without a unit counts on the chosen tasks.
  GoalCounted? get counted => goalCounted([
    if (!_draft.byType)
      for (final task in _chosenTasks)
        (setup: task.setup, metricId: _draft.links[TaskId(task.id)])
    else if (sourceType case final type?)
      (setup: TrackingSetup(type: type), metricId: _draft.fieldId),
  ]);

  bool get loading => _loading;
  bool get saving => _saving;
  bool get dirty => _dirty;
  bool get showErrors => _showErrors;
  String? get loadFailure => _loadFailure;

  /// Why the latest save failed: `conflict`, `notFound`, `archived`,
  /// `validation`, or `storageUnavailable`.
  String? get failure => _failure;

  /// Archived goals are read-only (REQ-GOL-025).
  bool get canEdit =>
      !_loading &&
      _loadFailure == null &&
      _original?.state != GoalState.archived;

  bool get hasTasks => _tasks.isNotEmpty;

  /// The units a numeric goal can be measured in: those of the tasks, and those
  /// a new task could provide (REQ-GOL-019).
  List<String> get units => _stored || _draft.links.isEmpty
      ? ({
          ?_draft.unit,
          for (final metrics in _metrics.values)
            for (final metric in metrics)
              if (metric.additive) metric.unit,
          for (final units in _typeUnits.values) ...units,
        }.toList()..sort())
      : (suggestions.units.toList()..sort());

  /// The types whose new tasks could provide the chosen unit, while no task
  /// can.
  List<TaskType> get typesToCreate =>
      _draft.measure != GoalMeasureKind.metric ||
          options.any((o) => !o.needsUnit && o.refusal == null)
      ? const []
      : [
          for (final MapEntry(key: type, value: units) in _typeUnits.entries)
            if (units.contains(_draft.unit)) type,
        ];

  List<GoalTaskOption> get options => [for (final t in _tasks) _option(t)];

  Future<void> load() => _read(keepDraft: false);

  /// Fetches what is stored now, after a [failure]. A stored goal replaces the
  /// draft; a goal not stored yet keeps it, without tasks that are gone.
  Future<void> reload() {
    // A conflict on creation means an earlier attempt did store the goal.
    if (_failure == 'conflict') _stored = true;
    return _read(keepDraft: !_stored);
  }

  Future<void> _read({required bool keepDraft}) async {
    _loading = true;
    _loadFailure = null;
    _notify();
    try {
      await _readTasks();
      if (_stored) {
        _fill(await goals.loadGoal(_id));
      } else if (keepDraft) {
        _draft = _draft.copyWith(
          links: {
            for (final entry in _draft.links.entries)
              if (_tasks.any((t) => t.id == entry.key.value))
                entry.key: entry.value,
          },
        );
      }
      if (!keepDraft) {
        _dirty = false;
        _showErrors = false;
      }
      _failure = null;
    } on GoalFailure catch (e) {
      _loadFailure = e.code;
    } catch (_) {
      // Reported without details, which could hold what the user recorded.
      _loadFailure = 'storageUnavailable';
    }
    _loading = false;
    _notify();
  }

  Future<void> _readTasks() async {
    final tasks = await tracking.loadTasks();
    final types = await tracking.loadTypes();
    _types = types;
    // Some metrics, such as exercise repetitions, only show in the history.
    final logs = await tracking.loadLogs({
      for (final t in tasks) t.id,
    }, startOfDay: startOfDay);
    _tasks = [...tasks, ..._pending.values.map(_tracked)];
    _typeUnits = {
      for (final type in types)
        if (!type.hidden) type: goalTypeUnits(type),
    };
    final history = {
      for (final task in _tasks)
        task: [
          for (final log in logs)
            if (log.taskId == task.id) log,
        ],
    };
    _metrics = {
      for (final MapEntry(key: task, value: logs) in history.entries)
        TaskId(task.id): goalRecordedMetrics(task.setup, logs),
    };
    _levels = {
      for (final MapEntry(key: task, value: logs) in history.entries)
        TaskId(task.id): goalLevelMetrics(task.setup, logs),
    };
  }

  void _fill(Goal goal) {
    _original = goal;
    _filled++;
    final current = _currentTarget(goal);
    final time = goal.measure.kind == GoalMeasureKind.time;
    final hours = current == null ? 0 : current ~/ 3600;
    _draft = GoalDraft(
      title: goal.title.value,
      description: goal.description ?? '',
      measure: goal.measure.kind,
      direction: goal.measure.direction,
      reading: goal.measure.reading ?? GoalReading.latest,
      unit: goal.measure.unit,
      cadence: goal.cadence,
      startDate: goal.startDate,
      endDate: goal.endDate,
      hours: time && current != null ? '$hours' : '',
      minutes: time && current != null
          ? _plain((current - hours * 3600) / 60)
          : '',
      amount: !time && current != null ? _plain(current) : '',
      links: Map.unmodifiable({
        for (final link in goal.tasks) link.taskId: link.metricId,
      }),
      byType: goal.sourceTypeId != null,
      typeId: goal.sourceTypeId,
      fieldId: goal.sourceFieldId,
      breaks: List.unmodifiable(
        goal.breaks.where((b) => b.kind == GoalBreakKind.manual),
      ),
    );
    _loadedTarget = (_draft.hours, _draft.minutes, _draft.amount);
  }

  /// The target applying today, or the first one before the goal starts.
  double? _currentTarget(Goal goal) {
    if (goal.targets.isEmpty) return null;
    final from = _periodStart(
      goal.cadence,
      goal.startDate,
      today.compareTo(goal.startDate) < 0 ? goal.startDate : today,
    );
    return (goal.targets
                .where((t) => t.effectiveFrom.compareTo(from) <= 0)
                .lastOrNull ??
            goal.targets.first)
        .target;
  }

  void setTitle(String value) => _change(_draft.copyWith(title: value));
  void setDescription(String value) =>
      _change(_draft.copyWith(description: value));

  /// Only a new goal can choose what it measures: stored targets and results
  /// are in its measure.
  void setMeasure(GoalMeasureKind measure) {
    _measureChosen = true;
    if (_stored || measure == _draft.measure) return;
    var next = _draft.copyWith(
      measure: measure,
      direction: _directionFor(measure),
      hours: '',
      minutes: '',
      amount: '',
    );
    if (next.byType) {
      next = _withField(next);
    } else {
      next = next.copyWith(unit: () => null);
      next = next.copyWith(links: _updatedMetrics(next));
    }
    _change(next);
  }

  void setDirection(GoalDirection direction) {
    if (_stored || !goalMeasureHasDirection(_draft.measure)) return;
    _change(_draft.copyWith(direction: direction));
  }

  void setReading(GoalReading reading) {
    if (_stored) return;
    _change(_draft.copyWith(reading: reading));
  }

  /// The chosen direction, where [measure] has one to choose.
  GoalDirection _directionFor(GoalMeasureKind measure) =>
      goalMeasureHasDirection(measure)
      ? _draft.direction
      : GoalDirection.atLeast;

  /// Chooses between chosen tasks and every task of a type.
  void setByType(bool byType) {
    if (_stored || byType == _draft.byType) return;
    var next = _draft.copyWith(byType: byType);
    if (byType) {
      next = _withField(next);
    } else if (next.measure == GoalMeasureKind.metric) {
      // The measure or unit may have changed while the tasks were out of view.
      next = next.copyWith(
        links: {
          for (final MapEntry(key: id, value: metricId) in next.links.entries)
            id: _matchingMetric(id, next.unit, metricId),
        },
      );
    }
    _change(next);
  }

  void setSourceType(String id) {
    if (_stored || id == _draft.typeId) return;
    final first = _draft.typeId == null;
    _change(_withField(_draft.copyWith(typeId: id, fieldId: () => null)));
    // As for a first task that cannot provide the opening measure.
    if (first && !_measureChosen && !_hasTarget && measureCleared) {
      if (suggestions.suggestions.firstOrNull case final suggestion?) {
        _apply(suggestion, _draft.cadence);
      }
    }
  }

  void setSourceField(String id) {
    if (_stored) return;
    _change(_draft.copyWith(fieldId: () => id));
  }

  /// [draft] keeping its field, or taking the only one its type has.
  GoalDraft _withField(GoalDraft draft) {
    final type = _types.where((t) => t.id == draft.typeId).firstOrNull;
    if (type == null || draft.measure != GoalMeasureKind.metric) return draft;
    final fields = availableIndicatorFields([type]);
    return fields.length == 1 && draft.fieldId == null
        ? draft.copyWith(fieldId: () => fields.single.field.id)
        : draft;
  }

  void setUnit(String unit) {
    if (_stored || unit == _draft.unit) return;
    final next = _draft.copyWith(unit: () => unit);
    _change(next.copyWith(links: _updatedMetrics(next)));
  }

  /// The target stays the user's, unless it was typed for another measure.
  void chooseSuggestion(GoalSuggestion suggestion) {
    if (_stored) return;
    _measureChosen = true;
    _apply(suggestion, suggestion.cadence);
  }

  void _apply(GoalSuggestion suggestion, GoalCadence cadence) {
    final same = suggestion.measure == _draft.measure;
    final next = _draft.copyWith(
      measure: suggestion.measure,
      direction: _directionFor(suggestion.measure),
      cadence: cadence,
      hours: same ? null : '',
      minutes: same ? null : '',
      amount: same ? null : '',
    );
    _change(
      next.byType
          ? next.copyWith(
              fieldId: suggestion.measure == GoalMeasureKind.metric
                  ? () => suggestion.metrics[next.typeId]
                  : null,
            )
          : next.copyWith(
              unit: () => suggestion.unit,
              links: {
                for (final id in next.links.keys)
                  id: suggestion.metrics[id.value],
              },
            ),
    );
  }

  void setCadence(GoalCadence cadence) =>
      _change(_draft.copyWith(cadence: cadence));
  void setStartDate(LocalDate date) =>
      _change(_draft.copyWith(startDate: date));
  void setEndDate(LocalDate? date) =>
      _change(_draft.copyWith(endDate: () => date));
  void setHours(String value) => _change(_draft.copyWith(hours: value));
  void setMinutes(String value) => _change(_draft.copyWith(minutes: value));
  void setAmount(String value) => _change(_draft.copyWith(amount: value));

  void toggleTask(TaskId id, bool selected) {
    final option = options.where((o) => o.id == id).firstOrNull;
    if (option == null || selected && !option.enabled) return;
    final links = {..._draft.links};
    if (!selected) {
      links.remove(id);
    } else if (!links.containsKey(id)) {
      links[id] = !_readsNumber(_draft.measure)
          ? null
          : _storedMetric(id) ?? option.metrics.firstOrNull?.id;
    }
    final first = selected && _draft.links.isEmpty;
    _change(_draft.copyWith(links: links));
    // The measure a new goal opens with is not the user's choice, so a first
    // task that cannot provide it brings its own.
    if (first && !_measureChosen && !_hasTarget && measureCleared) {
      if (suggestions.suggestions.firstOrNull case final suggestion?) {
        _apply(suggestion, _draft.cadence);
      }
    }
  }

  bool get _hasTarget =>
      _draft.hours.isNotEmpty ||
      _draft.minutes.isNotEmpty ||
      _draft.amount.isNotEmpty;

  void chooseMetric(TaskId id, String metricId) {
    final option = options.where((o) => o.id == id).firstOrNull;
    if (option == null ||
        !option.selected ||
        metricId != _storedMetric(id) &&
            !option.metrics.any((m) => m.id == metricId)) {
      return;
    }
    final level = _draft.measure == GoalMeasureKind.level;
    if (level && !canChooseLevelNumber) return;
    final before = unit;
    final next = _draft.copyWith(links: {..._draft.links, id: metricId});
    final sameUnit =
        !level ||
        _levels[id]?.where((m) => m.id == metricId).firstOrNull?.unit == before;
    // A level's target was typed for the number it read.
    _change(sameUnit ? next : next.copyWith(amount: ''));
  }

  /// Adds a break of today, to be adjusted.
  void addBreak() => _change(
    _draft.copyWith(
      breaks: [
        ..._draft.breaks,
        GoalBreak(
          id: newId(),
          kind: GoalBreakKind.manual,
          from: today,
          until: today,
        ),
      ],
    ),
  );

  /// Moving the start past the end takes the end with it.
  void editBreak(String id, {LocalDate? from, LocalDate? until}) => _change(
    _draft.copyWith(
      breaks: [
        for (final b in _draft.breaks)
          if (b.id != id)
            b
          else
            GoalBreak(
              id: id,
              kind: b.kind,
              from: from ?? b.from,
              until:
                  until ??
                  (from != null && from.compareTo(b.until!) > 0
                      ? from
                      : b.until),
            ),
      ],
    ),
  );

  void removeBreak(String id) => _change(
    _draft.copyWith(
      breaks: [
        for (final b in _draft.breaks)
          if (b.id != id) b,
      ],
    ),
  );

  /// Why the draft cannot be saved, as a code per field: `title`,
  /// `description`, `unit`, `endDate`, `tasks`, `source`, `field`, `target`, and
  /// `breaks.<id>`.
  Map<String, String> get errors => _build().errors;

  /// Stores the draft. Returns whether it was stored; otherwise the draft is
  /// kept and [errors] or [failure] say why. A new goal with a blank title is
  /// stored with [suggestedTitle], which the draft does not keep: it follows
  /// later changes.
  Future<bool> save({String? suggestedTitle}) async {
    if (_saving || !canEdit) return false;
    _saving = true;
    _failure = null;
    _notify();
    var saved = false;
    try {
      // Task types may have changed since the picker was filled.
      await _readTasks();
      final goal = _build(suggestedTitle: suggestedTitle).goal;
      _showErrors = goal == null;
      if (goal != null) {
        await goals.saveGoal(
          goal,
          expected: _original?.revision,
          newTasks: [
            for (final entry in _pending.entries)
              if (!_draft.byType && _draft.links.containsKey(entry.key))
                entry.value,
          ],
        );
        saved = true;
        _dirty = false;
      }
    } on GoalFailure catch (e) {
      _failure = e.fields['state'] == 'archived'
          ? 'archived'
          : e.fields.values.contains('notFound')
          ? 'taskNotFound'
          : e.code;
    } catch (_) {
      _failure = 'storageUnavailable';
    }
    _saving = false;
    _notify();
    return saved;
  }

  /// The goal the draft describes, or why there is none.
  ({Goal? goal, Map<String, String> errors}) _build({String? suggestedTitle}) {
    final draft = _draft;
    final original = _original;
    final errors = <String, String>{};
    if (measureCleared) errors['measure'] = 'required';
    if (unitCleared) errors['unit'] = 'required';

    final changed =
        original == null ||
        (draft.hours, draft.minutes, draft.amount) != _loadedTarget;
    double? target;
    if (changed) {
      final (value, error) = _enteredTarget();
      target = value;
      if (error != null) errors['target'] = error;
    }
    final endDate = draft.cadence == GoalCadence.fixed ? draft.endDate : null;
    // The only period of an ended fixed goal is closed, and a revision must not
    // change closed results (REQ-GOL-023).
    if (original != null &&
        changed &&
        endDate != null &&
        endDate.compareTo(today) < 0) {
      errors['target'] = 'closed';
    }

    // A saved goal keeps its source, even one that no longer exists.
    final byType = draft.byType;
    final metric = draft.measure == GoalMeasureKind.metric;
    final level = draft.measure == GoalMeasureKind.level;
    if (byType) {
      if (original == null) {
        if (draft.typeId == null) {
          errors['source'] = 'required';
        } else if (sourceType == null) {
          errors['source'] = 'notFound';
        } else if (metric && !measureCleared && _sourceField == null) {
          errors['field'] = 'required';
        }
      }
    } else if (draft.links.isEmpty) {
      errors['tasks'] = 'required';
    } else {
      for (final MapEntry(key: id, value: metricId) in draft.links.entries) {
        final task = _tasks.where((t) => t.id == id.value).firstOrNull;
        if (task == null) {
          errors['tasks'] = 'notFound';
        } else if (!(original?.tasks.any(
                  (link) => link.taskId == id && link.metricId == metricId,
                ) ??
                false) &&
            !_accepts(
              draft,
              task,
              original == null && !_readsNumber(draft.measure)
                  ? null
                  : metricId,
            )) {
          errors['tasks'] = 'incompatible';
        }
      }
    }

    // A placeholder stands in for a missing target, so that the goal still
    // reports every other field.
    final targets = original == null
        ? [GoalTarget(draft.startDate, target ?? 1)]
        : _retargeted(original.targets, draft.cadence, draft.startDate);
    final breaks = [
      ...?original?.breaks.where((b) => b.kind != GoalBreakKind.manual),
      ...draft.breaks,
    ];
    Goal? goal;
    try {
      goal = Goal(
        id: _id,
        title: draft.title.trim().isEmpty && original == null
            ? suggestedTitle ?? draft.title
            : draft.title,
        description: draft.description.trim().isEmpty
            ? null
            : draft.description,
        measure:
            original?.measure ??
            GoalMeasure(
              draft.measure,
              unit: metric || level ? unit : null,
              direction: draft.direction,
              reading: level ? draft.reading : null,
            ),
        cadence: draft.cadence,
        startDate: draft.startDate,
        endDate: endDate,
        state: original?.state ?? GoalState.active,
        archivedOn: original?.archivedOn,
        revision: original?.revision ?? 0,
        sourceTypeId: original != null
            ? original.sourceTypeId
            : byType
            ? draft.typeId
            : null,
        sourceFieldId: original != null
            ? original.sourceFieldId
            : byType && metric && draft.typeId != null
            ? draft.fieldId
            : null,
        tasks: [
          if (!byType)
            for (final entry in draft.links.entries)
              GoalTaskLink(
                entry.key,
                // A new goal may still hold metrics of an earlier measure.
                metricId: original == null && !_readsNumber(draft.measure)
                    ? null
                    : entry.value,
              ),
        ],
        targets: targets,
        breaks: breaks,
      );
      if (original != null && changed && target != null) {
        goal = goal.reviseTarget(target, today);
      } else if (original == null && target != null) {
        // Validates the entered value itself.
        goal = goal.copyWith(targets: [GoalTarget(draft.startDate, target)]);
      }
    } on GoalValidationException catch (e) {
      goal = null;
      for (final MapEntry(key: field, value: code) in e.fields.entries) {
        final parts = field.split('.');
        switch (parts.first) {
          case 'targets':
            errors.putIfAbsent('target', () => code);
          case 'breaks' when parts.length > 1:
            errors['breaks.${breaks[int.parse(parts[1])].id}'] = code;
          case 'tasks':
            errors.putIfAbsent('tasks', () => code);
          default:
            errors[field] = code;
        }
      }
    }
    // Over a type, the unit and the field are chosen as one.
    if (byType && original == null) {
      errors.remove('unit');
      errors.remove('sourceField');
    }
    return (goal: errors.isEmpty ? goal : null, errors: errors);
  }

  /// The entered target, in seconds for time goals, or why it is not one.
  (double?, String?) _enteredTarget() {
    final double? value;
    if (_draft.measure == GoalMeasureKind.time) {
      final hours = _draft.hours.trim(), minutes = _draft.minutes.trim();
      if (hours.isEmpty && minutes.isEmpty) return (null, 'required');
      final h = hours.isEmpty ? 0 : int.tryParse(hours);
      final m = minutes.isEmpty ? 0 : int.tryParse(minutes);
      value = h == null || m == null || h < 0 || m < 0
          ? null
          : h * 3600.0 + m * 60.0;
    } else {
      final amount = _draft.amount.trim();
      if (amount.isEmpty) return (null, 'required');
      value = double.tryParse(amount.replaceAll(',', '.'));
    }
    if (value == null || !value.isFinite || value <= 0) {
      return (null, 'invalid');
    }
    if (_draft.measure == GoalMeasureKind.completionRate &&
        (value < 1 || value > 100)) {
      return (null, 'rateRange');
    }
    final counts =
        _draft.measure == GoalMeasureKind.sessions ||
        _draft.measure == GoalMeasureKind.activeDays ||
        _draft.measure == GoalMeasureKind.occurrences ||
        _draft.measure == GoalMeasureKind.finishedTasks;
    if (counts && value != value.roundToDouble()) return (null, 'notWhole');
    return (value, null);
  }

  GoalTaskOption _option(TrackedTask task) {
    final id = TaskId(task.id);
    final all = _metrics[id] ?? const <TrackingMetric>[];
    final additive = [
      for (final m in all)
        if (m.additive) m,
    ];
    final selectedMetric = _draft.links[id];
    final retainedReading =
        _draft.links.containsKey(id) && selectedMetric == _storedMetric(id)
        ? all.where((m) => m.id == selectedMetric && !m.additive).firstOrNull
        : null;
    final metric = _draft.measure == GoalMeasureKind.metric;
    final level = _draft.measure == GoalMeasureKind.level;
    final readings = _levels[id] ?? const <TrackingMetric>[];
    final needsUnit = metric && _draft.unit == null;
    final matching = metric
        ? [
            for (final m in additive)
              if (m.unit == _draft.unit) m,
            ?retainedReading,
          ]
        : level
        ? [
            for (final m in readings)
              if (_draft.unit == null || m.unit == _draft.unit) m,
          ]
        : const <TrackingMetric>[];
    final taken =
        level &&
        _stored &&
        _draft.links.isNotEmpty &&
        !_draft.links.containsKey(id);
    final refusal = taken
        ? GoalTaskRefusal.oneTaskOnly
        : needsUnit && additive.isNotEmpty
        ? null
        : goalTaskRefusal(
            _draft.measure,
            _draft.unit,
            task.setup,
            level ? readings : all,
          );
    return GoalTaskOption(
      id: id,
      title: task.title,
      selected: _draft.links.containsKey(id),
      retained: _original?.tasks.any((t) => t.taskId == id) ?? false,
      needsUnit: needsUnit,
      refusal: refusal,
      metrics: matching,
      otherUnits: refusal == GoalTaskRefusal.unitMismatch
          ? ({for (final m in additive) m.unit}.toList()..sort())
          : const [],
      metricId: _draft.links[id],
      addsReadings: retainedReading != null,
      creating: creating,
    );
  }

  /// Whether [task] may be linked with [metricId].
  bool _accepts(GoalDraft draft, TrackedTask task, String? metricId) {
    final id = TaskId(task.id);
    if (_original?.tasks.any((t) => t.taskId == id && t.metricId == metricId) ??
        false) {
      return true;
    }
    final level = draft.measure == GoalMeasureKind.level;
    final metrics =
        (level ? _levels : _metrics)[id] ?? const <TrackingMetric>[];
    if (goalTaskRefusal(draft.measure, draft.unit, task.setup, metrics) !=
        null) {
      return false;
    }
    if (level) {
      return metrics.any(
        (m) => m.id == metricId && (draft.unit == null || m.unit == draft.unit),
      );
    }
    return draft.measure != GoalMeasureKind.metric ||
        metrics.any(
          (m) => m.additive && m.id == metricId && m.unit == draft.unit,
        );
  }

  String? _storedMetric(TaskId id) =>
      _original?.tasks.where((t) => t.taskId == id).firstOrNull?.metricId;

  /// [metricId] while the task has it in [unit], otherwise one that it has.
  String? _matchingMetric(TaskId id, String? unit, String? metricId) {
    final matching = [
      for (final m in _metrics[id] ?? const <TrackingMetric>[])
        if (m.additive && m.unit == unit) m.id,
    ];
    return matching.contains(metricId) ? metricId : matching.firstOrNull;
  }

  /// Keep every link while choosing a matching metric where one exists.
  Map<TaskId, String?> _updatedMetrics(GoalDraft draft) {
    final links = <TaskId, String?>{};
    for (final id in draft.links.keys) {
      links[id] = switch (draft.measure) {
        GoalMeasureKind.metric =>
          _metrics[id]
              ?.where((m) => m.additive && m.unit == draft.unit)
              .firstOrNull
              ?.id,
        GoalMeasureKind.level => _levels[id]?.firstOrNull?.id,
        _ => null,
      };
    }
    return links;
  }

  void _change(GoalDraft next) {
    if (_saving || !canEdit) return;
    _draft = next;
    _dirty = true;
    // A conflict or a lost goal lasts until reloaded.
    if (_failure == 'storageUnavailable' || _failure == 'validation') {
      _failure = null;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Whether each linked task of [measure] chooses one of its numbers.
bool _readsNumber(GoalMeasureKind measure) =>
    measure == GoalMeasureKind.metric || measure == GoalMeasureKind.level;

/// A fixed goal is a single period beginning on its start date.
LocalDate _periodStart(
  GoalCadence cadence,
  LocalDate startDate,
  LocalDate date,
) => cadence == GoalCadence.fixed
    ? startDate
    : GoalPeriod.containing(cadence, date).range.start;

/// Stored revisions fitted to a possibly different cadence and start date. Of
/// revisions now falling in one period the latest remains, and the earliest
/// reaches back to the first period, which needs a target (REQ-GOL-021).
List<GoalTarget> _retargeted(
  List<GoalTarget> targets,
  GoalCadence cadence,
  LocalDate startDate,
) {
  final byPeriod = <LocalDate, double>{
    for (final t in targets)
      _periodStart(cadence, startDate, t.effectiveFrom): t.target,
  };
  final first = _periodStart(cadence, startDate, startDate);
  if (byPeriod.isNotEmpty) {
    final earliest = byPeriod.keys.reduce(
      (a, b) => a.compareTo(b) <= 0 ? a : b,
    );
    if (earliest.compareTo(first) > 0) {
      byPeriod[first] = byPeriod.remove(earliest)!;
    }
  }
  return [
    for (final entry in byPeriod.entries) GoalTarget(entry.key, entry.value),
  ];
}

/// A number as it can be typed back.
String _plain(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';
