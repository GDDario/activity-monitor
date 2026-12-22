/// A period of elapsed time between two instants, kept in UTC (REQ-GOL-009).
final class TimeSegment {
  /// Throws an [ArgumentError] unless [end] is after [start].
  TimeSegment(DateTime start, DateTime end)
    : start = start.toUtc(),
      end = end.toUtc() {
    if (!this.end.isAfter(this.start)) {
      throw ArgumentError('Invalid time segment');
    }
  }
  final DateTime start, end;
  Duration get duration => end.difference(start);
  TimeSegment shiftedBy(Duration offset) =>
      TimeSegment(start.add(offset), end.add(offset));
  @override
  bool operator ==(Object other) =>
      other is TimeSegment && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

/// [length] in seconds, the unit of Duration values, without a needless
/// fraction.
num secondsOf(Duration length) {
  final seconds = length.inMicroseconds / Duration.microsecondsPerSecond;
  return seconds == seconds.truncateToDouble() ? seconds.toInt() : seconds;
}
