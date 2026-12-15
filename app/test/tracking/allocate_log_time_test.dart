import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/time_segment.dart';

void main() {
  TrackingField duration(String id) => TrackingField(
    id: id,
    label: id,
    kind: FieldKind.duration,
    scope: FieldScope.log,
    unit: 'seconds',
  );
  final study = TaskType(
    id: 'study',
    name: 'Study',
    icon: 'study',
    fields: [duration('duration')],
  );
  ActivityLog log({
    num? seconds,
    List<TimeSegment> segments = const [],
    DateTime? recordedAt,
    TaskType? type,
    Map<String, Object?>? values,
  }) => ActivityLog(
    id: 'log',
    taskId: 'task',
    recordedAt: recordedAt ?? DateTime(2026, 11, 2, 9),
    type: type ?? study,
    values: values ?? {'duration': ?seconds},
    segments: segments,
  );
  // Device-local wall times, so these hold in any device time zone.
  TimeSegment local(int day, int hour, int minute, Duration length) {
    final start = DateTime(2026, 11, day, hour, minute);
    return TimeSegment(start, start.add(length));
  }

  final monday = LocalDate(2026, 11, 2), tuesday = LocalDate(2026, 11, 3);

  test('splits a segment crossing midnight between both dates', () {
    final allocation = allocateLogTime(
      log(
        seconds: 3000,
        segments: [local(2, 23, 50, const Duration(minutes: 50))],
      ),
    );
    expect(allocation, {monday: 600.0, tuesday: 2400.0});
  });
  test('scales segments in proportion to the corrected duration', () {
    final allocation = allocateLogTime(
      log(
        seconds: 5400,
        segments: [
          local(2, 10, 0, const Duration(hours: 1)),
          local(3, 10, 0, const Duration(hours: 1)),
        ],
      ),
    );
    expect(allocation, {monday: 2700.0, tuesday: 2700.0});
  });
  test('adds up the portions that fall on the same date', () {
    final allocation = allocateLogTime(
      log(
        seconds: 5400,
        segments: [
          local(2, 10, 0, const Duration(hours: 1)),
          local(2, 14, 0, const Duration(hours: 1)),
        ],
      ),
    );
    expect(allocation, {monday: 5400.0});
  });
  test('puts a log without segments on the local date of its instant', () {
    final allocation = allocateLogTime(
      log(seconds: 1800, recordedAt: DateTime(2026, 11, 2, 23, 59)),
    );
    expect(allocation, {monday: 1800.0});
  });

  test('allocates nothing for a log without a Duration value', () {
    final segments = [local(2, 10, 0, const Duration(hours: 1))];
    expect(allocateLogTime(log(segments: segments)), isEmpty);
    expect(allocateLogTime(log()), isEmpty);
  });
  test('allocates nothing for a type that records no Duration', () {
    expect(allocateLogTime(log(type: generalTaskType())), isEmpty);
  });
  test('takes the first session-level Duration field in type order', () {
    final type = TaskType(
      id: 'two',
      name: 'Two durations',
      icon: 'study',
      fields: [
        TrackingField(
          id: 'planned',
          label: 'Planned',
          kind: FieldKind.duration,
          scope: FieldScope.setup,
        ),
        duration('focused'),
        duration('travel'),
      ],
    );
    expect(type.sessionDurationField?.id, 'focused');
    expect(generalTaskType().sessionDurationField, isNull);
    expect(
      allocateLogTime(log(type: type, values: {'focused': 60, 'travel': 90})),
      {monday: 60.0},
    );
    expect(allocateLogTime(log(type: type, values: {'travel': 90})), isEmpty);
  });

  group('across a daylight saving transition', () {
    zones.initializeTimeZones();
    final newYork = tz.getLocation('America/New_York');
    DateTime startOfDay(LocalDate d) =>
        tz.TZDateTime(newYork, d.year, d.month, d.day);
    Map<LocalDate, double> wholeDayAndAnHourEachSide(
      LocalDate before,
      LocalDate after,
    ) {
      final start = tz.TZDateTime(
        newYork,
        before.year,
        before.month,
        before.day,
        23,
      );
      final end = tz.TZDateTime(newYork, after.year, after.month, after.day, 1);
      return allocateLogTime(
        log(
          seconds: end.difference(start).inSeconds,
          segments: [TimeSegment(start, end)],
        ),
        startOfDay: startOfDay,
      );
    }

    test('gives a 23-hour day only the time that elapsed', () {
      final before = LocalDate(2026, 3, 7), after = LocalDate(2026, 3, 9);
      expect(wholeDayAndAnHourEachSide(before, after), {
        before: 3600.0,
        LocalDate(2026, 3, 8): 23 * 3600.0,
        after: 3600.0,
      });
    });
    test('gives a 25-hour day all the time that elapsed', () {
      final before = LocalDate(2026, 10, 31), after = LocalDate(2026, 11, 2);
      expect(wholeDayAndAnHourEachSide(before, after), {
        before: 3600.0,
        LocalDate(2026, 11, 1): 25 * 3600.0,
        after: 3600.0,
      });
    });
  });
}
