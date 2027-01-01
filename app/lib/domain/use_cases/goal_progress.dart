import 'dart:math' as math;

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// A goal and where it stands.
typedef GoalStanding = ({Goal goal, GoalProgress progress});

/// The calculated outcome of a period; never stored (REQ-GOL-025).
enum GoalResult { inProgress, met, exceeded, notMet, onBreak }

enum GoalNoticeKind {
  taskNoLongerRecordsTime,
  metricNoLongerRecorded,
  addsReadings,
}

/// A notice about a linked task and how it contributes to the goal.
typedef GoalNotice = ({TaskId taskId, GoalNoticeKind kind});

/// One period of a goal: a calendar period of a recurring goal, or the whole
/// span of a fixed one.
class GoalPeriodResult {
  const GoalPeriodResult({
    required this.start,
    required this.end,
    required this.target,
    required this.actual,
    required this.result,
    this.isLevel = false,
    this.isLimit = false,
    this.planned,
    this.completed,
  });
  final LocalDate start;

  /// Last day, included; `null` for a fixed goal without an end date.
  final LocalDate? end;

  /// `null` when no target revision applies yet.
  final double? target;

  /// In seconds for time goals; `null` when there is no reading.
  final double? actual;
  final bool isLevel;

  /// Whether the target is a limit to stay within.
  final bool isLimit;
  final int? planned, completed;

  /// `null` for a closed period without a target or reading.
  final GoalResult? result;

  /// Never below zero; `null` without a target or reading, and for a level.
  double? get remaining => switch ((target, actual)) {
    (final target?, final actual?) when !isLevel => math.max(
      0,
      target - actual,
    ),
    _ => null,
  };

  /// May exceed 100; `null` without a reading or positive target, or for a
  /// level or limit (REQ-GOL-035). A rate is already a percentage.
  double? get percent => isLimit ? null : barPercent;

  /// How much of the target or limit the progress bar shows.
  double? get barPercent => switch ((target, actual)) {
    _ when planned != null => actual,
    (final target?, final actual?) when target > 0 && !isLevel =>
      actual / target * 100,
    _ => null,
  };
}

/// How many closed eligible periods reached their target (REQ-GOL-038).
class GoalConsistency {
  const GoalConsistency(this.met, this.eligible);
  final int met;

  /// Always positive.
  final int eligible;
  double get rate => met / eligible;
}

/// Where a goal stands on a given date.
class GoalProgress {
  GoalProgress({
    this.current,
    List<GoalPeriodResult> history = const [],
    this.consistency,
    this.expected,
    this.pacePerDay,
    this.pacePerWeek,
    List<GoalNotice> notices = const [],
    this.sourceType,
    this.sourceProblem,
    this.sourceNotice,
    Set<String> contributors = const {},
    Map<TaskId, LocalDate> finished = const {},
  }) : history = List.unmodifiable(history),
       notices = List.unmodifiable(notices),
       contributors = Set.unmodifiable(contributors),
       finished = Map.unmodifiable(finished);

  /// The type a goal over a type counts; `null` if it no longer exists.
  final TaskType? sourceType;
  final GoalSourceProblem? sourceProblem;

  /// What changed on the type since the goal was made.
  final GoalNoticeKind? sourceNotice;

  /// The tasks that counted within the span of a goal over a type.
  final Set<String> contributors;

  /// The tasks a finished tasks goal counts in the current period, with the day
  /// each one was finished.
  final Map<TaskId, LocalDate> finished;

  /// The calendar period containing today, or the single period of a fixed
  /// goal, even after it ended. `null` before the first period begins.
  final GoalPeriodResult? current;

  /// The closed periods of a recurring goal, oldest first.
  final List<GoalPeriodResult> history;

  /// `null` without a closed eligible period, and for fixed goals.
  final GoalConsistency? consistency;

  /// What a fixed goal with an end date, or a yearly goal, should have reached
  /// by now (REQ-GOL-036).
  final double? expected;

  /// What is still needed per remaining eligible day, including today
  /// (REQ-GOL-037).
  final double? pacePerDay;

  /// The same per week, for yearly goals and fixed goals over eight weeks.
  final double? pacePerWeek;
  final List<GoalNotice> notices;

  /// Schedule variance: ahead when positive.
  double? get variance => switch ((current, expected)) {
    (final current?, final expected?) when current.actual != null =>
      current.actual! - expected,
    _ => null,
  };
}

/// The total of the active goals of one cadence, measure, and unit
/// (REQ-GOL-039).
class GoalTotal {
  const GoalTotal({
    required this.cadence,
    required this.measure,
    required this.unit,
    required this.target,
    required this.actual,
    required this.overlaps,
  });
  final GoalCadence cadence;
  final GoalMeasureKind measure;
  final String? unit;

  /// The sum of the current targets; `null` when no goal has one.
  final double? target;

  /// Counts each log, occurrence, or active day once.
  final double actual;

  /// Whether some of the goals share a linked task.
  final bool overlaps;
}

/// The progress of [goal] as of [today] (REQ-GOL-034 to REQ-GOL-038).
///
/// [activity] must cover the tasks of [goalTaskIds] over its span; see
/// [GoalActivity] for what else some goals need.
GoalProgress goalProgress(
  Goal goal,
  GoalActivity activity,
  LocalDate today, {
  StartOfDay startOfDay = deviceStartOfDay,
  bool dayOver = false,
}) {
  final sourceProblem = goalSourceProblem(goal, activity);
  // An archived goal's history ends on the day it was archived (REQ-GOL-025).
  final archivedOn = goal.state == GoalState.archived ? goal.archivedOn : null;
  final archived = archivedOn != null && archivedOn.compareTo(today) < 0;
  if (archived) today = archivedOn;

  LocalDateRange measuredOf(_Span span) {
    final measured = span.measured;
    return archived && archivedOn.compareTo(measured.end) < 0
        ? LocalDateRange(measured.start, archivedOn)
        : measured;
  }

  GoalPeriodResult evaluate(_Span span, {required bool closed}) {
    final target = _targetFor(goal, span.start);
    var measured = measuredOf(span);
    if (goal.measure.kind == GoalMeasureKind.completionRate &&
        !closed &&
        today.compareTo(measured.end) < 0) {
      measured = LocalDateRange(measured.start, today);
    }
    final counts =
        goal.measure.kind == GoalMeasureKind.completionRate &&
            goalSourceReadable(goal, activity)
        ? goalOccurrenceCounts(goal, activity, measured)
        : null;
    final actual = _reaching(
      target,
      counts == null
          ? measureGoal(goal, activity, measured, startOfDay: startOfDay)
          : counts.planned == 0
          ? null
          : counts.completed / counts.planned * 100,
    );
    return GoalPeriodResult(
      start: span.start,
      end: span.end,
      target: target,
      actual: actual,
      isLevel: goal.measure.kind == GoalMeasureKind.level,
      isLimit:
          goal.measure.direction == GoalDirection.atMost &&
          goal.measure.kind != GoalMeasureKind.level,
      planned: counts?.planned,
      completed: counts?.completed,
      result: sourceProblem == null
          ? _result(goal, span, target, actual, closed: closed)
          : null,
    );
  }

  final span = dayOver && today.compareTo(goal.startDate) < 0
      ? null
      : _currentSpan(goal, today);
  final history = <GoalPeriodResult>[];
  if (goal.cadence != GoalCadence.fixed) {
    var period = GoalPeriod.containing(goal.cadence, goal.startDate);
    while (span != null && period.range.start.compareTo(span.start) < 0) {
      final closed = _Span(period.range.start, period.range.end);
      history.add(evaluate(closed, closed: true));
      period = period.next;
    }
  }

  final end = span?.end;
  final ended =
      end != null && (end.compareTo(today) < 0 || dayOver && end == today);
  final current = span == null
      ? null
      : evaluate(span, closed: ended || archived);

  double? expected, pacePerDay, pacePerWeek;
  if (span != null && end != null) {
    final from = _later(today, goal.startDate);
    final remainingDays = _eligibleDays(goal, from, end);
    final scheduled =
        goal.cadence == GoalCadence.fixed || goal.cadence == GoalCadence.year;
    final supportsPace =
        goal.measure.direction == GoalDirection.atLeast &&
        goal.measure.kind != GoalMeasureKind.level &&
        goal.measure.kind != GoalMeasureKind.completionRate;
    if (supportsPace &&
        scheduled &&
        current!.target != null &&
        current.actual != null) {
      final total = _eligibleDays(
        goal,
        _later(span.start, goal.startDate),
        end,
      );
      final elapsed = total - remainingDays;
      if (total > 0) {
        expected = current.target! * elapsed / total;
        // A task is only due once the whole of it is.
        if (goal.measure.kind == GoalMeasureKind.finishedTasks) {
          expected = expected.floorToDouble();
        }
      }
    }
    final remaining = current!.remaining;
    if (supportsPace &&
        !ended &&
        !archived &&
        remaining != null &&
        remaining > 0 &&
        remainingDays > 0) {
      final whole = _wholeUnits(goal, activity);
      pacePerDay = paceOver(
        remaining: remaining,
        days: remainingDays,
        wholeUnits: whole,
      );
      if (goal.cadence == GoalCadence.year ||
          goal.cadence == GoalCadence.fixed &&
              _days(span.start, end) > 8 * DateTime.daysPerWeek) {
        pacePerWeek = paceOver(
          remaining: remaining * DateTime.daysPerWeek,
          days: remainingDays,
          wholeUnits: whole,
        );
      }
    }
  }

  final sourceType = activity.types?[goal.sourceTypeId];
  return GoalProgress(
    sourceType: sourceType,
    sourceProblem: sourceProblem,
    sourceNotice: sourceType == null || sourceProblem != null
        ? null
        : _sourceNotice(goal, sourceType),
    contributors: goal.sourceTypeId == null || span == null
        ? const {}
        : goalContributors(
            goal,
            activity,
            _contributionRange(
              goal,
              history.firstOrNull?.start ?? span.start,
              today: today,
              end: archived ? archivedOn : span.measured.end,
            ),
            startOfDay: startOfDay,
          ),
    finished:
        goal.measure.kind != GoalMeasureKind.finishedTasks ||
            span == null ||
            sourceProblem != null
        ? const {}
        : goalFinishedTasks(goal, activity, measuredOf(span)),
    current: current,
    history: history,
    consistency: _consistency(history),
    expected: expected,
    pacePerDay: pacePerDay,
    pacePerWeek: pacePerWeek,
    notices: _notices(goal, activity),
  );
}

/// One total per cadence, measure, and unit among the active [goals] that have
/// a current period on [today], in the order the groups first appear.
///
/// [activity] is shared by all [goals] and holds each log and occurrence once.
List<GoalTotal> goalTotals(
  List<Goal> goals,
  GoalActivity activity,
  LocalDate today, {
  StartOfDay startOfDay = deviceStartOfDay,
}) {
  final groups =
      <(GoalCadence, GoalMeasureKind, String?), List<(Goal, _Span)>>{};
  for (final goal in goals) {
    if (goal.state != GoalState.active || !goalSourceReadable(goal, activity)) {
      continue;
    }
    if (goal.measure.direction == GoalDirection.atMost ||
        goal.measure.kind == GoalMeasureKind.completionRate ||
        goal.measure.kind == GoalMeasureKind.level) {
      continue;
    }
    final span = _currentSpan(goal, today);
    if (span == null) continue;
    (groups[(goal.cadence, goal.measure.kind, goal.measure.unit)] ??= []).add((
      goal,
      span,
    ));
  }
  return [
    for (final MapEntry(key: (cadence, measure, unit), value: members)
        in groups.entries)
      _total(cadence, measure, unit, members, activity, startOfDay),
  ];
}

GoalTotal _total(
  GoalCadence cadence,
  GoalMeasureKind measure,
  String? unit,
  List<(Goal, _Span)> members,
  GoalActivity activity,
  StartOfDay startOfDay,
) {
  double? target;
  final counted = <Object, double>{};
  final tasks = <String>{};
  var overlaps = false;
  for (final (goal, span) in members) {
    final own = _targetFor(goal, span.start);
    if (own != null) target = (target ?? 0) + own;
    // Each goal applies its own span and breaks; what several of them count
    // lands on the same key.
    counted.addAll(
      goalContributions(goal, activity, span.measured, startOfDay: startOfDay),
    );
    for (final id in goalTaskIds(goal, activity.setups)) {
      if (!tasks.add(id)) overlaps = true;
    }
  }
  return GoalTotal(
    cadence: cadence,
    measure: measure,
    unit: unit,
    target: target,
    actual: sumContributions(measure, counted.values),
    overlaps: overlaps,
  );
}

/// The dates of one period; [end] is `null` when it has no end.
class _Span {
  const _Span(this.start, this.end);
  final LocalDate start;
  final LocalDate? end;
  LocalDateRange get measured =>
      LocalDateRange(start, end ?? LocalDate(9999, 12, 31));
}

/// The span of [GoalProgress.current].
_Span? _currentSpan(Goal goal, LocalDate today) {
  if (goal.cadence == GoalCadence.fixed) {
    return today.compareTo(goal.startDate) < 0
        ? null
        : _Span(goal.startDate, goal.endDate);
  }
  final range = GoalPeriod.containing(goal.cadence, today).range;
  return range.end.compareTo(goal.startDate) < 0
      ? null
      : _Span(range.start, range.end);
}

/// Decimal values can add up to a hair off a target they reach exactly.
double? _reaching(double? target, double? actual) =>
    target != null && actual != null && (actual - target).abs() <= target * 1e-9
    ? target
    : actual;

/// The latest revision applying at [periodStart] (REQ-GOL-023).
double? _targetFor(Goal goal, LocalDate periodStart) => goal.targets
    .where((t) => t.effectiveFrom.compareTo(periodStart) <= 0)
    .lastOrNull
    ?.target;

GoalResult? _result(
  Goal goal,
  _Span span,
  double? target,
  double? actual, {
  required bool closed,
}) {
  if (goal.measure.kind == GoalMeasureKind.level) {
    return _levelResult(goal, span, target, actual, closed: closed);
  }
  // These stay open until they close, so a break is told at once.
  if ((goal.measure.direction == GoalDirection.atMost ||
          goal.measure.kind == GoalMeasureKind.completionRate) &&
      _onBreak(goal, span)) {
    return GoalResult.onBreak;
  }
  if (!closed &&
      (goal.measure.direction == GoalDirection.atMost ||
          goal.measure.kind == GoalMeasureKind.completionRate)) {
    return GoalResult.inProgress;
  }
  if (actual == null && closed) return null;
  if (_onBreak(goal, span)) return GoalResult.onBreak;
  if (actual == null) return GoalResult.inProgress;
  if (goal.measure.direction == GoalDirection.atMost ||
      goal.measure.kind == GoalMeasureKind.completionRate) {
    if (target == null) return null;
    if (goal.measure.direction == GoalDirection.atMost) {
      return actual <= target ? GoalResult.met : GoalResult.notMet;
    }
    return actual >= target ? GoalResult.met : GoalResult.notMet;
  }
  if (target != null) {
    if (actual > target) return GoalResult.exceeded;
    if (actual == target) return GoalResult.met;
  }
  if (!closed) return GoalResult.inProgress;
  return target == null ? null : GoalResult.notMet;
}

/// A level is met while its reading satisfies it, also in an open period, and
/// is never exceeded (REQ-GOL-063).
GoalResult? _levelResult(
  Goal goal,
  _Span span,
  double? target,
  double? actual, {
  required bool closed,
}) {
  if (_onBreak(goal, span)) return GoalResult.onBreak;
  if (target == null || actual == null) {
    return closed ? null : GoalResult.inProgress;
  }
  final reached = goal.measure.direction == GoalDirection.atMost
      ? actual <= target
      : actual >= target;
  if (reached) return GoalResult.met;
  return closed ? GoalResult.notMet : GoalResult.inProgress;
}

/// Whether breaks and pauses together cover every day of [span]
/// (REQ-GOL-034).
bool _onBreak(Goal goal, _Span span) {
  final end = span.end;
  var date = span.start;
  while (end == null || date.compareTo(end) <= 0) {
    final covering = goal.breaks.where((b) => _covers(b, date));
    if (covering.isEmpty) return false;
    if (covering.any((b) => b.until == null)) return true;
    date = covering.map((b) => b.until!).reduce(_later).addDays(1);
  }
  return true;
}

bool _covers(GoalBreak b, LocalDate date) =>
    date.compareTo(b.from) >= 0 &&
    (b.until == null || date.compareTo(b.until!) <= 0);

/// The days from [from] to [to], both included, outside breaks and pauses.
int _eligibleDays(Goal goal, LocalDate from, LocalDate to) {
  var count = 0;
  for (var d = from; d.compareTo(to) <= 0; d = d.addDays(1)) {
    if (!goal.breaks.any((b) => _covers(b, d))) count++;
  }
  return count;
}

int _days(LocalDate from, LocalDate to) =>
    DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
    1;

LocalDate _later(LocalDate a, LocalDate b) => a.compareTo(b) >= 0 ? a : b;

GoalConsistency? _consistency(List<GoalPeriodResult> history) {
  var met = 0, eligible = 0;
  for (final period in history) {
    switch (period.result) {
      case GoalResult.met || GoalResult.exceeded:
        met++;
        eligible++;
      case GoalResult.notMet:
        eligible++;
      case GoalResult.inProgress || GoalResult.onBreak || null:
    }
  }
  return eligible == 0 ? null : GoalConsistency(met, eligible);
}

/// Whether the goal counts only whole units, so its pace rounds up.
bool _wholeUnits(Goal goal, GoalActivity activity) {
  switch (goal.measure.kind) {
    case GoalMeasureKind.time:
    case GoalMeasureKind.completionRate:
    case GoalMeasureKind.level:
      return false;
    case GoalMeasureKind.sessions ||
        GoalMeasureKind.activeDays ||
        GoalMeasureKind.finishedTasks ||
        GoalMeasureKind.occurrences:
      return true;
    case GoalMeasureKind.metric:
      if (goal.sourceTypeId case final typeId?) {
        final type = activity.types?[typeId];
        final field = type == null
            ? null
            : totalField(type, goal.sourceFieldId!, activity.logs);
        return field != null && trackingMetricIsWhole(field.field);
      }
      final metrics = [
        for (final link in goal.tasks) ?linkedMetric(link, activity),
      ];
      return metrics.isNotEmpty && metrics.every((m) => m.whole);
  }
}

/// The dates in which a task can have counted, from the first period on. A
/// rate only counts what was planned up to today.
LocalDateRange _contributionRange(
  Goal goal,
  LocalDate start, {
  required LocalDate today,
  required LocalDate end,
}) {
  if (goal.measure.kind == GoalMeasureKind.completionRate &&
      today.compareTo(end) < 0) {
    end = today;
  }
  return LocalDateRange(start, _later(start, end));
}

/// Why the source [type] of [goal] no longer records its measure.
GoalNoticeKind? _sourceNotice(Goal goal, TaskType type) =>
    switch (goal.measure.kind) {
      GoalMeasureKind.time when type.sessionDurationField == null =>
        GoalNoticeKind.taskNoLongerRecordsTime,
      GoalMeasureKind.metric
          when recordedField(type, goal.sourceFieldId!) == null =>
        GoalNoticeKind.metricNoLongerRecorded,
      _ => null,
    };

/// Tasks whose current setup no longer records the measure. Tasks without a
/// setup in [activity] are left alone.
List<GoalNotice> _notices(Goal goal, GoalActivity activity) {
  final notices = <GoalNotice>[];
  for (final link in goal.tasks) {
    final type = activity.setups[link.taskId]?.type;
    if (type == null) continue;
    if (goal.measure.kind == GoalMeasureKind.time &&
        type.sessionDurationField == null) {
      notices.add((
        taskId: link.taskId,
        kind: GoalNoticeKind.taskNoLongerRecordsTime,
      ));
    } else if ((goal.measure.kind == GoalMeasureKind.metric ||
            goal.measure.kind == GoalMeasureKind.level) &&
        !_recordsMetric(type, link.metricId!)) {
      notices.add((
        taskId: link.taskId,
        kind: GoalNoticeKind.metricNoLongerRecorded,
      ));
    } else if (goal.measure.kind == GoalMeasureKind.metric &&
        goalRecordedMetrics(
              activity.setups[link.taskId]!,
              activity.logs
                  .where((log) => log.taskId == link.taskId.value)
                  .toList(),
            ).where((m) => m.id == link.metricId).firstOrNull?.additive ==
            false) {
      notices.add((taskId: link.taskId, kind: GoalNoticeKind.addsReadings));
    }
  }
  return notices;
}

/// Metric identities are a field identity, followed by `:` and more for the
/// metrics one exercise field yields.
bool _recordsMetric(TaskType type, String metricId) => type.fields.any(
  (f) =>
      f.scope == FieldScope.log &&
      (metricId == f.id || metricId.startsWith('${f.id}:')),
);
