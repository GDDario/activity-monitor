import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/widgets/desktop_sidebar.dart';

import 'tracking_pages_fake.dart';
import 'wide_app.dart';

Finder get _pane => find.byKey(const ValueKey('type-pane'));
Finder _row(String id) => find.byKey(ValueKey('type-row-$id'));
Finder _inPane(Finder finder) => find.descendant(of: _pane, matching: finder);
Finder _inRow(String id, Finder finder) =>
    find.descendant(of: _row(id), matching: finder);
Finder _entry(String label) => find.descendant(
  of: find.byType(DesktopSidebar),
  matching: find.text(label),
);
Finder get _name => _inPane(find.widgetWithText(TextFormField, 'Name'));
Finder get _question => find.text('Discard unsaved changes?');

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<(WideApp, TrackingPagesFake)> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
}) async {
  final fake = TrackingPagesFake();
  final app = WideApp()..tracking = fake;
  await app.pump(tester, size: size);
  await app.go(tester, '/task-types');
  return (app, fake);
}

/// Selects the custom type and renames it without saving.
Future<void> _dirty(WidgetTester tester) async {
  await _tap(tester, _inRow(watercolorId, find.text('Watercolor')));
  await tester.enterText(_name, 'Gouache');
  await tester.pumpAndSettle();
}

String _draftName(WidgetTester tester) => tester
    .widget<EditableText>(
      find.descendant(of: _name, matching: find.byType(EditableText)),
    )
    .controller
    .text;

void main() {
  testWidgets('groups types with localized counts and semantic headings', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);
    expect(find.text('Custom (1)'), findsOneWidget);
    expect(find.text('Built-in (${fake.types.length - 1})'), findsOneWidget);
    expect(find.text('Hidden (1)'), findsNothing);
    await _tap(tester, _inRow(builtin('Book').id, find.text('Hide')));
    expect(find.text('Hidden (1)'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.text('Hidden (1)'))
          .getSemanticsData()
          .flagsCollection
          .isHeader,
      isTrue,
    );
  });

  testWidgets('first selects the top row of the grouped list', (tester) async {
    await _open(tester);
    expect(_name, findsOneWidget);
    expect(_draftName(tester), 'Watercolor');
  });

  testWidgets('is a destination with list and details together', (
    tester,
  ) async {
    final fake = TrackingPagesFake();
    final app = WideApp()..tracking = fake;
    await app.pump(tester);

    await _tap(tester, _entry('Task types'));

    expect(app.path, '/task-types');
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('What each kind of task records'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create type'), findsOneWidget);
    expect(
      tester
          .getSemantics(_entry('Task types'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    expect(_inRow(watercolorId, find.text('Creative')), findsOneWidget);
    expect(_inRow(watercolorId, find.text('2 fields')), findsOneWidget);
    // General is read-only and cannot be hidden.
    final general = builtin('General').id;
    await _tap(tester, _inRow(general, find.text('General')));
    expect(
      _inPane(find.text('Comes with the app. Its fields stay the same.')),
      findsOneWidget,
    );
    expect(_inPane(find.byType(TextFormField)), findsNothing);
    expect(_inPane(find.text('Hide')), findsNothing);
  });

  testWidgets('a built-in type shows its fields and can be hidden', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);
    final book = builtin('Book').id;

    await _tap(tester, _inRow(book, find.text('Book')));

    expect(_inPane(find.text('Total pages')), findsOneWidget);
    expect(_inPane(find.text('Task setup, Number, required')), findsOneWidget);
    expect(_inPane(find.byTooltip('Edit')), findsNothing);
    expect(_inRow(book, find.text('Hidden')), findsNothing);

    await _tap(tester, _inPane(find.text('Hide')));

    expect(fake.types.singleWhere((t) => t.id == book).hidden, isTrue);
    expect(_inRow(book, find.text('Hidden')), findsOneWidget);
    expect(_inRow(book, find.text('Show')), findsOneWidget);
  });

  testWidgets('a custom type is edited and saved in place', (tester) async {
    final (_, fake) = await _open(tester);
    await _dirty(tester);

    expect(find.byType(Dialog), findsNothing);
    await _tap(tester, _inPane(find.widgetWithText(FilledButton, 'Save')));

    expect(fake.types.last.name, 'Gouache');
    expect(find.text('Type saved'), findsOneWidget);
    expect(_inRow(watercolorId, find.text('Gouache')), findsOneWidget);
    // A saved draft never asks.
    await _tap(tester, _inRow(builtin('Book').id, find.text('Book')));
    expect(_question, findsNothing);
    expect(_inPane(find.text('Total pages')), findsOneWidget);
  });

  testWidgets('fields are moved, removed and added in the field dialog', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);
    await _tap(tester, _inRow(watercolorId, find.text('Watercolor')));

    await _tap(tester, _inPane(find.byTooltip('Move up').last));
    await _tap(tester, _inPane(find.text('Add field')));
    expect(find.byType(Dialog), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Label'),
      'Colors mixed',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Save').last);
    await _tap(tester, _inPane(find.widgetWithText(FilledButton, 'Save')));

    expect(
      [for (final f in fake.types.last.fields) f.label],
      ['Sketches finished', 'Paper size', 'Colors mixed'],
    );
  });

  testWidgets('Discard restores the saved type', (tester) async {
    await _open(tester);
    await _dirty(tester);

    await _tap(tester, _inPane(find.text('Discard')));

    expect(_draftName(tester), 'Watercolor');
    await _tap(tester, _inRow(builtin('Book').id, find.text('Book')));
    expect(_question, findsNothing);
  });

  testWidgets('hiding keeps the draft, which can still be saved', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);
    await _dirty(tester);

    await _tap(tester, _inRow(watercolorId, find.text('Hide')));
    expect(_draftName(tester), 'Gouache');
    await _tap(tester, _inPane(find.widgetWithText(FilledButton, 'Save')));

    expect(fake.types.last.name, 'Gouache');
    expect(fake.types.last.hidden, isTrue);
  });

  for (final (way, leave, path)
      in <(String, Future<void> Function(WidgetTester), String)>[
        (
          'another type',
          (t) => _tap(t, _inRow(builtin('Book').id, find.text('Book'))),
          '/task-types',
        ),
        ('New type', (t) => _tap(t, find.text('Create type')), '/task-types'),
        ('the sidebar', (t) => _tap(t, _entry('Calendar')), '/calendar'),
        ('the Profile entry', (t) => _tap(t, _entry('Profile')), '/profile'),
        (
          'system back',
          (t) async {
            // Answers only once the question is, so it is not awaited here.
            unawaited(t.binding.handlePopRoute());
            await t.pumpAndSettle();
          },
          '/task-types',
        ),
      ]) {
    testWidgets('unsaved changes are asked about before $way', (tester) async {
      final (app, fake) = await _open(tester);
      await _dirty(tester);
      await leave(tester);
      expect(_question, findsOneWidget);
      await _tap(tester, find.text('Keep editing'));
      expect(_draftName(tester), 'Gouache');
      expect(_inPane(find.text('Edit type')), findsOneWidget);

      // Asked again, and discarding goes where the person wanted.
      await leave(tester);
      await _tap(tester, find.widgetWithText(FilledButton, 'Discard'));
      expect(fake.types.last.name, 'Watercolor');
      expect(app.path, path);
      if (path == '/task-types') {
        await _tap(tester, _inRow(watercolorId, find.text('Watercolor')));
        expect(_draftName(tester), 'Watercolor');
      }
    });
  }

  testWidgets('its own entry and an unchanged type never ask', (tester) async {
    final (app, _) = await _open(tester);
    await _tap(tester, _inRow(watercolorId, find.text('Watercolor')));
    await _tap(tester, _inRow(builtin('Book').id, find.text('Book')));
    expect(_question, findsNothing);
    await _dirty(tester);
    await _tap(tester, _entry('Task types'));
    expect(_question, findsNothing);
    expect(_draftName(tester), 'Gouache');
    expect(app.path, '/task-types');
  });

  testWidgets('a new type is selected once saved, Cancel goes back', (
    tester,
  ) async {
    final (_, fake) = await _open(tester);
    await _tap(tester, _inRow(builtin('Book').id, find.text('Book')));

    await _tap(tester, find.text('Create type'));
    expect(_draftName(tester), '');
    await _tap(tester, _inPane(find.text('Cancel')));
    expect(_inPane(find.text('Total pages')), findsOneWidget);

    await _tap(tester, find.text('Create type'));
    await tester.enterText(_name, 'Pottery');
    await _tap(tester, _inPane(find.widgetWithText(FilledButton, 'Save')));

    expect(fake.types.last.name, 'Pottery');
    expect(_inPane(find.text('Edit type')), findsOneWidget);
    expect(_draftName(tester), 'Pottery');
  });

  testWidgets('Ctrl+N starts a new type', (tester) async {
    await _open(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_inPane(find.text('Create type')), findsOneWidget);
  });

  testWidgets('a version conflict keeps the draft and says so', (tester) async {
    final (_, fake) = await _open(tester);
    await _dirty(tester);
    fake.conflict = true;

    await _tap(tester, _inPane(find.widgetWithText(FilledButton, 'Save')));

    expect(
      find.text('This changed. Reload before trying again.'),
      findsOneWidget,
    );
    expect(_draftName(tester), 'Gouache');
  });

  testWidgets('the draft survives narrowing and widening', (tester) async {
    await _open(tester);
    await _dirty(tester);

    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSidebar), findsNothing);
    expect(find.byType(BottomAppBar), findsOneWidget);
    expect(_draftName(tester), 'Gouache');
    // Compact navigation asks too.
    await _tap(tester, find.widgetWithText(TextButton, 'Calendar'));
    expect(_question, findsOneWidget);
    await _tap(tester, find.text('Keep editing'));

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(_draftName(tester), 'Gouache');
  });

  testWidgets('without room for a pane the editor follows the list', (
    tester,
  ) async {
    await _open(tester, size: const Size(840, 600));
    expect(tester.getTopLeft(_pane).dy, greaterThan(600));

    await _tap(tester, _inRow(watercolorId, find.text('Watercolor')));

    expect(_name.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable types say so and can be tried again', (
    tester,
  ) async {
    final fake = TrackingPagesFake()..unavailable = true;
    final app = WideApp()..tracking = fake;
    await app.pump(tester);
    await app.go(tester, '/task-types');

    expect(find.text('Could not load your task types.'), findsOneWidget);
    expect(_pane, findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Create type'),
          )
          .onPressed,
      isNull,
    );
    fake.unavailable = false;
    await _tap(tester, find.text('Try again'));
    expect(_row(watercolorId), findsOneWidget);
  });
}
