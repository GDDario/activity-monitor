import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:flutter_test/flutter_test.dart';

LocalDate d(String value) => LocalDate.parse(value);
LocalDateRange r(String start, String end) => LocalDateRange(d(start), d(end));

void main() {
  test('day uses the preceding whole day and has no parts', () {
    final span = IndicatorSpan(IndicatorPeriod.day, d('2024-01-01'));
    expect(span.range, r('2024-01-01', '2024-01-01'));
    expect(span.elapsed, span.range);
    expect(span.previous, r('2023-12-31', '2023-12-31'));
    expect(span.parts, isEmpty);
  });
  test('week starts Sunday and includes future daily parts', () {
    final span = IndicatorSpan(IndicatorPeriod.week, d('2024-01-03'));
    expect(span.range, r('2023-12-31', '2024-01-06'));
    expect(span.elapsed, r('2023-12-31', '2024-01-03'));
    expect(span.previous, r('2023-12-24', '2023-12-27'));
    expect(
      span.parts,
      List.generate(
        7,
        (i) => LocalDateRange(
          d('2023-12-31').addDays(i),
          d('2023-12-31').addDays(i),
        ),
      ),
    );
  });
  test('month clamps comparison to the shorter previous month', () {
    final span = IndicatorSpan(IndicatorPeriod.month, d('2024-03-31'));
    expect(span.previous, r('2024-02-01', '2024-02-29'));
    expect(span.parts.length, 31);
  });
  test('month compares the same elapsed days after a longer month', () {
    final span = IndicatorSpan(IndicatorPeriod.month, d('2024-02-29'));
    expect(span.range, r('2024-02-01', '2024-02-29'));
    expect(span.previous, r('2024-01-01', '2024-01-29'));
    expect(span.parts.length, 29);
  });
  test('closed past February compares the entire longer January', () {
    final span = IndicatorSpan(
      IndicatorPeriod.month,
      d('2024-02-29'),
      isPast: true,
    );
    expect(span.previous, r('2024-01-01', '2024-01-31'));
  });
  test('an unfinished past indicator compares the same elapsed days', () {
    final span = IndicatorSpan(
      IndicatorPeriod.month,
      d('2024-02-24'),
      isPast: true,
    );
    expect(span.previous, r('2024-01-01', '2024-01-24'));
  });
  test('quarter weeks are cut at both boundaries', () {
    final span = IndicatorSpan(IndicatorPeriod.quarter, d('2024-05-15'));
    expect(span.range, r('2024-04-01', '2024-06-30'));
    expect(span.previous, r('2024-01-01', '2024-02-14'));
    expect(span.parts.first, r('2024-04-01', '2024-04-06'));
    expect(span.parts.last, r('2024-06-30', '2024-06-30'));
  });
  test('year parts include all months and previous elapsed leap days', () {
    final span = IndicatorSpan(IndicatorPeriod.year, d('2024-12-31'));
    expect(span.previous, r('2023-01-01', '2023-12-31'));
    expect(span.parts.length, 12);
    expect(span.parts[1], r('2024-02-01', '2024-02-29'));
  });
}
