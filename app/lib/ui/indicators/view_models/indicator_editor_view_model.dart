import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';

typedef IndicatorMeasureChoice = ({
  IndicatorMeasure measure,
  String? fieldTypeId,
  String? fieldId,
});

IndicatorMeasureChoice _choice(
  IndicatorMeasure measure, {
  String? fieldTypeId,
  String? fieldId,
}) => (measure: measure, fieldTypeId: fieldTypeId, fieldId: fieldId);

class IndicatorChoices {
  IndicatorChoices(
    List<TaskType> types,
    List<TrackedTask> tasks,
    List<Goal> goals, [
    TaskTags tags = const (names: {}, byTask: {}),
  ]) : tags = Map.unmodifiable(tags.names),
       usedTags = Set.unmodifiable(tags.byTask.values.expand((ids) => ids)),
       types = Map.unmodifiable({for (final type in types) type.id: type}),
       tasks = Map.unmodifiable({for (final task in tasks) task.id: task}),
       goals = Map.unmodifiable({
         for (final goal in goals) goal.id.value: goal,
       }),
       fields = Map.unmodifiable({
         for (final field in availableIndicatorFields(types))
           (field.type.id, field.field.id): field,
       });

  static Future<IndicatorChoices> load(LoadIndicators loader) async {
    final (types, tagged, goals) = await (
      loader.tracking.loadTypes(),
      loader.tracking.loadTaggedTasks(),
      loader.goals.goals.loadGoals(includeArchived: true),
    ).wait;
    return IndicatorChoices(types, tagged.tasks, goals, tagged.tags);
  }

  final Map<String, TaskType> types;
  final Map<String, TrackedTask> tasks;
  final Map<String, Goal> goals;

  /// Names by identity, in name order, and those on some task.
  final Map<String, String> tags;
  final Set<String> usedTags;
  final Map<(String?, String?), IndicatorField> fields;

  IndicatorField? fieldFor(IndicatorMeasureChoice choice) =>
      fields[(choice.fieldTypeId, choice.fieldId)];

  ({String? name, bool builtin}) sourceName(IndicatorSource source) {
    final id = source.id;
    return switch (source.kind) {
      IndicatorSourceKind.everything => (name: null, builtin: false),
      IndicatorSourceKind.tag => (name: tags[id], builtin: false),
      IndicatorSourceKind.task => (name: tasks[id]?.title, builtin: false),
      IndicatorSourceKind.goal => (
        name: goals[id]?.title.value,
        builtin: false,
      ),
      IndicatorSourceKind.type => (
        name: types[id]?.name,
        builtin: types[id]?.builtin ?? false,
      ),
    };
  }
}

class IndicatorEditorViewModel extends ChangeNotifier {
  IndicatorEditorViewModel(
    this._loader, {
    required this.id,
    required this._panelPeriod,
    required this.viewedPeriod,
    Indicator? original,
  }) {
    _fill(original);
  }

  final LoadIndicators _loader;
  final String id;
  IndicatorPeriod _panelPeriod;
  final IndicatorPeriod viewedPeriod;
  Indicator? _original;
  IndicatorChoices? _choices;
  late IndicatorMeasureChoice _measure;
  late IndicatorSource? _source;
  late IndicatorView _view;
  late IndicatorPeriod? _period;
  late bool _wide;
  late String _name;
  late Object _initial;
  bool _loading = false, _choicesUnavailable = false;
  bool _previewLoading = false, _previewUnavailable = false;
  bool _disposed = false;
  int _sequence = 0;
  IndicatorReading? _preview;
  bool _nameInvalid = false;

  IndicatorChoices? get choices => _choices;
  IndicatorMeasureChoice get measure => _measure;
  IndicatorSource? get source => _source;

  /// A saved chart of a goal that does not repeat is shown as progress.
  IndicatorView get view =>
      _view == IndicatorView.overTime &&
          _chosenGoal?.cadence == GoalCadence.fixed
      ? IndicatorView.progress
      : _view;
  Goal? get _chosenGoal => measure.measure == IndicatorMeasure.goal
      ? _choices?.goals[source?.id]
      : null;
  IndicatorPeriod? get period => _period;
  bool get wide => requiresWideIndicator(view) || _wide;
  bool get sizeChoice => !requiresWideIndicator(view);
  bool get periodChoice =>
      measure.measure != IndicatorMeasure.goal &&
      measure.measure != IndicatorMeasure.goalsReached &&
      measure.measure != IndicatorMeasure.overdueTasks;
  String get name => _name;
  bool get nameInvalid => _nameInvalid;
  bool get loading => _loading;
  bool get choicesUnavailable => _choicesUnavailable;
  bool get previewLoading => _previewLoading;
  bool get previewUnavailable => _previewUnavailable;
  IndicatorReading? get preview => _preview;
  bool get dirty => _snapshot != _initial;
  Object get _snapshot => (measure, source, _view, period, _wide, name);

  List<IndicatorMeasureChoice> get measures => [
    for (final measure in IndicatorMeasure.values)
      if (measure != IndicatorMeasure.field && measure != IndicatorMeasure.goal)
        _choice(measure),
    for (final field in _choices?.fields.values ?? const <IndicatorField>[])
      _choice(
        IndicatorMeasure.field,
        fieldTypeId: field.type.id,
        fieldId: field.field.id,
      ),
    if (measure.measure == IndicatorMeasure.field &&
        _choices?.fieldFor(measure) == null)
      measure,
    _choice(IndicatorMeasure.goal),
  ];

  /// The tags are a group of their own, after everything else.
  List<IndicatorSource> get sources {
    final all = _availableSources.toList();
    if (_source case final source? when !all.contains(source)) all.add(source);
    return [
      ...all.where((source) => source.kind != IndicatorSourceKind.tag),
      ...all.where((source) => source.kind == IndicatorSourceKind.tag),
    ];
  }

  Iterable<IndicatorSource> get _availableSources sync* {
    final catalog = _choices;
    if (measure.measure == IndicatorMeasure.goal) {
      for (final id in catalog?.goals.keys ?? const <String>[]) {
        yield IndicatorSource.goal(id);
      }
      return;
    }
    final typeId = measure.fieldTypeId;
    if (typeId == null) {
      yield const IndicatorSource.everything();
      if (measure.measure == IndicatorMeasure.goalsReached) return;
      for (final id in catalog?.types.keys ?? const <String>[]) {
        yield IndicatorSource.type(id);
      }
    } else if (catalog?.types.containsKey(typeId) ?? false) {
      yield IndicatorSource.type(typeId);
    }
    for (final task in catalog?.tasks.values ?? const <TrackedTask>[]) {
      if (typeId == null ||
          task.setup.type.id == typeId ||
          task.setup.history.any((setup) => setup.type.id == typeId)) {
        yield IndicatorSource.task(task.id);
      }
    }
    if (typeId != null || measure.measure == IndicatorMeasure.goalsReached) {
      return;
    }
    for (final id in catalog?.tags.keys ?? const <String>[]) {
      if (catalog!.usedTags.contains(id) ||
          _source == IndicatorSource.tag(id)) {
        yield IndicatorSource.tag(id);
      }
    }
  }

  Set<IndicatorView> get views => {
    for (final option in viewsFor(
      measure.measure,
      source ?? const IndicatorSource.everything(),
    ))
      if (option != IndicatorView.overTime || _offersOverTime) option,
  };

  bool get _offersOverTime {
    if (measure.measure != IndicatorMeasure.goal) {
      return (period ?? _panelPeriod) != IndicatorPeriod.day;
    }
    final goal = _chosenGoal;
    return goal != null && goal.cadence != GoalCadence.fixed;
  }

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _choicesUnavailable = false;
    _notify();
    try {
      _choices = await IndicatorChoices.load(_loader);
    } catch (_) {
      _choicesUnavailable = true;
    }
    _loading = false;
    if (!_choicesUnavailable) {
      await refreshPreview();
    } else {
      _notify();
    }
  }

  void setMeasure(IndicatorMeasureChoice choice) {
    if (choice == measure || !measures.contains(choice)) return;
    _measure = choice;
    final available = _availableSources.toList();
    if (!available.contains(source)) _source = available.firstOrNull;
    if (!periodChoice) _period = null;
    // A goal is first offered against its target.
    if (choice.measure == IndicatorMeasure.goal) _view = IndicatorView.progress;
    _keepValidView();
    unawaited(refreshPreview());
  }

  void setSource(IndicatorSource source) {
    if (!sources.contains(source) || source == _source) return;
    _source = source;
    _keepValidView();
    unawaited(refreshPreview());
  }

  void setPeriod(IndicatorPeriod? period) {
    if (!periodChoice || period == _period) return;
    _period = period;
    _keepValidView();
    unawaited(refreshPreview());
  }

  void setView(IndicatorView view) {
    if (!views.contains(view) || view == _view) return;
    _view = view;
    unawaited(refreshPreview());
  }

  void _keepValidView() {
    if (views.contains(_view)) return;
    _view = measure.measure == IndicatorMeasure.goal
        ? IndicatorView.progress
        : views.first;
  }

  void setWide(bool wide) {
    if (!sizeChoice || wide == _wide) return;
    _wide = wide;
    unawaited(refreshPreview());
  }

  void setName(String name) {
    _name = name;
    _nameInvalid = false;
    _notify();
  }

  void reset(Indicator original, {IndicatorPeriod? panelPeriod}) {
    _panelPeriod = panelPeriod ?? _panelPeriod;
    _fill(original);
    if (_choices != null) unawaited(refreshPreview());
  }

  void _fill(Indicator? original) {
    _original = original;
    _measure = _choice(
      original?.measure ?? IndicatorMeasure.completedTasks,
      fieldTypeId: original?.fieldTypeId,
      fieldId: original?.fieldId,
    );
    _source = original?.source ?? const IndicatorSource.everything();
    _view = original?.view ?? IndicatorView.number;
    _period = original?.period;
    _wide = (original?.wide ?? false) && !requiresWideIndicator(view);
    _name = original?.name ?? '';
    _nameInvalid = false;
    _initial = _snapshot;
  }

  Indicator? _indicator({String? customName}) {
    final source = _source;
    if (source == null) return null;
    return Indicator(
      id: id,
      measure: measure.measure,
      source: source,
      view: view,
      period: period,
      wide: wide,
      name: customName,
      fieldTypeId: measure.fieldTypeId,
      fieldId: measure.fieldId,
    );
  }

  Indicator? get automatic => _indicator();

  Indicator? result() {
    if (!dirty && _original != null) return _original;
    try {
      return _indicator(customName: name.trim().isEmpty ? null : name);
    } on IndicatorValidationException catch (error) {
      _nameInvalid = error.fields.containsKey('name');
      _notify();
      return null;
    }
  }

  Future<void> refreshPreview() async {
    if (_disposed) return;
    final sequence = ++_sequence;
    final indicator = automatic;
    _preview = null;
    _previewUnavailable = false;
    _previewLoading = indicator != null;
    _notify();
    if (indicator == null) return;
    try {
      final result = await _loader.execute([indicator], viewedPeriod);
      if (sequence != _sequence || _disposed) return;
      _preview = result.readings.single;
    } catch (_) {
      if (sequence != _sequence || _disposed) return;
      _previewUnavailable = true;
    }
    _previewLoading = false;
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
