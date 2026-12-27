import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'calendar_app.dart';
import 'fonts.dart';

final _pane = find.byKey(const ValueKey('selected-day'));
Finder _cell(int day, int month) =>
    find.byKey(ValueKey('day-2026-$month-$day'));

void main() {
  // What fits depends on the width of the text, so the app's fonts are used.
  // What fits depends on the width of the text, so the app's fonts are used.
  setUpAll(loadAppFonts);

  testWidgets('the month and the day fit a 1280 by 720 window', (tester) async {
    for (final (month, days) in [(11, 35), (8, 42)]) {
      final app = CalendarApp();
      await app.pump(tester, selected: DateTime(2026, month, 19));
      expect(
        find.byWidgetPredicate((w) => '${w.key}'.contains("'day-")),
        findsNWidgets(days),
      );
      final scroll = tester.state<ScrollableState>(
        find
            .ancestor(of: _cell(19, month), matching: find.byType(Scrollable))
            .first,
      );
      expect(scroll.position.maxScrollExtent, 0);
      expect(tester.getTopLeft(_pane).dx, greaterThan(900));
      expect(tester.takeException(), isNull);
      await app.close(tester);
    }
  });
}
