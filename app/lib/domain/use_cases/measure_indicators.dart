import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/count_occurrences.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

enum IndicatorStatus { ready, nothingPlanned, noGoals, sourceMissing }

enum IndicatorMissingSource { task, type, field, goal }

class IndicatorEntry {
  const IndicatorEntry({
    this.id,
    this.title,
    this.value,
    this.goal,
    this.builtinTitle = false,
  });

  /// Both are null for the aggregate of entries outside the top five.
  final String? id, title;
  final double? value;
  final GoalStanding? goal;
  final bool builtinTitle;
}

class IndicatorReading {
  const IndicatorReading({
    required this.indicator,
    required this.span,
    this.value,
    this.previous,
    this.whole,
    this.parts = const [],
    this.partWholes = const [],
    this.entries = const [],
    this.unit,
    this.wholeNumber = true,
    this.status = IndicatorStatus.ready,
    this.missingSource,
    this.goal,
    this.sourceName,
    this.fieldName,
    this.builtinSource = false,
    this.builtinField = false,
    this.fieldRemoved = false,
  });

  final Indicator indicator;

  /// Calendar span. A One goal reading uses [goal]'s own period.
  final IndicatorSpan span;

  IndicatorView get view =>
      indicator.view == IndicatorView.overTime && span.parts.isEmpty
      ? IndicatorView.number
      : indicator.view;

  /// Time is in seconds. Completion rate and its comparison are fractions
  /// from zero to one, and [whole] is the number of planned occurrences.
  final double? value, previous, whole;

  /// Values in the same order as [span.parts], when showing a chart. A
  /// completion rate is null where nothing was planned through the calculation
  /// date; other measures are never null.
  final List<double?> parts;

  /// The planned occurrences of each part of a completion rate.
  final List<double> partWholes;
  final List<IndicatorEntry> entries;
  final String? unit;
  final bool wholeNumber;
  final IndicatorStatus status;
  final IndicatorMissingSource? missingSource;

  /// Source labels for the localized automatic title.
  final String? sourceName, fieldName;
  final bool builtinSource, builtinField;

  /// The type no longer has the field; its recorded values still count.
  final bool fieldRemoved;

  /// A single goal uses its own current period and preserves its state.
  final GoalStanding? goal;
}

/// Plain data sent to the worker. [startOfDay] is a top-level or static function.
class IndicatorCalculation {
  const IndicatorCalculation({
    required this.indicators,
    required this.viewed,
    required this.today,
    this.isPast = false,
    required this.startOfDay,
    this.tasks = const [],
    this.types = const [],
    this.logs = const [],
    this.slots = const [],
    this.schedules = const [],
    this.goals = const [],
  });

  final List<Indicator> indicators;
  final IndicatorPeriod viewed;
  final LocalDate today;
  final bool isPast;
  final StartOfDay startOfDay;
  final List<TrackedTask> tasks;
  final List<TaskType> types;
  final List<ActivityLog> logs;
  final List<OccurrenceSlot> slots;
  final List<TaskScheduleSnapshot> schedules;
  final List<GoalStanding> goals;
}

typedef IndicatorField = ({
  TaskType type,
  TrackingField field,
  String label,
  String unit,
});

List<IndicatorField> availableIndicatorFields(Iterable<TaskType> types) => [
  for (final type in types)
    for (final field in type.fields)
      if (field.summary == MetricSummary.total && _isRecordedField(type, field))
        _indicatorField(type, field),
];

bool _isRecordedField(TaskType type, TrackingField field) =>
    field.scope == FieldScope.log &&
    field.id != type.sessionDurationField?.id &&
    (field.numeric ||
        field.kind == FieldKind.episodes ||
        field.kind == FieldKind.checklist);

IndicatorField _indicatorField(TaskType type, TrackingField field) {
  final name = trackingMetricName(type, field);
  return (type: type, field: field, label: name.label, unit: name.unit);
}

TrackingField? _fieldOf(TaskType type, String fieldId) => type.fields
    .where((field) => field.id == fieldId && _isRecordedField(type, field))
    .firstOrNull;

/// Field indicators select by the log's type later, after loading history.
bool indicatorIncludesTask(Indicator indicator, TrackedTask task) =>
    switch (indicator.source.kind) {
      IndicatorSourceKind.everything => true,
      IndicatorSourceKind.type =>
        indicator.measure == IndicatorMeasure.field ||
            task.setup.type.id == indicator.source.id,
      IndicatorSourceKind.task => task.id == indicator.source.id,
      IndicatorSourceKind.goal => false,
    };

/// Calculates one reading per indicator on the calling isolate.
List<IndicatorReading> calculateIndicators(IndicatorCalculation input) {
  final activity = _Activity(input);
  return [
    for (final indicator in input.indicators)
      activity.read(
        indicator,
        IndicatorSpan(
          indicator.period ?? input.viewed,
          input.today,
          isPast: input.isPast,
        ),
      ),
  ];
}

typedef _DailyValues = Map<LocalDate, double>;
typedef _TaskValues = Map<String, _DailyValues>;

class _Activity {
  _Activity(this.input);

  final IndicatorCalculation input;
  late final _tasks = {for (final task in input.tasks) task.id: task};
  late final _types = {for (final type in input.types) type.id: type};
  late final _goals = {
    for (final standing in input.goals) standing.goal.id.value: standing,
  };
  late final _logs = _groupBy(input.logs, (log) => log.taskId);
  late final _slots = _groupBy(input.slots, (slot) => slot.taskId.value);
  final _values = <IndicatorMeasure, _TaskValues>{};
  final _fields = <(String, String), (IndicatorField?, _TaskValues)>{};

  IndicatorReading read(Indicator indicator, IndicatorSpan span) {
    final source = indicator.source;
    if (source.kind == IndicatorSourceKind.task &&
        !_tasks.containsKey(source.id)) {
      return _missing(indicator, span, IndicatorMissingSource.task);
    }
    if (source.kind == IndicatorSourceKind.type &&
        !_types.containsKey(source.id)) {
      return _missing(indicator, span, IndicatorMissingSource.type);
    }
    if (indicator.measure == IndicatorMeasure.goal ||
        indicator.measure == IndicatorMeasure.goalsReached) {
      return _readGoal(indicator, span);
    }

    final tasks = input.tasks.where(
      (task) => indicatorIncludesTask(indicator, task),
    );
    if (indicator.measure == IndicatorMeasure.completionRate) {
      return _readRate(indicator, span, tasks);
    }

    IndicatorField? field;
    final _TaskValues values;
    if (indicator.measure == IndicatorMeasure.field) {
      final type = _types[indicator.fieldTypeId];
      if (type == null) {
        return _missing(indicator, span, IndicatorMissingSource.type);
      }
      (field, values) = _fields.putIfAbsent((
        type.id,
        indicator.fieldId!,
      ), () => _fieldValues(type, indicator.fieldId!));
      if (field == null) {
        return _missing(indicator, span, IndicatorMissingSource.field);
      }
    } else {
      values = _values.putIfAbsent(
        indicator.measure,
        () => _activityValues(indicator.measure),
      );
    }

    final measure = indicator.measure;
    final daily = <LocalDate, double>{};
    for (final task in tasks) {
      for (final entry
          in values[task.id]?.entries ??
              const <MapEntry<LocalDate, double>>[]) {
        if (measure == IndicatorMeasure.activeDays) {
          daily[entry.key] = 1;
        } else {
          _add(daily, entry.key, entry.value);
        }
      }
    }
    return IndicatorReading(
      indicator: indicator,
      span: span,
      value: _sumIn(measure, daily, span.range),
      previous: _sumIn(measure, daily, span.previous),
      parts: indicator.view == IndicatorView.overTime
          ? List.unmodifiable([
              for (final part in span.parts) _sumIn(measure, daily, part),
            ])
          : const [],
      entries: indicator.view == IndicatorView.ranking
          ? _rank(indicator, span.range, tasks, values)
          : const [],
      sourceName: _sourceName(source),
      builtinSource: _isBuiltinSource(source),
      fieldName: field?.label,
      builtinField: field?.type.builtin ?? false,
      fieldRemoved:
          field != null &&
          _fieldOf(_types[indicator.fieldTypeId]!, field.field.id) == null,
      unit: measure == IndicatorMeasure.trackedTime ? 'seconds' : field?.unit,
      wholeNumber: field == null
          ? measure != IndicatorMeasure.trackedTime
          : trackingMetricIsWhole(field.field),
    );
  }

  _TaskValues _activityValues(IndicatorMeasure measure) {
    if (measure == IndicatorMeasure.completedTasks) {
      return {
        for (final entry in _slots.entries)
          entry.key: _completedByDay(entry.value),
      };
    }
    return {
      for (final entry in _logs.entries)
        entry.key: _logsByDay(measure, entry.value),
    };
  }

  _DailyValues _logsByDay(IndicatorMeasure measure, List<ActivityLog> logs) {
    final days = <LocalDate, double>{};
    for (final log in logs) {
      switch (measure) {
        case IndicatorMeasure.trackedTime:
          for (final portion in allocateLogTime(
            log,
            startOfDay: input.startOfDay,
          ).entries) {
            _add(days, portion.key, portion.value);
          }
        case IndicatorMeasure.sessions:
          _add(days, localDateOf(log.recordedAt, input.startOfDay), 1);
        case IndicatorMeasure.activeDays:
          for (final date in logActivityDates(log, input.startOfDay)) {
            days[date] = 1;
          }
        default:
          throw ArgumentError.value(measure, 'measure');
      }
    }
    return days;
  }

  (IndicatorField?, _TaskValues) _fieldValues(TaskType type, String fieldId) {
    final current = _fieldOf(type, fieldId);
    IndicatorField? field =
        current != null && current.summary == MetricSummary.total
        ? _indicatorField(type, current)
        : null;
    final byTask = <String, _DailyValues>{};
    for (final task in input.tasks) {
      final logs = <ActivityLog>[];
      for (final log in _logs[task.id] ?? const <ActivityLog>[]) {
        if (log.type.id != type.id || log.values[fieldId] == null) continue;
        final recorded = _fieldOf(log.type, fieldId);
        if (recorded == null) continue;
        logs.add(log);
        if (recorded.summary == MetricSummary.total) {
          field ??= _indicatorField(log.type, recorded);
        }
      }
      if (logs.isEmpty) continue;
      final metric = trackingMetrics(
        task.setup,
        logs,
      ).where((metric) => metric.id == fieldId).firstOrNull;
      final days = <LocalDate, double>{};
      for (final point in metric?.points ?? const <MetricPoint>[]) {
        _add(days, localDateOf(point.at, input.startOfDay), point.value);
      }
      byTask[task.id] = days;
    }
    return (field, byTask);
  }

  IndicatorReading _readRate(
    Indicator indicator,
    IndicatorSpan span,
    Iterable<TrackedTask> tasks,
  ) {
    final taskIds = {for (final task in tasks) task.id};
    OccurrenceCounts count(LocalDateRange range) => countOccurrences(
      taskIds: taskIds,
      slots: input.slots,
      schedules: input.schedules,
      range: range,
    );

    // Bars need each day; only the elapsed ones are counted, so no part
    // reaches past them.
    final days = indicator.view == IndicatorView.overTime
        ? countOccurrencesByDay(
            taskIds: taskIds,
            slots: input.slots,
            schedules: input.schedules,
            range: span.elapsed,
          )
        : null;
    final (value, whole) = _rate(
      days == null ? count(span.elapsed) : _countsIn(days, span.elapsed),
    );
    final parts = [
      if (days != null)
        for (final part in span.parts) _rate(_countsIn(days, part)),
    ];
    return IndicatorReading(
      indicator: indicator,
      span: span,
      value: value,
      previous: _rate(count(span.previous)).$1,
      whole: whole,
      parts: List.unmodifiable([for (final (rate, _) in parts) rate]),
      partWholes: List.unmodifiable([
        for (final (_, planned) in parts) planned,
      ]),
      sourceName: _sourceName(indicator.source),
      builtinSource: _isBuiltinSource(indicator.source),
      wholeNumber: false,
      status: value == null
          ? IndicatorStatus.nothingPlanned
          : IndicatorStatus.ready,
    );
  }

  String? _sourceName(IndicatorSource source) => switch (source.kind) {
    IndicatorSourceKind.task => _tasks[source.id]?.title,
    IndicatorSourceKind.type => _types[source.id]?.name,
    _ => null,
  };

  bool _isBuiltinSource(IndicatorSource source) =>
      source.kind == IndicatorSourceKind.type &&
      (_types[source.id]?.builtin ?? false);

  List<IndicatorEntry> _rank(
    Indicator indicator,
    LocalDateRange range,
    Iterable<TrackedTask> tasks,
    _TaskValues values,
  ) {
    final byType = indicator.source.kind == IndicatorSourceKind.everything;
    final groups = <String, List<double>>{};
    final titles = <String, String>{};
    for (final task in tasks) {
      final type = _types[task.setup.type.id] ?? task.setup.type;
      final id = byType ? type.id : task.id;
      titles[id] = byType ? type.name : task.title;
      final days = values[task.id];
      if (days == null) continue;
      (groups[id] ??= []).addAll(_valuesIn(days, range));
    }
    final ranked =
        [
          for (final entry in groups.entries)
            if (_sum(indicator.measure, entry.value) case final total
                when total != 0)
              (id: entry.key, title: titles[entry.key]!, value: total),
        ]..sort((a, b) {
          final value = b.value.compareTo(a.value);
          if (value != 0) return value;
          final name = a.title.toLowerCase().compareTo(b.title.toLowerCase());
          return name != 0 ? name : a.id.compareTo(b.id);
        });
    return List.unmodifiable([
      for (final item in ranked.take(5))
        IndicatorEntry(
          id: item.id,
          title: item.title,
          value: item.value,
          builtinTitle: byType && (_types[item.id]?.builtin ?? false),
        ),
      if (ranked.length > 5)
        IndicatorEntry(
          value: _sum(
            indicator.measure,
            ranked.skip(5).expand((item) => groups[item.id]!),
          ),
        ),
    ]);
  }

  IndicatorReading _readGoal(Indicator indicator, IndicatorSpan span) {
    if (indicator.measure == IndicatorMeasure.goal) {
      final goal = _goals[indicator.source.id];
      if (goal == null) {
        return _missing(indicator, span, IndicatorMissingSource.goal);
      }
      final current = goal.progress.current;
      final measure = goal.goal.measure;
      return IndicatorReading(
        indicator: indicator,
        span: span,
        value: current?.actual,
        whole: current?.target,
        unit: measure.kind == GoalMeasureKind.time ? 'seconds' : measure.unit,
        wholeNumber: switch (measure.kind) {
          GoalMeasureKind.time || GoalMeasureKind.metric => false,
          _ => true,
        },
        goal: goal,
      );
    }

    final active = input.goals
        .where(
          (goal) =>
              goal.goal.state == GoalState.active &&
              goal.goal.startDate.compareTo(input.today) <= 0 &&
              goal.progress.current != null,
        )
        .toList();
    final counted = active.where((standing) {
      final goal = standing.goal;
      final end = standing.progress.current!.end;
      final open =
          end == null ||
          end.compareTo(input.today) > 0 ||
          !input.isPast && end == input.today;
      return !open ||
          (goal.measure.direction != GoalDirection.atMost &&
              goal.measure.kind != GoalMeasureKind.completionRate);
    }).toList();
    final reached = counted
        .where(
          (goal) => switch (goal.progress.current!.result) {
            GoalResult.met || GoalResult.exceeded => true,
            _ => false,
          },
        )
        .length;
    return IndicatorReading(
      indicator: indicator,
      span: span,
      value: counted.isEmpty ? null : reached.toDouble(),
      whole: counted.length.toDouble(),
      status: counted.isEmpty ? IndicatorStatus.noGoals : IndicatorStatus.ready,
      entries: indicator.view == IndicatorView.list || counted.isEmpty
          ? List.unmodifiable([
              for (final goal in active)
                IndicatorEntry(
                  id: goal.goal.id.value,
                  title: goal.goal.title.value,
                  value: goal.progress.current!.actual,
                  goal: goal,
                ),
            ])
          : const [],
    );
  }
}

IndicatorReading _missing(
  Indicator indicator,
  IndicatorSpan span,
  IndicatorMissingSource reason,
) => IndicatorReading(
  indicator: indicator,
  span: span,
  status: IndicatorStatus.sourceMissing,
  missingSource: reason,
);

Map<String, List<T>> _groupBy<T>(Iterable<T> items, String Function(T) key) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    (groups[key(item)] ??= []).add(item);
  }
  return groups;
}

/// A rate, null with nothing planned, and how many were planned.
(double?, double) _rate(OccurrenceCounts counts) => (
  counts.planned == 0 ? null : counts.completed / counts.planned,
  counts.planned.toDouble(),
);

OccurrenceCounts _countsIn(
  Map<LocalDate, OccurrenceCounts> days,
  LocalDateRange range,
) {
  var planned = 0, completed = 0;
  for (final MapEntry(key: date, value: counts) in days.entries) {
    if (!range.contains(date)) continue;
    planned += counts.planned;
    completed += counts.completed;
  }
  return (planned: planned, completed: completed);
}

_DailyValues _completedByDay(List<OccurrenceSlot> slots) {
  final days = <LocalDate, double>{};
  for (final slot in slots) {
    if (slot.completed && !slot.deleted) _add(days, slot.effectiveDate, 1);
  }
  return days;
}

void _add(_DailyValues days, LocalDate date, double value) =>
    days.update(date, (prior) => prior + value, ifAbsent: () => value);

Iterable<double> _valuesIn(_DailyValues days, LocalDateRange range) sync* {
  for (final entry in days.entries) {
    if (range.contains(entry.key)) yield entry.value;
  }
}

double _sumIn(
  IndicatorMeasure measure,
  _DailyValues days,
  LocalDateRange range,
) => _sum(measure, _valuesIn(days, range));

double _sum(IndicatorMeasure measure, Iterable<double> values) =>
    sumContributions(
      measure == IndicatorMeasure.trackedTime
          ? GoalMeasureKind.time
          : GoalMeasureKind.metric,
      values,
    );
