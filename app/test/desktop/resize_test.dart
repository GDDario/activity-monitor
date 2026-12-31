import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/calendar_data.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/home_fixture.dart';
import 'people_directory.dart';
import 'tracking_pages_fake.dart';
import 'wide_app.dart';

const _wide = Size(1280, 720);
const _compact = Size(700, 800);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

bool _chosen(WidgetTester tester, String label) =>
    tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;

/// The pane's text, to tell which item is selected.
Finder _within(String key, String text) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));

String? _typed(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller?.text;

void main() {
  testWidgets('crossing 840 px keeps each destination, its filter, search and '
      'selection', (tester) async {
    final app = WideApp()
      ..agenda = [homeTask('Algebra'), homeTask('Botany')]
      ..directory = PeopleDirectory()
      ..tracking = (TrackingPagesFake()
        ..addFinished('a', 'Atlas', days: [9])
        ..addFinished('b', 'Bestiary', days: [10]))
      ..calendarData = CalendarData([
        CalendarEntry(
          id: 'solo',
          title: 'Alone',
          date: DateTime(2026, 11, 20),
          cadence: CalendarCadence.oneTime,
          participantIds: const [],
          isDone: false,
        ),
      ], const []);
    app.goals.goals.add(testGoal('monthly'));
    await app.pump(tester, size: _wide);

    Future<void> cross(void Function() kept) async {
      // Wide to compact and back, then compact to wide once more.
      for (var time = 0; time < 2; time++) {
        await _resize(tester, _compact);
        await _resize(tester, _wide);
        kept();
      }
    }

    // Today: the scope, the second task and a half-typed quick add.
    final quickAdd = find.widgetWithText(TextField, 'Add a task for today');
    await _tap(tester, find.widgetWithText(FilterChip, 'Solo'));
    await _tap(tester, find.text('Botany'));
    await tester.enterText(find.byType(TextField), 'Buy sta');
    await cross(() {
      expect(app.path, '/');
      expect(_chosen(tester, 'Solo'), isTrue);
      expect(find.text('Botany'), findsNWidgets(2));
      expect(_typed(tester, quickAdd), 'Buy sta');
    });

    // Calendar: the filter and the selected day.
    await app.go(tester, '/calendar');
    await _tap(tester, find.widgetWithText(FilterChip, 'One-Time'));
    await _tap(tester, find.byKey(const ValueKey('day-2026-11-20')));
    await cross(() {
      expect(app.path, '/calendar');
      expect(_chosen(tester, 'One-Time'), isTrue);
      expect(_within('selected-day', 'Alone'), findsOneWidget);
    });

    // People: the search, the category and the second person.
    await app.go(tester, '/people');
    await _tap(tester, find.byKey(const ValueKey('people-filter-household')));
    await tester.enterText(find.byKey(const ValueKey('people-search')), 'o');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Leo'));
    await cross(() {
      expect(app.path, '/people');
      expect(_typed(tester, find.byKey(const ValueKey('people-search'))), 'o');
      expect(find.text('Marina'), findsNothing);
      expect(_within('person-pane', 'Leo'), findsOneWidget);
    });

    await app.go(tester, '/progress');
    await _tap(tester, find.byKey(const ValueKey('goal-monthly')));
    await cross(() {
      expect(app.path, '/progress');
      expect(_within('goal-pane', 'monthly'), findsOneWidget);
    });

    await app.go(tester, '/task-types');
    await _tap(tester, find.text('Watercolor').first);
    await cross(() {
      expect(app.path, '/task-types');
      expect(find.widgetWithText(TextFormField, 'Watercolor'), findsOneWidget);
    });

    await app.go(tester, '/finished-tasks');
    await _tap(tester, find.text('Bestiary'));
    await cross(() {
      expect(app.path, '/finished-tasks');
      expect(_within('finished-pane', 'Bestiary'), findsOneWidget);
    });

    await app.go(tester, '/profile');
    final name = find.byKey(const ValueKey('profile-name'));
    await tester.enterText(name, 'Robin W');
    await cross(() {
      expect(app.path, '/profile');
      expect(find.text('Robin W'), findsOneWidget);
    });
  });
}
