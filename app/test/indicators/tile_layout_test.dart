import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/indicators/tile_layout.dart';

void main() {
  test('column count follows width, text scale and window type', () {
    expect(indicatorColumns(1000, 1, compact: false), 4);
    expect(indicatorColumns(1000, 2, compact: false), 2);
    expect(indicatorColumns(1000, 1, compact: true), 2);
    expect(indicatorColumns(100, 2, compact: true), 1);
  });

  test('rows preserve order and grow when the next tile does not fit', () {
    final rows = indicatorRows([false, false, true, false], 3);
    expect(rows.map((row) => row.map((tile) => tile.index).toList()), [
      [0, 1],
      [2, 3],
    ]);
    expect(rows.first.map((tile) => tile.fraction).toList(), [0.5, 0.5]);
    expect(rows.last.map((tile) => tile.fraction).toList(), [2 / 3, 1 / 3]);
  });

  test('column count reserves room for gaps between minimum-width tiles', () {
    expect(indicatorColumns(450, 1, compact: false, gap: 16), 1);
    expect(indicatorColumns(456, 1, compact: false, gap: 16), 2);
    expect(indicatorColumns(312, 1, compact: true, gap: 12), 2);
  });

  test('a wide tile occupies one column on a single-column layout', () {
    expect(indicatorRows([true], 1).single.single.fraction, 1);
  });
}
