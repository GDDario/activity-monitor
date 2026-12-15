import 'local_date.dart';
import 'local_date_range.dart';

/// How a goal repeats. [fixed] goals run once between their own dates.
enum GoalCadence { week, month, quarter, year, fixed }

/// One calendar period of a recurring goal.
///
/// Periods are made of calendar dates, so daylight saving changes never alter
/// their length.
final class GoalPeriod {
  const GoalPeriod._(this.cadence, this.range);

  /// The period of [cadence] that includes [date].
  ///
  /// Throws an [ArgumentError] for [GoalCadence.fixed], which has no calendar
  /// periods.
  factory GoalPeriod.containing(GoalCadence cadence, LocalDate date) {
    final firstMonthOfQuarter = date.month - (date.month - 1) % 3;
    final range = switch (cadence) {
      GoalCadence.week => _week(date),
      GoalCadence.month => _months(date.year, date.month, 1),
      GoalCadence.quarter => _months(date.year, firstMonthOfQuarter, 3),
      GoalCadence.year => _months(date.year, 1, 12),
      GoalCadence.fixed => throw ArgumentError.value(
        cadence,
        'cadence',
        'Has no calendar periods',
      ),
    };
    return GoalPeriod._(cadence, range);
  }

  final GoalCadence cadence;

  /// First and last day of the period, both included.
  final LocalDateRange range;

  GoalPeriod get next => GoalPeriod.containing(cadence, range.end.addDays(1));

  GoalPeriod get previous =>
      GoalPeriod.containing(cadence, range.start.addDays(-1));

  int get dayCount => _utc(range.end).difference(_utc(range.start)).inDays + 1;

  @override
  bool operator ==(Object other) =>
      other is GoalPeriod && other.cadence == cadence && other.range == range;

  @override
  int get hashCode => Object.hash(cadence, range);

  /// Weeks run Sunday through Saturday.
  static LocalDateRange _week(LocalDate date) {
    final sunday = date.addDays(-(date.weekday % DateTime.daysPerWeek));
    return LocalDateRange(sunday, sunday.addDays(DateTime.daysPerWeek - 1));
  }

  static LocalDateRange _months(int year, int firstMonth, int count) {
    // Day zero of a month is the last day of the month before it.
    final end = DateTime.utc(year, firstMonth + count, 0);
    return LocalDateRange(
      LocalDate(year, firstMonth, 1),
      LocalDate(end.year, end.month, end.day),
    );
  }

  static DateTime _utc(LocalDate date) =>
      DateTime.utc(date.year, date.month, date.day);
}
