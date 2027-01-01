import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/ui/core/widgets/desktop_header.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/focus/widgets/focus_banner.dart';

import 'wide_app.dart';

const _entries = [
  'Today',
  'Calendar',
  'Progress',
  'Indicators',
  'People',
  'Task types',
  'Finished tasks',
  'Profile',
];
const _entriesPt = [
  'Hoje',
  'Calendário',
  'Progresso',
  'Indicadores',
  'Pessoas',
  'Tipos de tarefa',
  'Tarefas finalizadas',
  'Perfil',
];
const _paths = [
  '/',
  '/calendar',
  '/progress',
  '/indicators',
  '/people',
  '/profile',
];

Finder _inSidebar(Finder finder) =>
    find.descendant(of: find.byType(DesktopSidebar), matching: finder);
Finder _inHeader(Finder finder) =>
    find.descendant(of: find.byType(DesktopHeader), matching: finder);
Finder _entry(String label) => _inSidebar(find.text(label));

Future<void> _ctrlN(
  WidgetTester tester, {
  LogicalKeyboardKey modifier = LogicalKeyboardKey.controlLeft,
}) async {
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

void main() {
  for (final pt in [false, true]) {
    testWidgets('wide destinations sit under a sidebar and a header '
        'Portuguese=$pt', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = WideApp();
      await app.pump(tester, pt: pt);
      final entries = pt ? _entriesPt : _entries;
      final destinations = {
        '/': (
          entries[0],
          pt
              ? 'terça-feira, 17 de novembro de 2026'
              : 'Tuesday, November 17, 2026',
          pt ? 'Bom dia. Respire e flua.' : 'Good morning. Breathe & Flow.',
        ),
        '/calendar': (
          entries[1],
          // The header names the period shown (REQ-DSK-012).
          pt ? 'Novembro de 2026' : 'November 2026',
          pt ? 'Uma visão tranquila dos próximos dias' : 'A gentler view ahead',
        ),
        '/progress': (
          entries[2],
          entries[2],
          pt ? 'Seu ritmo ao longo do tempo' : 'Your rhythm over time',
        ),
        '/indicators': (
          entries[3],
          entries[3],
          pt ? 'Seu trabalho à vista' : 'Your work in sight',
        ),
        '/people': (
          entries[4],
          entries[4],
          pt ? 'Ritmos compartilhados' : 'Shared rhythms',
        ),
        '/profile': (
          entries[7],
          entries[7],
          pt ? 'Um espaço com a sua identidade' : 'Make this space yours',
        ),
      };
      for (final MapEntry(key: path, value: (entry, title, phrase))
          in destinations.entries) {
        await tester.tap(_entry(entry));
        await tester.pumpAndSettle();
        expect(app.path, path);
        // Top to bottom, as designed.
        final tops = [
          for (final label in entries) tester.getTopLeft(_entry(label)).dy,
        ];
        expect(tops, [...tops]..sort());
        expect(_entry('Activity Monitor'), findsOneWidget);
        expect(_entry('Robin Ward'), findsOneWidget);
        for (final label in entries) {
          final node = tester.getSemantics(_entry(label));
          expect(
            node.flagsCollection.isSelected.toBoolOrNull(),
            label == entry,
            reason: '$label on $path',
          );
          final style = tester.widget<Text>(_entry(label)).style!;
          expect(
            style.fontWeight,
            label == entry ? FontWeight.w700 : FontWeight.w600,
          );
        }
        expect(_inHeader(find.text(title)), findsOneWidget);
        expect(_inHeader(find.text(phrase)), findsOneWidget);
        expect(
          find.byTooltip(pt ? 'Abrir notificações' : 'Open notifications'),
          findsOneWidget,
        );
        expect(find.byType(BottomAppBar), findsNothing);
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.byType(NavigationDrawer), findsNothing);
        expect(tester.widget<Scaffold>(find.byType(Scaffold)).drawer, isNull);
        expect(find.byTooltip(pt ? 'Abrir menu' : 'Open menu'), findsNothing);
        expect(find.byType(ScreenTitleBar), findsNothing);
        expect(tester.takeException(), isNull);
      }
      semantics.dispose();
    });
  }

  testWidgets('each header offers its create action', (tester) async {
    final app = WideApp();
    await app.pump(tester);
    for (final (path, label, expected, shortcut) in [
      ('/', 'New task', 'task 2026-11-17', true),
      ('/calendar', 'New task', 'task 2026-11-19', true),
      ('/people', 'New Person', 'person', false),
      ('/progress', 'New goal', 'goal', false),
    ]) {
      await app.go(tester, path);
      expect(find.text(label), findsOneWidget, reason: path);
      expect(
        _inHeader(find.text('Ctrl N')),
        shortcut ? findsOneWidget : findsNothing,
      );
      app.created.clear();
      await tester.tap(_inHeader(find.text(label)));
      await tester.pumpAndSettle();
      expect(app.created, [expected]);
    }
    await app.go(tester, '/profile');
    expect(_inHeader(find.byType(FilledButton)), findsNothing);
  });

  testWidgets('the sidebar opens task types and finished tasks', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    for (final label in ['Task types', 'Finished tasks']) {
      app.created.clear();
      await tester.tap(_entry(label));
      await tester.pumpAndSettle();
      expect(app.created, ['tracking'], reason: label);
    }
  });

  testWidgets('Ctrl+N creates without a click into the page first', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    for (final (path, expected) in [
      ('/', 'task 2026-11-17'),
      ('/calendar', 'task 2026-11-19'),
      ('/people', 'person'),
      ('/progress', 'goal'),
    ]) {
      await app.go(tester, path);
      app.created.clear();
      await _ctrlN(tester);
      expect(app.created, [expected], reason: path);
    }
    await app.go(tester, '/profile');
    app.created.clear();
    await _ctrlN(tester);
    expect(app.created, isEmpty);
  });

  testWidgets('Ctrl+N works after using the sidebar', (tester) async {
    final app = WideApp();
    await app.pump(tester);
    await tester.tap(_entry('People'));
    await tester.pumpAndSettle();
    await _ctrlN(tester);
    expect(app.created, ['person']);
  });

  testWidgets('Ctrl+N from a text field keeps the typed text', (tester) async {
    final app = WideApp();
    await app.pump(tester);
    await app.go(tester, '/people');
    final search = find.byKey(const ValueKey('people-search'));
    await tester.enterText(search, 'An');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(app.created, isEmpty);
    await _ctrlN(tester);
    expect(app.created, ['person']);
    expect(tester.widget<TextField>(search).controller!.text, 'An');
  });

  testWidgets('Ctrl+N still works after a click outside a text field', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    await app.go(tester, '/people');
    await tester.tap(find.byKey(const ValueKey('people-search')));
    await tester.pump();
    await tester.tapAt(const Offset(1270, 710), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await _ctrlN(tester);
    expect(app.created, ['person']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Ctrl+N does nothing while the action is unavailable', (
    tester,
  ) async {
    final app = WideApp()..todayFails = true;
    await app.pump(tester);
    final button = tester.widget<FilledButton>(
      _inHeader(find.byType(FilledButton)),
    );
    expect(button.onPressed, isNull);
    await _ctrlN(tester);
    expect(app.created, isEmpty);
  });

  testWidgets('Ctrl+N does nothing under a dialog and works after it', (
    tester,
  ) async {
    final app = WideApp();
    await app.pump(tester);
    showDialog<void>(
      context: tester.element(find.byType(DesktopHeader)),
      builder: (_) => const AlertDialog(content: TextField(autofocus: true)),
    );
    await tester.pumpAndSettle();
    await _ctrlN(tester);
    expect(app.created, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _ctrlN(tester);
    expect(app.created, ['task 2026-11-17']);
  });

  testWidgets('macOS uses Command+N and shows it', (tester) async {
    final app = WideApp();
    await app.pump(tester);
    expect(_inHeader(find.text('⌘ N')), findsOneWidget);
    await _ctrlN(tester);
    expect(app.created, isEmpty);
    await _ctrlN(tester, modifier: LogicalKeyboardKey.metaLeft);
    expect(app.created, ['task 2026-11-17']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('the sidebar shows the focus session and opens it', (
    tester,
  ) async {
    final app = WideApp()..focusing = true;
    await app.pump(tester);
    for (final path in _paths) {
      await app.go(tester, path);
      expect(_entry('In focus, 1 of 4'), findsOneWidget, reason: path);
      expect(_entry('25:00'), findsOneWidget);
      expect(_entry('Plan the week ahead'), findsOneWidget);
      expect(find.byType(FocusBanner), findsNothing);
    }
    await tester.tap(_entry('Plan the week ahead'));
    await tester.pumpAndSettle();
    expect(find.byType(FocusView), findsOneWidget);
  });

  testWidgets('sidebar names the current phase and interval', (tester) async {
    final app = WideApp()..focusing = true;
    await app.pump(tester);
    final model = app.container.read(focusViewModelProvider);
    expect(_entry('In focus, 1 of 4'), findsOneWidget);
    await model.select(FocusPhase.shortBreak);
    await tester.pump();
    expect(_entry('Short break, 1 of 4'), findsOneWidget);
    await model.select(FocusPhase.longBreak);
    await tester.pump();
    expect(_entry('Solo recharge, 1 of 4'), findsOneWidget);
  });

  test('the sidebar phrases breaks in sentence case in both languages', () {
    String at(bool pt, FocusPhase phase) => FocusStrings(pt).phaseAt(phase, 1);
    expect(at(false, FocusPhase.shortBreak), 'Short break, 1 of 4');
    expect(at(false, FocusPhase.longBreak), 'Solo recharge, 1 of 4');
    expect(at(true, FocusPhase.shortBreak), 'Pausa curta, 1 de 4');
    expect(at(true, FocusPhase.longBreak), 'Recarga, 1 de 4');
  });

  testWidgets('no focus card without a session', (tester) async {
    await WideApp().pump(tester);
    expect(_inSidebar(find.textContaining('In focus')), findsNothing);
    expect(find.byType(FocusBanner), findsNothing);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a short wide window reaches every entry at scale $scale', (
      tester,
    ) async {
      final app = WideApp();
      await app.pump(tester, size: const Size(900, 360), scale: scale);
      for (final (label, path) in [
        ('Profile', '/profile'),
        ('People', '/people'),
        ('Indicators', '/indicators'),
        ('Progress', '/progress'),
        ('Calendar', '/calendar'),
        ('Today', '/'),
      ]) {
        await tester.ensureVisible(_entry(label));
        await tester.pumpAndSettle();
        await tester.tap(_entry(label));
        await tester.pumpAndSettle();
        expect(app.path, path);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('resizing keeps the destination and the search', (tester) async {
    final app = WideApp();
    await app.pump(tester);
    await app.go(tester, '/people');
    final search = find.byKey(const ValueKey('people-search'));
    await tester.enterText(search, 'An');
    for (final size in [const Size(700, 800), const Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(app.path, '/people');
      expect(tester.widget<TextField>(search).controller!.text, 'An');
      expect(tester.takeException(), isNull);
    }
  });
}
