import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/widgets/desktop_header.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';

import 'calendar_app.dart';
import 'people_directory.dart';
import 'wide_app.dart';

/// The parts of the window the focus goes through, from the first Tab until it
/// comes back to where it started. A part is repeated where the focus left it
/// and returned.
Future<List<String>> _regions(WidgetTester tester, Finder pane) async {
  final parts = {
    'sidebar': find.byType(DesktopSidebar),
    'header': find.byType(DesktopHeader),
    'pane': pane,
  };
  final seen = <FocusNode>{};
  final regions = <String>[];
  while (true) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final node = FocusManager.instance.primaryFocus!;
    if (!seen.add(node)) return regions;
    final region =
        parts.entries
            .where(
              (part) => find
                  .descendant(
                    of: part.value,
                    matching: find.byElementPredicate(
                      (element) => element == node.context,
                    ),
                  )
                  .evaluate()
                  .isNotEmpty,
            )
            .firstOrNull
            ?.key ??
        'list';
    if (regions.lastOrNull != region) regions.add(region);
  }
}

void main() {
  testWidgets('Tab visits People part by part', (tester) async {
    final app = WideApp()..directory = PeopleDirectory();
    await app.pump(tester);
    await app.go(tester, '/people');

    expect(await _regions(tester, find.byKey(const ValueKey('person-pane'))), [
      'sidebar',
      'header',
      'list',
      'pane',
    ]);
  });

  testWidgets('Tab visits the calendar part by part', (tester) async {
    final app = CalendarApp()..busyDay();
    await app.pump(tester);

    expect(await _regions(tester, find.byKey(const ValueKey('selected-day'))), [
      'sidebar',
      'header',
      'list',
      'pane',
    ]);
    await app.close(tester);
  });
}
