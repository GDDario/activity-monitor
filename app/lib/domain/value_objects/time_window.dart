import 'dart:math';

final class TimeWindow {
  TimeWindow(this.startMinute, this.endMinute) {
    if (startMinute < 0 || endMinute >= 1440 || endMinute <= startMinute) {
      throw ArgumentError('Invalid time window');
    }
  }
  final int startMinute, endMinute;
  int get durationMinutes => endMinute - startMinute;

  /// This window from [start] on. A start at or after the end moves the end,
  /// keeping the length as far as the day allows.
  TimeWindow startingAt(int start) => TimeWindow(
    start,
    start < endMinute ? endMinute : min(start + durationMinutes, 1439),
  );
  @override
  bool operator ==(Object other) =>
      other is TimeWindow &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;
  @override
  int get hashCode => Object.hash(startMinute, endMinute);
}
