import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/session_time.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/time_segment.dart';

void main() {
  DateTime at(int hour, [int minute = 0]) =>
      DateTime.utc(2026, 11, 2, hour, minute);
  TimeSegment segment(int from, int to) => TimeSegment(at(from), at(to));
  Matcher rejects(SessionTimeError error) => throwsA(
    isA<SessionTimeException>().having((e) => e.error, 'error', error),
  );

  test('rejects a segment that does not end after it starts', () {
    expect(() => TimeSegment(at(10), at(10)), throwsArgumentError);
    expect(() => TimeSegment(at(10), at(9)), throwsArgumentError);
  });
  test('keeps segment instants in UTC', () {
    final local = TimeSegment(at(9).toLocal(), at(10).toLocal());
    expect(local.start.isUtc && local.end.isUtc, isTrue);
    expect(local, segment(9, 10));
    expect(local.hashCode, segment(9, 10).hashCode);
    expect(local.duration, const Duration(hours: 1));
  });
  test('rejects a session without segments', () {
    expect(() => SessionTime(const []), throwsArgumentError);
  });
  test('rejects overlapping segments', () {
    expect(
      () => SessionTime([segment(9, 11), segment(10, 12)]),
      rejects(SessionTimeError.overlappingSegments),
    );
    expect(
      () => SessionTime([segment(9, 11), segment(9, 10)]),
      rejects(SessionTimeError.overlappingSegments),
    );
  });
  test('accepts a segment starting when the previous one ends', () {
    expect(SessionTime([segment(9, 10), segment(10, 11)]).segments, [
      segment(9, 10),
      segment(10, 11),
    ]);
  });
  test('rejects unordered segments', () {
    expect(
      () => SessionTime([segment(11, 12), segment(9, 10)]),
      rejects(SessionTimeError.unorderedSegments),
    );
  });
  test('rejects a segment ending after now', () {
    final time = SessionTime([segment(9, 10), segment(11, 12)]);
    expect(
      () => time.validate(now: at(11, 59)),
      rejects(SessionTimeError.futureTime),
    );
    expect(() => time.validate(now: at(12)), returnsNormally);
  });
  test('spans the time inside its segments, without gaps', () {
    expect(
      SessionTime([segment(9, 10), segment(11, 12)]).span,
      const Duration(hours: 2),
    );
  });
  test('rejects a duration above the total span', () {
    final time = SessionTime([segment(9, 10), segment(11, 12)]);
    expect(
      () => time.validate(now: at(13), durationSeconds: 7201),
      rejects(SessionTimeError.durationExceedsSpan),
    );
    expect(
      () => time.validate(now: at(13), durationSeconds: 7200),
      returnsNormally,
    );
    expect(
      () => time.validate(now: at(13), durationSeconds: 5400),
      returnsNormally,
    );
  });
  test('shifts every segment by the same amount, preserving gaps', () {
    final time = SessionTime([segment(9, 10), segment(11, 13)]);
    expect(time.shiftedBy(const Duration(hours: -2)).segments, [
      segment(7, 8),
      segment(9, 11),
    ]);
    expect(time.segments.first, segment(9, 10));
  });
  test('does not change when the supplied list changes', () {
    final source = [segment(9, 10)];
    final time = SessionTime(source);
    source.add(segment(11, 12));
    expect(time.segments, [segment(9, 10)]);
    expect(() => time.segments.add(segment(11, 12)), throwsUnsupportedError);
  });

  ActivityLog log(List<TimeSegment> segments) => ActivityLog(
    id: 'log',
    taskId: 'task',
    recordedAt: at(20),
    type: generalTaskType(),
    segments: segments,
  );

  test('a log with segments is recorded at the first segment start', () {
    final timed = log([segment(9, 10), segment(11, 12)]);
    expect(timed.recordedAt, at(9));
    expect(timed.segments, [segment(9, 10), segment(11, 12)]);
  });
  test('a log without segments keeps its session instant', () {
    final instant = log(const []);
    expect(instant.recordedAt, at(20));
    expect(instant.segments, isEmpty);
  });
  test('a log rejects overlapping segments', () {
    expect(
      () => log([segment(9, 11), segment(10, 12)]),
      rejects(SessionTimeError.overlappingSegments),
    );
  });
  test('a log does not change when the supplied list changes', () {
    final source = [segment(9, 10)];
    final timed = log(source);
    source.add(segment(11, 12));
    expect(timed.segments, [segment(9, 10)]);
    expect(() => timed.segments.add(segment(11, 12)), throwsUnsupportedError);
  });
}
