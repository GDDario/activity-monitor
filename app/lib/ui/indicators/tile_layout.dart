import 'dart:math' as math;

typedef IndicatorTilePlacement = ({int index, double fraction});

int indicatorColumns(
  double width,
  double textScale, {
  required bool compact,
  double gap = 0,
}) {
  final minimum = (compact ? 150 : 220) * textScale;
  return ((width + gap) / (minimum + gap)).floor().clamp(1, compact ? 2 : 4);
}

List<List<IndicatorTilePlacement>> indicatorRows(List<bool> wide, int columns) {
  assert(columns > 0);
  final rows = <List<IndicatorTilePlacement>>[];
  var pending = <({int index, int span})>[];
  var used = 0;

  void finish() {
    if (pending.isEmpty) return;
    rows.add([
      for (final tile in pending)
        (index: tile.index, fraction: tile.span / used),
    ]);
    pending = [];
    used = 0;
  }

  for (var i = 0; i < wide.length; i++) {
    final span = math.min(wide[i] ? 2 : 1, columns);
    if (used + span > columns) finish();
    pending.add((index: i, span: span));
    used += span;
    if (used == columns) finish();
  }
  finish();
  return rows;
}
