import 'dart:math' as math;

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/count_occurrences.dart';
import 'package:app/domain/use_cases/ensure_task_occurrences.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

enum IndicatorStatus { ready, nothingPlanned, noGoals, sourceMissing }

enum IndicatorMissingSource { task, type, field, goal, tag }

/// How many periods of one goal are shown over time.
const _goalPeriods = 12;

class IndicatorEntry {
  const IndicatorEntry({
    this.id,
    this.title,
    this.value,
    this.goal,
    this.builtinTitle = false,
    this.date,
  });

  /// Both are null for the aggregate of entries outside the top five.
  final String? id, title;
  final double? value;
  final GoalStanding? goal;
  final bool builtinTitle;
  final LocalDate? date;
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
    this.periods = const [],
    this.sourceName,
    this.fieldName,
    this.builtinSource = false,
    this.builtinField = false,
    this.fieldRemoved = false,
    this.rows = const [],
  });

  final Indicator indicator;

  /// Calendar span. A One goal reading uses [goal]'s own period.
  final IndicatorSpan span;

  IndicatorView get view {
    if (indicator.view != IndicatorView.overTime) return indicator.view;
    // A goal has periods of its own, whatever the panel is viewed by.
    if (goal case final standing?) {
      return standing.goal.cadence == GoalCadence.fixed
          ? IndicatorView.progress
          : IndicatorView.overTime;
    }
    return span.parts.isEmpty ? IndicatorView.number : IndicatorView.overTime;
  }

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

  /// The latest periods of one goal shown over time, oldest first.
  final List<GoalPeriodResult> periods;

  /// The last of [periods] while it is still running.
  GoalPeriodResult? get openPeriod {
    final last = periods.lastOrNull;
    if (last == null ||
        goal?.goal.state == GoalState.archived ||
        last.result == GoalResult.onBreak ||
        span.isPast && last.end!.compareTo(span.elapsed.end) <= 0) {
      return null;
    }
    return last;
  }

  /// What makes [value], only in a detailed calculation.
  final List<IndicatorRow> rows;
}

/// Plain data sent to the worker. [startOfDay] is a top-level or static function.
class IndicatorCalculation {
  const IndicatorCalculation({
    required this.indicators,
    required this.viewed,
    required this.today,
    this.currentDay,
    this.isPast = false,
    required this.startOfDay,
    this.tasks = const [],
    this.tags = const (names: {}, byTask: {}),
    this.types = const [],
    this.logs = const [],
    this.slots = const [],
    this.schedules = const [],
    this.goals = const [],
    this.detailed = false,
  });

  /// Whether each reading also lists its rows.
  final bool detailed;
  final List<Indicator> indicators;
  final IndicatorPeriod viewed;
  final LocalDate today;
  final LocalDate? currentDay;
  final bool isPast;
  final StartOfDay startOfDay;
  final List<TrackedTask> tasks;
  final TaskTags tags;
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
      if (field.summary == MetricSummary.total && isRecordedField(type, field))
        _indicatorField(type, field),
];

IndicatorField _indicatorField(TaskType type, TrackingField field) {
  final name = trackingMetricName(type, field);
  return (type: type, field: field, label: name.label, unit: name.unit);
}

/// Field indicators select by the log's type later, after loading history.
bool indicatorIncludesTask(
  Indicator indicator,
  TrackedTask task,
  TaskTags tags,
) => switch (indicator.source.kind) {
  IndicatorSourceKind.everything => true,
  IndicatorSourceKind.type =>
    indicator.measure == IndicatorMeasure.field ||
        task.setup.type.id == indicator.source.id,
  IndicatorSourceKind.task => task.id == indicator.source.id,
  IndicatorSourceKind.goal => false,
  IndicatorSourceKind.tag =>
    tags.byTask[task.id]?.contains(indicator.source.id) ?? false,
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
          indicator.measure == IndicatorMeasure.openTasks ||
                  indicator.measure == IndicatorMeasure.overdueTasks
              ? input.currentDay ?? input.today
              : input.today,
          isPast:
              input.isPast &&
              indicator.measure != IndicatorMeasure.openTasks &&
              indicator.measure != IndicatorMeasure.overdueTasks,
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
  late final _schedules = {
    for (final snapshot in input.schedules) snapshot.task.id.value: snapshot,
  };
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
    if (source.kind == IndicatorSourceKind.tag &&
        !input.tags.names.containsKey(source.id)) {
      return _missing(indicator, span, IndicatorMissingSource.tag);
    }
    if (indicator.measure == IndicatorMeasure.goal ||
        indicator.measure == IndicatorMeasure.goalsReached) {
      return _readGoal(indicator, span);
    }

    final tasks = input.tasks.where(
      (task) => indicatorIncludesTask(indicator, task, input.tags),
    );
    if (indicator.measure == IndicatorMeasure.completionRate) {
      return _readRate(indicator, span, tasks);
    }
    if (indicator.measure == IndicatorMeasure.openTasks ||
        indicator.measure == IndicatorMeasure.overdueTasks) {
      return _readOutstanding(indicator, span, tasks);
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
          recordedField(_types[indicator.fieldTypeId]!, field.field.id) == null,
      unit: measure == IndicatorMeasure.trackedTime ? 'seconds' : field?.unit,
      wholeNumber: field == null
          ? measure != IndicatorMeasure.trackedTime
          : trackingMetricIsWhole(field.field),
      rows: !input.detailed
          ? const []
          : measure == IndicatorMeasure.completedTasks
          ? _completedRows(tasks, span.range)
          : _taskRows(measure, span.range, tasks, values),
    );
  }

  List<IndicatorRow> _completedRows(
    Iterable<TrackedTask> tasks,
    LocalDateRange range,
  ) => _byDay([
    for (final task in tasks)
      for (final slot in _completedSlots(_slots[task.id] ?? const []))
        if (range.contains(slot.effectiveDate))
          _occurrenceRow(task, slot, IndicatorOccurrenceState.done),
  ]);

  /// Each task that added something, largest first.
  List<IndicatorRow> _taskRows(
    IndicatorMeasure measure,
    LocalDateRange range,
    Iterable<TrackedTask> tasks,
    _TaskValues values,
  ) {
    final rows = <IndicatorTaskRow>[];
    for (final task in tasks) {
      final days = values[task.id];
      if (days == null) continue;
      final amount = _sumIn(measure, days, range);
      if (amount == 0) continue;
      rows.add(
        IndicatorTaskRow(
          taskId: task.id,
          title: task.title,
          amount: amount,
          days: measure == IndicatorMeasure.activeDays
              ? List.unmodifiable(
                  days.keys.where(range.contains).toList()..sort(),
                )
              : const [],
        ),
      );
    }
    rows.sort(
      (a, b) => _largestFirst(
        (a.amount, a.title, a.taskId),
        (b.amount, b.title, b.taskId),
      ),
    );
    return List.unmodifiable(rows);
  }

  /// Overdue is what the overdue measure counts; a missed occurrence that a
  /// later one replaced is only planned.
  IndicatorOccurrenceState _stateOf(TrackedTask task, OccurrenceSlot slot) {
    final today = input.currentDay ?? input.today;
    if (slot.completed) return IndicatorOccurrenceState.done;
    if (slot.effectiveDate.compareTo(today) > 0) {
      return IndicatorOccurrenceState.stillToCome;
    }
    return _overdueDay(task, today) == (slot.effectiveDate, slot.scheduledDate)
        ? IndicatorOccurrenceState.overdue
        : IndicatorOccurrenceState.planned;
  }

  IndicatorOccurrenceRow _occurrenceRow(
    TrackedTask task,
    OccurrenceSlot slot,
    IndicatorOccurrenceState state,
  ) => IndicatorOccurrenceRow(
    taskId: task.id,
    title: task.title,
    date: slot.effectiveDate,
    scheduledDate: slot.scheduledDate,
    state: state,
  );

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
    var found = totalField(type, fieldId, const []);
    final byTask = <String, _DailyValues>{};
    for (final task in input.tasks) {
      final logs = typeFieldLogs(type.id, fieldId, _logs[task.id] ?? const []);
      if (logs.isEmpty) continue;
      found ??= totalField(type, fieldId, logs);
      final days = <LocalDate, double>{};
      for (final point in typeFieldPoints(fieldId, task.setup, logs)) {
        _add(days, localDateOf(point.at, input.startOfDay), point.value);
      }
      byTask[task.id] = days;
    }
    return (
      found == null ? null : _indicatorField(found.type, found.field),
      byTask,
    );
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
      rows: input.detailed ? _plannedRows(tasks, span.elapsed) : const [],
    );
  }

  List<IndicatorRow> _plannedRows(
    Iterable<TrackedTask> tasks,
    LocalDateRange range,
  ) {
    final byId = {for (final task in tasks) task.id: task};
    return _byDay([
      for (final slot in listOccurrences(
        taskIds: byId.keys.toSet(),
        slots: input.slots,
        schedules: input.schedules,
        range: range,
      ))
        _occurrenceRow(
          byId[slot.taskId.value]!,
          slot,
          _stateOf(byId[slot.taskId.value]!, slot),
        ),
    ]);
  }

  IndicatorReading _readOutstanding(
    Indicator indicator,
    IndicatorSpan span,
    Iterable<TrackedTask> tasks,
  ) {
    final today = input.currentDay ?? input.today;
    final values = <String, _DailyValues>{};
    final items = <(TrackedTask, LocalDate, LocalDate)>[];
    for (final task in tasks) {
      final days = indicator.measure == IndicatorMeasure.overdueTasks
          ? [?_overdueDay(task, today)]
          : _openDays(task.id, LocalDateRange(today, span.range.end));
      for (final (day, scheduled) in days) {
        _add(values.putIfAbsent(task.id, () => {}), day, 1);
        items.add((task, day, scheduled));
      }
    }
    items.sort((a, b) {
      final day = a.$2.compareTo(b.$2);
      return day != 0 ? day : a.$1.title.compareTo(b.$1.title);
    });
    return IndicatorReading(
      indicator: indicator,
      span: span,
      value: items.length.toDouble(),
      sourceName: _sourceName(indicator.source),
      builtinSource: _isBuiltinSource(indicator.source),
      entries: switch (indicator.view) {
        IndicatorView.list => List.unmodifiable([
          for (final (task, day, _) in items.take(5))
            IndicatorEntry(id: task.id, title: task.title, date: day),
        ]),
        IndicatorView.ranking => _rank(
          indicator,
          LocalDateRange(LocalDate(1, 1, 1), span.range.end),
          tasks,
          values,
        ),
        _ => const [],
      },
      rows: !input.detailed
          ? const []
          : List.unmodifiable([
              for (final (task, day, scheduled) in items)
                IndicatorOccurrenceRow(
                  taskId: task.id,
                  title: task.title,
                  date: day,
                  scheduledDate: scheduled,
                  state: indicator.measure == IndicatorMeasure.overdueTasks
                      ? IndicatorOccurrenceState.overdue
                      : day.compareTo(today) > 0
                      ? IndicatorOccurrenceState.stillToCome
                      : IndicatorOccurrenceState.planned,
                ),
            ]),
    );
  }

  /// The planned occurrences of [range] still to be done: the day each is on
  /// and the day its schedule gave it.
  List<(LocalDate, LocalDate)> _openDays(String taskId, LocalDateRange range) {
    final slots = _slots[taskId] ?? const <OccurrenceSlot>[];
    final snapshot = _schedules[taskId];
    return [
      for (final slot in slots)
        if (!slot.completed &&
            !slot.deleted &&
            range.contains(slot.effectiveDate))
          (slot.effectiveDate, slot.scheduledDate),
      if (snapshot != null)
        for (final (date, _) in expandTaskSchedule(
          snapshot,
          range,
          excludedSlots: {for (final slot in slots) slot.scheduledDate},
        ))
          (date, date),
    ];
  }

  /// The day of the occurrence of [task] still waiting, if any. Only the last one
  /// of the schedule that came due counts: it replaces the earlier ones for good,
  /// also after it is completed or deleted. Also gives its scheduled day.
  (LocalDate, LocalDate)? _overdueDay(TrackedTask task, LocalDate today) {
    if (task.setup.finished) return null;
    final slots = _slots[task.id] ?? const <OccurrenceSlot>[];
    OccurrenceSlot? due;
    for (final slot in slots) {
      if (slot.effectiveDate.compareTo(today) <= 0 &&
          (due == null ||
              slot.scheduledDate.compareTo(due.scheduledDate) > 0)) {
        due = slot;
      }
    }
    // A day never opened has no slot, and may be later than every stored one.
    final snapshot = _schedules[task.id];
    final unopened = snapshot == null
        ? null
        : _latestScheduled(snapshot, today, {
            for (final slot in slots) slot.scheduledDate,
          }, due?.scheduledDate);
    if (unopened != null) {
      return unopened.compareTo(today) < 0 ? (unopened, unopened) : null;
    }
    if (due == null || due.completed || due.deleted) return null;
    return due.effectiveDate.compareTo(today) < 0
        ? (due.effectiveDate, due.scheduledDate)
        : null;
  }

  /// The last day of the schedule through [today] that has no stored slot, not
  /// before [notBefore]. Walks back from today rather than expanding the history.
  LocalDate? _latestScheduled(
    TaskScheduleSnapshot snapshot,
    LocalDate today,
    Set<LocalDate> excluded,
    LocalDate? notBefore,
  ) {
    final periods = [
      ...snapshot.history,
      SchedulePeriod(snapshot.task.schedule),
    ];
    for (final period in periods.reversed) {
      final schedule = period.schedule;
      if (!schedule.recurrenceEnabled) continue;
      final effective = schedule.effectiveFrom ?? schedule.startDate;
      final from = notBefore != null && notBefore.compareTo(effective) > 0
          ? notBefore
          : effective;
      var date = period.until != null && period.until!.compareTo(today) <= 0
          ? period.until!.addDays(-1)
          : today;
      while (date.compareTo(from) >= 0 &&
          date.compareTo(schedule.startDate) >= 0) {
        final closure = snapshot.task.tracking.closures
            .where((closure) => closure.contains(date))
            .firstOrNull;
        if (closure != null) {
          if (closure.from.compareTo(from) <= 0) break;
          date = closure.from.addDays(-1);
          continue;
        }
        if (schedule.matches(date) &&
            snapshot.task.tracking.allowsDate(date) &&
            !excluded.contains(date)) {
          return date;
        }
        if (date == from || date == schedule.startDate) break;
        date = date.addDays(-1);
      }
    }
    return null;
  }

  String? _sourceName(IndicatorSource source) => switch (source.kind) {
    IndicatorSourceKind.task => _tasks[source.id]?.title,
    IndicatorSourceKind.type => _types[source.id]?.name,
    IndicatorSourceKind.tag => input.tags.names[source.id],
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
        ]..sort(
          (a, b) =>
              _largestFirst((a.value, a.title, a.id), (b.value, b.title, b.id)),
        );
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
          GoalMeasureKind.time ||
          GoalMeasureKind.metric ||
          GoalMeasureKind.level => false,
          _ => true,
        },
        goal: goal,
        periods:
            indicator.view == IndicatorView.overTime &&
                goal.goal.cadence != GoalCadence.fixed
            ? _latestPeriods(goal.progress)
            : const [],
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
      // An open level can already be met, unlike a limit.
      return !open ||
          goal.measure.kind == GoalMeasureKind.level ||
          (goal.measure.direction != GoalDirection.atMost &&
              goal.measure.kind != GoalMeasureKind.completionRate);
    }).toList();
    final reached = counted.where(_isReached).length;
    return IndicatorReading(
      indicator: indicator,
      span: span,
      value: counted.isEmpty ? null : reached.toDouble(),
      whole: counted.length.toDouble(),
      status: counted.isEmpty ? IndicatorStatus.noGoals : IndicatorStatus.ready,
      rows: input.detailed
          ? List.unmodifiable([
              for (final goal in active)
                IndicatorGoalRow(
                  goal,
                  counted: counted.contains(goal),
                  reached: counted.contains(goal) && _isReached(goal),
                ),
            ])
          : const [],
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

List<GoalPeriodResult> _latestPeriods(GoalProgress progress) {
  final periods = [...progress.history, ?progress.current];
  return List.unmodifiable(
    periods.skip(math.max(0, periods.length - _goalPeriods)),
  );
}

bool _isReached(GoalStanding standing) =>
    switch (standing.progress.current!.result) {
      GoalResult.met || GoalResult.exceeded => true,
      _ => false,
    };

int _largestFirst((double, String, String) a, (double, String, String) b) {
  final value = b.$1.compareTo(a.$1);
  if (value != 0) return value;
  final name = a.$2.toLowerCase().compareTo(b.$2.toLowerCase());
  return name != 0 ? name : a.$3.compareTo(b.$3);
}

List<IndicatorRow> _byDay(List<IndicatorOccurrenceRow> rows) {
  rows.sort((a, b) {
    final day = a.date.compareTo(b.date);
    return day != 0 ? day : a.title.compareTo(b.title);
  });
  return List.unmodifiable(rows);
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

Iterable<OccurrenceSlot> _completedSlots(List<OccurrenceSlot> slots) =>
    slots.where((slot) => slot.completed && !slot.deleted);

_DailyValues _completedByDay(List<OccurrenceSlot> slots) {
  final days = <LocalDate, double>{};
  for (final slot in _completedSlots(slots)) {
    _add(days, slot.effectiveDate, 1);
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
