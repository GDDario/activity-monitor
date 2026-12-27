import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';

import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/people/views/person_detail_sheet.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';

import 'people_directory.dart';
import 'tracking_pages_fake.dart';
import 'wide_app.dart';

Finder _row(String id) => find.byKey(ValueKey('person-row-$id'));
final _pane = find.byKey(const ValueKey('person-pane'));
Finder _inPane(String text) =>
    find.descendant(of: _pane, matching: find.text(text));

bool _selected(WidgetTester tester, String id) =>
    tester
        .widget<Semantics>(
          find
              .descendant(
                of: _row(id),
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.button == true,
                ),
              )
              .first,
        )
        .properties
        .selected ==
    true;

Future<WideApp> _open(
  WidgetTester tester,
  PeopleDirectory directory, {
  Size size = const Size(1280, 720),
  bool pt = false,
  bool dark = false,
  double scale = 1,
}) async {
  final app = WideApp()..directory = directory;
  await app.pump(tester, size: size, pt: pt, dark: dark, scale: scale);
  await app.go(tester, '/people');
  return app;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final action in ['Edit', 'Start focus']) {
    testWidgets('$action works after the pane it came from is gone', (
      tester,
    ) async {
      final tracking = TrackingPagesFake()
        ..details['a-0'] = TrackingDetail(
          id: 'a-0',
          title: 'Paint',
          revision: 0,
          setup: TrackingSetup(),
          logs: [],
        );
      final app = WideApp()
        ..directory = PeopleDirectory()
        ..tracking = tracking;
      await app.pump(tester);
      await app.go(tester, '/people');
      await _tap(tester, _inPane('a activity 0'));
      expect(find.text('Paint'), findsOneWidget);

      tester.view.physicalSize = const Size(700, 600);
      await tester.pumpAndSettle();
      expect(_pane, findsNothing);
      await _tap(tester, find.text(action));

      expect(tester.takeException(), isNull);
      if (action == 'Start focus') {
        expect(find.byType(FocusView), findsOneWidget);
      } else {
        expect(app.created, ['task 2026-11-17']);
      }
    });
  }

  testWidgets('a table with column headers beside the first person', (
    tester,
  ) async {
    await _open(tester, PeopleDirectory());

    for (final header in [
      'Person',
      'Categories',
      'Today',
      'Last activity with you',
    ]) {
      expect(find.text(header), findsWidgets, reason: header);
    }
    for (final fact in [
      'Collaborators',
      '3 people',
      'Active shared tasks today',
      'Work dynamic today',
      '71% solo, 29% collaborative',
    ]) {
      expect(find.text(fact), findsOneWidget, reason: fact);
    }
    expect(
      find.descendant(of: _row('a'), matching: find.text('AS')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row('a'), matching: find.text('2 active tasks')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row('a'),
        matching: find.text('Cook dinner, Nov 12'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row('b'), matching: find.text('Nothing shared')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row('b'), matching: find.text('None yet')),
      findsOneWidget,
    );
    expect(_selected(tester, 'a'), isTrue);
    expect(_selected(tester, 'b'), isFalse);
    expect(_inPane('Ana Souza'), findsOneWidget);
    expect(_inPane('Household, Family'), findsOneWidget);
    expect(_inPane('a activity 0'), findsOneWidget);
    expect(_inPane('1–20 of 21'), findsOneWidget);
    expect(find.byType(UndoBarOverlay), findsOneWidget);
  });

  testWidgets('search and filters move the selection to a visible person', (
    tester,
  ) async {
    await _open(tester, PeopleDirectory());
    await _tap(tester, find.text('Leo'));
    expect(_selected(tester, 'b'), isTrue);
    expect(_inPane('b activity 0'), findsOneWidget);

    // Leo leaves the list; the one after him takes over.
    await _tap(tester, find.byKey(const ValueKey('people-filter-work')));
    expect(_selected(tester, 'c'), isTrue);
    expect(_inPane('Marina'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('people-filter-all')));
    expect(_selected(tester, 'c'), isTrue);

    await tester.enterText(
      find.byKey(const ValueKey('people-search')),
      'nobody',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No people match your search and filter.'),
      findsOneWidget,
    );
    expect(_pane, findsNothing);
    await _tap(tester, find.text('Show everyone'));
    expect(_selected(tester, 'a'), isTrue);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('people-search')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('selection, search and filter survive resizing', (tester) async {
    await _open(tester, PeopleDirectory());
    await _tap(tester, find.byKey(const ValueKey('people-filter-household')));
    await _tap(tester, find.text('Leo'));

    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();
    expect(_pane, findsNothing);
    expect(find.text('Marina'), findsNothing);

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(_selected(tester, 'b'), isTrue);
    expect(_inPane('Leo'), findsOneWidget);
    expect(find.text('Marina'), findsNothing);
  });

  testWidgets('the pane orders and pages shared activities', (tester) async {
    final directory = PeopleDirectory();
    await _open(tester, directory);

    await _tap(tester, _inPane('Next'));
    expect(_inPane('21–21 of 21'), findsOneWidget);
    expect(_inPane('a activity 20'), findsOneWidget);

    // A saved change reloads the same page.
    directory.reads.clear();
    directory.events.add('a');
    await tester.pumpAndSettle();
    expect(directory.reads, ['a 1 false']);

    await _tap(tester, _inPane('Oldest first'));
    expect(_inPane('1–20 of 21'), findsOneWidget);
    expect(directory.reads.last, 'a 0 true');
  });

  testWidgets('an activity opens and keeps its actions', (tester) async {
    final app = await _open(tester, PeopleDirectory());

    expect(
      find.descendant(of: _pane, matching: find.byTooltip('Task actions')),
      findsNWidgets(20),
    );
    await _tap(tester, _inPane('a activity 0'));
    expect(app.created, ['tracking']);
  });

  testWidgets('a late history never replaces the selected person', (
    tester,
  ) async {
    final directory = PeopleDirectory()..held['a'] = Completer<void>();
    final app = WideApp()..directory = directory;
    await app.pump(tester);
    app.container.read(appRouterProvider).go('/people');
    // The held history keeps its progress indicator spinning.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Leo'));
    await tester.pumpAndSettle();
    directory.held['a']!.complete();
    await tester.pumpAndSettle();

    expect(_inPane('b activity 0'), findsOneWidget);
    expect(_inPane('a activity 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed history offers retry', (tester) async {
    final directory = PeopleDirectory()..historyFails = true;
    await _open(tester, directory);
    expect(
      _inPane('People are unavailable. Please try again.'),
      findsOneWidget,
    );
    directory.historyFails = false;
    await _tap(tester, _inPane('Retry'));
    expect(_inPane('a activity 0'), findsOneWidget);
  });

  testWidgets('the edit action saves and a created person is selected', (
    tester,
  ) async {
    await _open(tester, PeopleDirectory());

    await _tap(tester, find.byTooltip('Edit Person'));
    await tester.enterText(
      find.byKey(const ValueKey('person-name')),
      'Ana Lima',
    );
    await _tap(tester, find.text('Save person'));
    expect(_inPane('Ana Lima'), findsOneWidget);

    await _tap(tester, find.text('New Person'));
    await tester.enterText(find.byKey(const ValueKey('person-name')), 'Tomas');
    await _tap(tester, find.text('Save person'));
    expect(_inPane('Tomas'), findsOneWidget);
    expect(_inPane('None'), findsOneWidget);

    // Hidden by the filter, a new person leaves the selection alone.
    await _tap(tester, find.byKey(const ValueKey('people-filter-work')));
    await _tap(tester, find.text('New Person'));
    await tester.enterText(find.byKey(const ValueKey('person-name')), 'Zoe');
    await _tap(tester, find.text('Save person'));
    expect(_inPane('Marina'), findsOneWidget);
  });

  testWidgets('without room for the pane, a person opens as a sheet', (
    tester,
  ) async {
    await _open(tester, PeopleDirectory(), size: const Size(840, 600));
    expect(find.byType(SplitView), findsOneWidget);
    expect(_pane, findsNothing);
    expect(_selected(tester, 'a'), isFalse);

    await _tap(tester, find.text('Leo'));
    expect(find.byType(PersonDetailSheet), findsOneWidget);
    expect(find.text('1–20 of 21'), findsOneWidget);
  });

  testWidgets('empty and unavailable directories say different things', (
    tester,
  ) async {
    final directory = PeopleDirectory(PeopleSnapshot());
    await _open(tester, directory);
    const empty = 'Your companions start here. Add someone to share a rhythm.';
    expect(find.text(empty), findsOneWidget);
    expect(find.text('Show everyone'), findsNothing);
    expect(_pane, findsNothing);

    directory.failure = PeopleFailure.storageUnavailable;
    directory.events.add('x');
    await tester.pumpAndSettle();
    expect(find.text(empty), findsNothing);
    expect(
      find.text('People are unavailable. Please try again.'),
      findsOneWidget,
    );
    directory.failure = null;
    await _tap(tester, find.text('Retry'));
    expect(find.text(empty), findsOneWidget);
  });
}
