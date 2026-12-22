import 'package:app/domain/value_objects/time_segment.dart';

enum SessionTimeError {
  unorderedSegments,
  overlappingSegments,
  futureTime,
  durationExceedsSpan,
}

class SessionTimeException implements Exception {
  const SessionTimeException(this.error);
  final SessionTimeError error;
}

/// When the time of one session occurred (REQ-GOL-005).
class SessionTime {
  /// Segments must be ordered by start and must not overlap; one may start at
  /// the instant the previous one ends.
  ///
  /// Throws an [ArgumentError] without segments, and a [SessionTimeException]
  /// for unordered or overlapping ones.
  SessionTime(List<TimeSegment> segments)
    : segments = List.unmodifiable(segments) {
    if (this.segments.isEmpty) throw ArgumentError('Session without time');
    for (var i = 1; i < this.segments.length; i++) {
      final previous = this.segments[i - 1], next = this.segments[i];
      if (next.start.isBefore(previous.start)) {
        throw const SessionTimeException(SessionTimeError.unorderedSegments);
      }
      if (next.start.isBefore(previous.end)) {
        throw const SessionTimeException(SessionTimeError.overlappingSegments);
      }
    }
  }
  final List<TimeSegment> segments;

  /// Total length of the segments; the gaps between them are not included.
  Duration get span =>
      segments.fold(Duration.zero, (total, s) => total + s.duration);

  /// Checks the rules that depend on more than the segments themselves. They
  /// apply when saving, so that stored time stays readable if the device clock
  /// moves back.
  ///
  /// Throws a [SessionTimeException] if a segment ends after [now], or if
  /// [durationSeconds] is longer than [span] (REQ-GOL-006, REQ-GOL-009).
  void validate({required DateTime now, num? durationSeconds}) {
    if (segments.last.end.isAfter(now)) {
      throw const SessionTimeException(SessionTimeError.futureTime);
    }
    if (durationSeconds != null &&
        durationSeconds >
            span.inMicroseconds / Duration.microsecondsPerSecond) {
      throw const SessionTimeException(SessionTimeError.durationExceedsSpan);
    }
  }

  /// Moves every segment by [offset], preserving the gaps (REQ-GOL-010).
  SessionTime shiftedBy(Duration offset) =>
      SessionTime([for (final s in segments) s.shiftedBy(offset)]);
}
