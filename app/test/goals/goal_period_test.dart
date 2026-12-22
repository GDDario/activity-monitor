import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:flutter_test/flutter_test.dart';

LocalDate date(String value) => LocalDate.parse(value);

LocalDateRange range(String start, String end) =>
    LocalDateRange(date(start), date(end));

GoalPeriod containing(GoalCadence cadence, String value) =>
    GoalPeriod.containing(cadence, date(value));

void main() {
  group('weeks', () {
    test('a week containing a Sunday starts that day', () {
      final period = containing(GoalCadence.week, '2027-01-03');

      expect(period.cadence, GoalCadence.week);
      expect(period.range, range('2027-01-03', '2027-01-09'));
    });

    test('a week containing a Saturday ends that day', () {
      expect(
        containing(GoalCadence.week, '2027-01-09').range,
        range('2027-01-03', '2027-01-09'),
      );
    });

    test('a week spanning a year boundary keeps both years', () {
      expect(
        containing(GoalCadence.week, '2027-01-01').range,
        range('2026-12-27', '2027-01-02'),
      );
    });

    test('next and previous cross the year boundary', () {
      final first = containing(GoalCadence.week, '2027-01-03');

      expect(first.previous.range, range('2026-12-27', '2027-01-02'));
      expect(first.previous.next, first);
    });

    // Daylight saving changes in the United States, Europe, and (2018) Brazil.
    for (final day in [
      '2027-03-14',
      '2027-11-07',
      '2027-03-28',
      '2018-11-04',
    ]) {
      test('the daylight saving week of $day has 7 days', () {
        final period = containing(GoalCadence.week, day);

        expect(period.dayCount, 7);
        expect(period.next.range.start, period.range.end.addDays(1));
      });
    }
  });

  group('months', () {
    test('a month covers its first to its last day', () {
      expect(
        containing(GoalCadence.month, '2027-04-17').range,
        range('2027-04-01', '2027-04-30'),
      );
    });

    test('February has 29 days only in leap years', () {
      expect(containing(GoalCadence.month, '2028-02-10').dayCount, 29);
      expect(containing(GoalCadence.month, '2027-02-10').dayCount, 28);
      expect(containing(GoalCadence.month, '2100-02-10').dayCount, 28);
    });

    test('next and previous cross the year boundary', () {
      final december = containing(GoalCadence.month, '2027-12-31');

      expect(december.next.range, range('2028-01-01', '2028-01-31'));
      expect(december.next.previous, december);
    });

    test('previous of March in a leap year is the 29-day February', () {
      expect(
        containing(GoalCadence.month, '2028-03-31').previous.range,
        range('2028-02-01', '2028-02-29'),
      );
    });
  });

  group('quarters', () {
    for (final (day, start, end) in [
      ('2027-01-01', '2027-01-01', '2027-03-31'),
      ('2027-03-31', '2027-01-01', '2027-03-31'),
      ('2027-04-01', '2027-04-01', '2027-06-30'),
      ('2027-09-30', '2027-07-01', '2027-09-30'),
      ('2027-10-01', '2027-10-01', '2027-12-31'),
    ]) {
      test('the quarter containing $day runs $start to $end', () {
        expect(containing(GoalCadence.quarter, day).range, range(start, end));
      });
    }

    test('the first quarter of 2028 includes February 29', () {
      final period = containing(GoalCadence.quarter, '2028-01-15');

      expect(period.range.contains(date('2028-02-29')), isTrue);
      expect(period.dayCount, 91);
    });

    test('next and previous cross the year boundary', () {
      final last = containing(GoalCadence.quarter, '2027-11-20');

      expect(last.next.range, range('2028-01-01', '2028-03-31'));
      expect(last.next.previous, last);
    });
  });

  group('years', () {
    test('a year runs January 1 to December 31', () {
      expect(
        containing(GoalCadence.year, '2027-07-04').range,
        range('2027-01-01', '2027-12-31'),
      );
    });

    test('a leap year has 366 days', () {
      expect(containing(GoalCadence.year, '2028-07-04').dayCount, 366);
      expect(containing(GoalCadence.year, '2027-07-04').dayCount, 365);
    });

    test('next and previous are the adjacent years', () {
      final year = containing(GoalCadence.year, '2027-07-04');

      expect(year.next.range, range('2028-01-01', '2028-12-31'));
      expect(year.previous.range, range('2026-01-01', '2026-12-31'));
    });
  });

  test('periods are equal when cadence and dates match', () {
    final period = containing(GoalCadence.month, '2027-01-01');

    expect(period, containing(GoalCadence.month, '2027-01-31'));
    expect(
      period.hashCode,
      containing(GoalCadence.month, '2027-01-31').hashCode,
    );
    expect(period, isNot(containing(GoalCadence.quarter, '2027-01-01')));
    expect(period, isNot(period.next));
  });

  test('a fixed cadence has no calendar period', () {
    expect(
      () => containing(GoalCadence.fixed, '2027-01-01'),
      throwsArgumentError,
    );
  });
}
