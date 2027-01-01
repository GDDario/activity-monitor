import 'package:material_ui/material_ui.dart';

import 'package:app/ui/indicators/tile_layout.dart';

const indicatorWidePadding = 32.0;
const indicatorCompactPadding = 16.0;

class IndicatorGrid extends StatelessWidget {
  const IndicatorGrid({super.key, required this.tiles, required this.compact})
    : _fillsViewport = false,
      spacingScale = 1;

  const IndicatorGrid.filling({
    super.key,
    required this.tiles,
    required this.compact,
    required this.spacingScale,
  }) : _fillsViewport = true;

  final List<({bool wide, Widget child})> tiles;
  final bool compact, _fillsViewport;
  final double spacingScale;

  @override
  Widget build(BuildContext context) {
    final gap = (compact ? 12 : 16) * spacingScale;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    if (!_fillsViewport) {
      return LayoutBuilder(
        builder: (context, constraints) => Column(
          spacing: gap,
          children: _rows(constraints.maxWidth, scale, gap),
        ),
      );
    }
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final rows = _rows(constraints.crossAxisExtent, scale, gap);
        return SliverMainAxisGroup(
          slivers: [
            for (final (index, row) in rows.indexed) ...[
              if (index > 0) SliverToBoxAdapter(child: SizedBox(height: gap)),
              if (index == rows.length - 1)
                SliverLayoutBuilder(
                  builder: (context, constraints) => SliverToBoxAdapter(
                    child: IndicatorGridRow(
                      width: row.width,
                      gap: gap,
                      tiles: row.tiles,
                      minHeight:
                          (constraints.viewportMainAxisExtent -
                                  constraints.precedingScrollExtent)
                              .clamp(0, double.infinity),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(child: row),
            ],
          ],
        );
      },
    );
  }

  List<IndicatorGridRow> _rows(double width, double scale, double gap) => [
    for (final row in indicatorRows(
      tiles.map((tile) => tile.wide).toList(),
      indicatorColumns(width, scale, compact: compact, gap: gap),
    ))
      IndicatorGridRow(
        width: width,
        gap: gap,
        tiles: [
          for (final tile in row)
            (fraction: tile.fraction, child: tiles[tile.index].child),
        ],
      ),
  ];
}

class IndicatorGridRow extends StatelessWidget {
  const IndicatorGridRow({
    super.key,
    required this.width,
    required this.gap,
    required this.tiles,
    this.minHeight = 0,
  });

  final double width, gap, minHeight;
  final List<({double fraction, Widget child})> tiles;

  @override
  Widget build(BuildContext context) => Table(
    defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
    columnWidths: {
      for (final (index, tile) in tiles.indexed) ...{
        2 * index: FixedColumnWidth((width + gap) * tile.fraction - gap),
        if (index > 0) 2 * index - 1: FixedColumnWidth(gap),
      },
    },
    children: [
      TableRow(
        children: [
          for (final (index, tile) in tiles.indexed) ...[
            if (index > 0) const SizedBox.shrink(),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: tile.child,
            ),
          ],
        ],
      ),
    ],
  );
}
