import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/repositories/task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task.dart' show TaskScheduleSnapshot;
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

typedef IndicatorCalculator = Future<List<IndicatorReading>> Function(
  IndicatorCalculation,
);

typedef IndicatorReadings = ({
  List<IndicatorReading> readings,
  DateTime calculatedAt,
});

Future<List<IndicatorReading>> calculateIndicatorsInWorker(
  IndicatorCalculation input,
) => compute(calculateIndicators, input, debugLabel: 'indicators');

class LoadIndicators {
  const LoadIndicators(
    this.tracking,
    this.tasks,
    this.goals, {
    required this.clock,
    this.startOfDay = deviceStartOfDay,
    this.calculate = calculateIndicatorsInWorker,
  });

  final TrackingRepository tracking;
  final TaskRepository tasks;
  final LoadGoalProgress goals;
  final DateTime Function() clock;
  final StartOfDay startOfDay;
  final IndicatorCalculator calculate;

  Future<IndicatorReadings> execute(
    List<Indicator> indicators,
    IndicatorPeriod viewed, {
    LocalDate? asOf,
    bool detailed = false,
  }) async {
    final now = clock();
    if (indicators.isEmpty) {
      return (readings: const <IndicatorReading>[], calculatedAt: now);
    }
    final currentDay = localDateOf(now, startOfDay);
    final today = asOf ?? currentDay;
    final isPast = today.compareTo(currentDay) < 0;
    final activity = indicators.where((indicator) => !_isGoal(indicator));
    try {
      final (tasks: tracked, :tags) = await _loadTasks(activity);
      final types = activity.isEmpty
          ? const <TaskType>[]
          : await tracking.loadTypes();
      final knownTypes = {for (final type in types) type.id};
      final logged = <(Indicator, IndicatorSpan)>[];
      final slotRanges = <LocalDateRange>[];
      final scheduleRanges = <LocalDateRange>[];
      final fieldTypes = <String>{};
      for (final indicator in activity) {
        final span = IndicatorSpan(
          indicator.period ?? viewed,
          today,
          isPast: isPast,
        );
        switch (indicator.measure) {
          case IndicatorMeasure.completedTasks:
            slotRanges.addAll([span.previous, span.range]);
          case IndicatorMeasure.completionRate:
            slotRanges.addAll([span.previous, span.elapsed]);
            scheduleRanges.addAll([span.previous, span.elapsed]);
            // A row says whether it is overdue now, which later days decide.
            if (detailed) {
              final since = LocalDateRange(span.elapsed.start, currentDay);
              slotRanges.add(since);
              scheduleRanges.add(since);
            }
          case IndicatorMeasure.openTasks || IndicatorMeasure.overdueTasks:
            final current = IndicatorSpan(
              indicator.period ?? viewed,
              currentDay,
            );
            // A one-time task stays overdue however old it is.
            final needed = LocalDateRange(
              indicator.measure == IndicatorMeasure.overdueTasks
                  ? LocalDate(1, 1, 1)
                  : currentDay,
              current.range.end,
            );
            slotRanges.add(needed);
            scheduleRanges.add(needed);
          case IndicatorMeasure.trackedTime ||
              IndicatorMeasure.sessions ||
              IndicatorMeasure.activeDays:
            logged.add((indicator, span));
          case IndicatorMeasure.field:
            final typeId = indicator.fieldTypeId!;
            if (knownTypes.contains(typeId)) fieldTypes.add(typeId);
          case IndicatorMeasure.goal || IndicatorMeasure.goalsReached:
            break;
        }
      }

      // Derived metrics need earlier logs. Do not ask twice for tasks whose
      // entire history is already being loaded.
      final full = {
        for (final task in tracked)
          if (fieldTypes.contains(task.setup.type.id) ||
              task.setup.history.any(
                (setup) => fieldTypes.contains(setup.type.id),
              ))
            task.id,
      };
      final bounded = <String>{};
      final logRanges = <LocalDateRange>[];
      for (final (indicator, span) in logged) {
        final matching = tracked.where(
          (task) => indicatorIncludesTask(indicator, task, tags),
        );
        if (matching.isEmpty) continue;
        bounded.addAll(matching.map((task) => task.id));
        logRanges.addAll([span.previous, span.range]);
      }
      bounded.removeAll(full);
      final logs = [
        if (full.isNotEmpty)
          ...await tracking.loadLogs(full, startOfDay: startOfDay),
        if (bounded.isNotEmpty)
          ...await tracking.loadLogs(
            bounded,
            range: _covering(logRanges),
            startOfDay: startOfDay,
          ),
      ];
      final slots = slotRanges.isEmpty
          ? const <OccurrenceSlot>[]
          : (await tasks.loadOccurrenceSlots(_covering(slotRanges))).value ??
                (throw const IndicatorFailure('storageUnavailable'));
      final schedules = scheduleRanges.isEmpty
          ? const <TaskScheduleSnapshot>[]
          : (await tasks.loadScheduleSnapshot(_covering(scheduleRanges)))
                    .value ??
                (throw const IndicatorFailure('storageUnavailable'));

      final standings = await _loadGoals(indicators, today, isPast: isPast);
      return (
        readings: await calculate(
          IndicatorCalculation(
            indicators: indicators,
            viewed: viewed,
            today: today,
            currentDay: currentDay,
            isPast: isPast,
            startOfDay: startOfDay,
            tasks: tracked,
            tags: tags,
            types: types,
            logs: logs,
            slots: slots,
            schedules: schedules,
            goals: standings,
            detailed: detailed,
          ),
        ),
        calculatedAt: now,
      );
    } on TrackingFailure {
      throw const IndicatorFailure('storageUnavailable');
    } on GoalFailure {
      throw const IndicatorFailure('storageUnavailable');
    }
  }

  /// Only an indicator over a tag needs the tags of the tasks.
  Future<({List<TrackedTask> tasks, TaskTags tags})> _loadTasks(
    Iterable<Indicator> activity,
  ) async {
    if (activity.any((i) => i.source.kind == IndicatorSourceKind.tag)) {
      return tracking.loadTaggedTasks();
    }
    return (
      tasks: activity.isEmpty
          ? const <TrackedTask>[]
          : await tracking.loadTasks(),
      tags: const (names: <String, String>{}, byTask: <String, Set<String>>{}),
    );
  }

  Future<List<GoalStanding>> _loadGoals(
    List<Indicator> indicators,
    LocalDate today, {
    required bool isPast,
  }) async {
    if (!indicators.any(_isGoal)) return const [];
    final selected = {
      for (final indicator in indicators)
        if (indicator.measure == IndicatorMeasure.goal)
          GoalId(indicator.source.id!),
    };
    final overview = await goals.executeAll(
      includeArchived: true,
      asOf: today,
      dayOver: isPast,
    );
    final standings = [...overview.goals];
    for (final goal in overview.archived) {
      if (!selected.contains(goal.id)) continue;
      try {
        standings.add(
          await goals.execute(goal.id, asOf: today, dayOver: isPast),
        );
      } on GoalFailure catch (failure) {
        if (failure.code != 'notFound') rethrow;
      }
    }
    return standings;
  }
}

bool _isGoal(Indicator indicator) =>
    indicator.measure == IndicatorMeasure.goal ||
    indicator.measure == IndicatorMeasure.goalsReached;

LocalDateRange _covering(List<LocalDateRange> ranges) {
  var start = ranges.first.start;
  var end = ranges.first.end;
  for (final range in ranges.skip(1)) {
    if (range.start.compareTo(start) < 0) start = range.start;
    if (range.end.compareTo(end) > 0) end = range.end;
  }
  return LocalDateRange(start, end);
}
