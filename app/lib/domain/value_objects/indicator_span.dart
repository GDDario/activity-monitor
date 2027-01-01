import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

class IndicatorSpan {
  factory IndicatorSpan(
    IndicatorPeriod period,
    LocalDate today, {
    bool isPast = false,
  }) {
    if (period == IndicatorPeriod.day) {
      final day = LocalDateRange(today, today);
      final yesterday = today.addDays(-1);
      return IndicatorSpan._(
        period,
        day,
        day,
        LocalDateRange(yesterday, yesterday),
        [],
        isPast,
      );
    }
    final cadence = switch (period) {
      IndicatorPeriod.week => GoalCadence.week,
      IndicatorPeriod.month => GoalCadence.month,
      IndicatorPeriod.quarter => GoalCadence.quarter,
      IndicatorPeriod.year => GoalCadence.year,
      IndicatorPeriod.day => throw StateError('day handled above'),
    };
    final current = GoalPeriod.containing(cadence, today);
    final prior = current.previous;
    final elapsedDays =
        DateTime.utc(today.year, today.month, today.day)
            .difference(
              DateTime.utc(
                current.range.start.year,
                current.range.start.month,
                current.range.start.day,
              ),
            )
            .inDays +
        1;
    final previousEnd = isPast && today == current.range.end
        ? prior.range.end
        : prior.range.start.addDays(
            (elapsedDays < prior.dayCount ? elapsedDays : prior.dayCount) - 1,
          );
    final parts = <LocalDateRange>[];
    var start = current.range.start;
    while (start.compareTo(current.range.end) <= 0) {
      final end = switch (period) {
        IndicatorPeriod.week || IndicatorPeriod.month => start,
        IndicatorPeriod.quarter => GoalPeriod.containing(
          GoalCadence.week,
          start,
        ).range.end,
        IndicatorPeriod.year => GoalPeriod.containing(
          GoalCadence.month,
          start,
        ).range.end,
        IndicatorPeriod.day => start,
      };
      final boundedEnd = end.compareTo(current.range.end) > 0
          ? current.range.end
          : end;
      parts.add(LocalDateRange(start, boundedEnd));
      start = boundedEnd.addDays(1);
    }
    return IndicatorSpan._(
      period,
      current.range,
      LocalDateRange(current.range.start, today),
      LocalDateRange(prior.range.start, previousEnd),
      parts,
      isPast,
    );
  }
  IndicatorSpan._(
    this.period,
    this.range,
    this.elapsed,
    this.previous,
    List<LocalDateRange> parts,
    this.isPast,
  ) : parts = List.unmodifiable(parts);
  final bool isPast;
  bool get isClosedPast => isPast && elapsed.end == range.end;
  final IndicatorPeriod period;
  final LocalDateRange range, elapsed, previous;
  final List<LocalDateRange> parts;
}
