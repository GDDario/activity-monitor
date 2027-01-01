import 'dart:math' as math;

import 'package:flutter/widgets.dart';

typedef IndicatorInsertion = ({int slot, int tile, bool after, bool vertical});

IndicatorInsertion? indicatorInsertion(Offset pointer, List<Rect> tiles) {
  if (tiles.isEmpty) return null;
  var rowStart = 0;
  var closestStart = 0;
  var closestEnd = 0;
  var distance = double.infinity;
  while (rowStart < tiles.length) {
    var rowEnd = rowStart + 1;
    while (rowEnd < tiles.length &&
        (tiles[rowEnd].top - tiles[rowStart].top).abs() < 1) {
      rowEnd++;
    }
    final row = tiles[rowStart];
    final dy = math.max(
      0.0,
      math.max(row.top - pointer.dy, pointer.dy - row.bottom),
    );
    if (dy < distance) {
      distance = dy;
      closestStart = rowStart;
      closestEnd = rowEnd;
    }
    rowStart = rowEnd;
  }
  final vertical = closestEnd - closestStart != 1;
  var slot = closestStart;
  if (!vertical) {
    if (pointer.dy >= tiles[closestStart].center.dy) slot++;
  } else {
    for (var i = closestStart; i < closestEnd; i++) {
      if (pointer.dx >= tiles[i].center.dx) slot = i + 1;
    }
  }
  if (pointer.dy < tiles.first.top) slot = 0;
  if (pointer.dy > tiles.last.bottom) slot = tiles.length;
  final after = slot == closestEnd || slot == tiles.length;
  return (
    slot: slot,
    tile: after ? slot - 1 : slot,
    after: after,
    vertical: vertical,
  );
}

int? indicatorDropIndex(Offset pointer, List<Rect> tiles, int dragged) {
  if (dragged < 0 || dragged >= tiles.length) return null;
  final insertion = indicatorInsertion(pointer, tiles);
  if (insertion == null) return null;
  final slot = insertion.slot;
  final destination = slot > dragged ? slot - 1 : slot;
  return destination == dragged ? null : destination;
}
