import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/indicators/indicator_strings.dart';

/// What a reading says in words, on its tile and on top of its details.
class IndicatorText {
  const IndicatorText(
    this.reading,
    this.strings, {
    required this.showFieldUnit,
  });

  final IndicatorReading reading;
  final IndicatorStrings strings;
  final bool showFieldUnit;

  GoalStanding? get goal => reading.goal;
  bool get isLevel => goal?.goal.measure.kind == GoalMeasureKind.level;
  IndicatorMeasure get measure => reading.indicator.measure;
  IndicatorPeriod get period => reading.span.period;
  bool get outstanding =>
      measure == IndicatorMeasure.openTasks ||
      measure == IndicatorMeasure.overdueTasks;

  /// Open tasks run to the end of a period, so an own period is still named.
  String get outstandingPeriod =>
      measure == IndicatorMeasure.openTasks && reading.indicator.period != null
      ? '${strings.now} · ${strings.currentPeriod(period)}'
      : strings.now;

  String? get pill {
    if (outstanding) return outstandingPeriod;
    if (measure == IndicatorMeasure.goalsReached) return strings.eachOwnPeriod;
    if (reading.indicator.period != null &&
        (reading.view != IndicatorView.overTime ||
            reading.indicator.name != null)) {
      return reading.span.isPast
          ? strings.period(period)
          : strings.currentPeriod(period);
    }
    return null;
  }

  String get announcedPeriod {
    if (outstanding) return outstandingPeriod;
    if (measure == IndicatorMeasure.goalsReached) return strings.eachOwnPeriod;
    if (goal case final goal?) {
      if (goal.progress.current case final current?) {
        final end = current.end;
        return end == null
            ? strings.progress.period(current.start, null)
            : strings.dateRange(LocalDateRange(current.start, end));
      }
      return strings.progress.cadence(goal.goal.cadence);
    }
    return reading.span.isPast
        ? strings.dateRange(reading.span.range)
        : strings.currentPeriod(period);
  }

  String? get status => switch (reading.status) {
    IndicatorStatus.ready => null,
    IndicatorStatus.nothingPlanned => strings.nothingPlanned,
    IndicatorStatus.noGoals =>
      reading.entries.isNotEmpty
          ? strings.noCountedGoals
          : reading.span.isPast
          ? strings.noGoalsPast
          : strings.noGoals,
    IndicatorStatus.sourceMissing => strings.missing(reading),
  };

  String? get value {
    if (status != null) return null;
    if (goal case final goal?) {
      // A limit or level has no percentage to lead with, and bars are amounts.
      if (reading.view != IndicatorView.progress ||
          isLevel ||
          (goal.progress.current?.isLimit ?? false)) {
        return strings.goalActual(goal);
      }
      final percent = goal.progress.current?.percent;
      return percent != null ? strings.progress.percent(percent) : null;
    }
    final value = reading.value;
    if (value == null) return null;
    if (measure == IndicatorMeasure.goalsReached && reading.whole != null) {
      return strings.outOf(value, reading.whole!);
    }
    final isPages =
        reading.indicator.fieldTypeId == builtinBookTypeId &&
        reading.indicator.fieldId == builtinBookCurrentPageFieldId;
    return strings.amount(reading, value, withUnit: showFieldUnit || !isPages);
  }

  String? get detail {
    if (status != null) return null;
    if (outstanding && reading.value == 0) {
      return measure == IndicatorMeasure.openTasks
          ? strings.nothingOpen
          : strings.nothingLate;
    }
    if (goal case final goal?) return strings.goalAmount(goal);
    if (measure == IndicatorMeasure.completionRate &&
        reading.whole != null &&
        reading.value != null) {
      final whole = reading.whole!;
      return strings.rateCounts(reading.value!, whole);
    }
    return null;
  }

  /// What a goal should have reached by now, in the words of its details.
  String? get expected {
    final standing = goal;
    final value = standing?.progress.expected;
    if (status != null ||
        value == null ||
        reading.view == IndicatorView.overTime) {
      return null;
    }
    final measure = standing!.goal.measure;
    return strings.progress.expectedProgress(
      strings.progress.amount(measure.kind, measure.unit, value, null),
    );
  }

  String? get comparison {
    if (status != null ||
        reading.view != IndicatorView.number &&
            reading.view != IndicatorView.overTime ||
        measure == IndicatorMeasure.goalsReached ||
        measure == IndicatorMeasure.goal ||
        outstanding) {
      return null;
    }
    final previous = reading.previous;
    if (previous != null) {
      final value = strings.amount(reading, previous);
      return reading.span.isClosedPast
          ? strings.wholeComparison(value, period)
          : strings.comparison(value, period);
    }
    return measure == IndicatorMeasure.completionRate
        ? (reading.span.isClosedPast
              ? strings.wholeComparison(strings.nonePlanned, period)
              : strings.noComparison(period))
        : null;
  }

  double? get fraction {
    if (status != null) return null;
    if (goal case final goal?) {
      final filled = goal.progress.current?.barPercent;
      return filled == null ? null : filled / 100;
    }
    if (measure == IndicatorMeasure.completionRate) return reading.value;
    final whole = reading.whole;
    final value = reading.value;
    return whole != null && whole > 0 && value != null ? value / whole : null;
  }

  String? get goalStatus {
    final standing = goal;
    if (standing == null) return null;
    final status = strings.goalStatus(standing);
    return status.isEmpty ? null : status;
  }

  String summary(String title) => [
    title,
    ?value,
    announcedPeriod,
    ?goalStatus,
    ?status,
    ?detail,
    ?expected,
    ?comparison,
    if (reading.view == IndicatorView.ranking &&
        reading.entries.isEmpty &&
        !outstanding)
      strings.nothingRecorded,
    if (reading.fieldRemoved) strings.fieldRemoved,
  ].join('. ');
}
