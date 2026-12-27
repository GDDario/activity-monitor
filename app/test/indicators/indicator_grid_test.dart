import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/ui/indicators/widgets/indicator_grid.dart';

void main() {
  testWidgets('grid aligns the tiles in a row and fills the incomplete row', (
    tester,
  ) async {
    Widget box(String id, double height) => Align(
      key: ValueKey(id),
      child: SizedBox(height: height),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 700,
              child: IndicatorGrid(
                compact: false,
                tiles: [
                  (wide: false, child: box('a', 90)),
                  (wide: false, child: box('b', 120)),
                  (wide: true, child: box('c', 80)),
                  (wide: false, child: box('d', 100)),
                  (wide: false, child: box('e', 60)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Rect tile(String id) => tester.getRect(find.byKey(ValueKey(id)));
    expect(tile('a').height, tile('b').height);
    expect(tile('b').right - tile('a').left, 700);
    expect(tile('c').width + 16 + tile('d').width, 700);
    expect(tile('e').width, 700);
  });
}
