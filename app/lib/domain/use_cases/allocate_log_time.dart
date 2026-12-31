import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/time_segment.dart';

/// Returns the instant at which [date] begins in the calendar being used.
typedef StartOfDay = DateTime Function(LocalDate date);

/// Days of activity, including sessions with zero or unrecorded duration.
Iterable<LocalDate> logActivityDates(ActivityLog log, StartOfDay startOfDay) =>
    log.segments.isEmpty
    ? [localDateOf(log.recordedAt, startOfDay)]
    : elapsedByDate(log.segments, startOfDay).keys;

/// [StartOfDay] of the device calendar.
DateTime deviceStartOfDay(LocalDate date) =>
    DateTime(date.year, date.month, date.day);

/// The seconds of logged time that belong to each local date (REQ-GOL-028).
///
/// Segment portions are scaled so that together they add up to the session
/// duration, leaving the stored segments as they are (REQ-GOL-008). A log
/// without segments puts the whole duration on the date of its session instant.
/// A log without a session duration has no time to allocate.
///
/// Dates follow the device calendar unless [startOfDay] describes another one.
Map<LocalDate, double> allocateLogTime(
  ActivityLog log, {
  StartOfDay startOfDay = deviceStartOfDay,
}) {
  final duration = log.values[log.type.sessionDurationField?.id];
  if (duration is! num) return const {};
  if (log.segments.isEmpty) {
    return {localDateOf(log.recordedAt, startOfDay): duration.toDouble()};
  }
  final elapsed = elapsedByDate(log.segments, startOfDay);
  final total = elapsed.values.fold(0, (sum, value) => sum + value);
  return {
    for (final entry in elapsed.entries)
      entry.key: entry.value * duration / total,
  };
}

/// The microseconds of [segments] that elapsed on each local date. Only dates
/// with some elapsed time have an entry.
Map<LocalDate, int> elapsedByDate(
  List<TimeSegment> segments,
  StartOfDay startOfDay,
) {
  final elapsed = <LocalDate, int>{};
  for (final segment in segments) {
    var from = segment.start;
    var date = localDateOf(from, startOfDay);
    while (from.isBefore(segment.end)) {
      final nextDate = date.addDays(1);
      final midnight = startOfDay(nextDate);
      final until = midnight.isBefore(segment.end) ? midnight : segment.end;
      // A time zone change can skip a whole date, which then gets no entry.
      if (until.isAfter(from)) {
        elapsed[date] =
            (elapsed[date] ?? 0) + until.difference(from).inMicroseconds;
        from = until;
      }
      date = nextDate;
    }
  }
  return elapsed;
}

/// The local date on which [instant] falls.
LocalDate localDateOf(DateTime instant, StartOfDay startOfDay) {
  final utc = instant.toUtc();
  var date = LocalDate(utc.year, utc.month, utc.day);
  while (startOfDay(date).isAfter(instant)) {
    date = date.addDays(-1);
  }
  while (!startOfDay(date.addDays(1)).isAfter(instant)) {
    date = date.addDays(1);
  }
  return date;
}
