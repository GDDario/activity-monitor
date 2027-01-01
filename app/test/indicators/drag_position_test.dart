import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/indicators/drag_position.dart';

void main() {
  const tiles = [
    Rect.fromLTWH(0, 0, 100, 80),
    Rect.fromLTWH(112, 0, 100, 80),
    Rect.fromLTWH(0, 92, 212, 80),
    Rect.fromLTWH(0, 184, 100, 80),
    Rect.fromLTWH(112, 184, 100, 80),
  ];

  test('resolves halves, gaps and positions after removal', () {
    expect(indicatorDropIndex(const Offset(10, 30), tiles, 4), 0);
    expect(indicatorDropIndex(const Offset(106, 30), tiles, 4), 1);
    expect(indicatorDropIndex(const Offset(190, 30), tiles, 0), 1);
    expect(indicatorDropIndex(const Offset(100, 100), tiles, 0), 1);
    expect(indicatorDropIndex(const Offset(100, 160), tiles, 0), 2);
    expect(indicatorDropIndex(const Offset(100, 300), tiles, 0), 4);
    expect(indicatorDropIndex(const Offset(10, 30), tiles, 0), isNull);
    expect(indicatorDropIndex(const Offset(90, 30), tiles, 0), isNull);
  });

  test('marks a full row horizontally and a shared row vertically', () {
    final shared = indicatorInsertion(const Offset(190, 30), tiles)!;
    expect(
      (shared.slot, shared.tile, shared.after, shared.vertical),
      (2, 1, true, true),
    );
    final full = indicatorInsertion(const Offset(100, 100), tiles)!;
    expect(
      (full.slot, full.tile, full.after, full.vertical),
      (2, 2, false, false),
    );
    final below = indicatorInsertion(const Offset(10, 300), tiles)!;
    expect(below.slot, 5);
    expect(indicatorDropIndex(const Offset(10, 300), tiles, 4), isNull);
    expect(indicatorDropIndex(Offset.zero, const [], 0), isNull);
  });
}
