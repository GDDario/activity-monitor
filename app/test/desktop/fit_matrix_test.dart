import 'package:material_ui/material_ui.dart' hide DayPeriod;
import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/widgets/desktop_header.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/tracking/widgets/task_type_select.dart';

import '../helpers/fake_goal_sources.dart';
import 'calendar_app.dart';
import 'first_run_app.dart';
import 'fit_helpers.dart';
import 'focus_app.dart';
import 'fonts.dart';
import 'people_directory.dart';
import 'today_app.dart';
import 'tracking_pages_fake.dart';
import 'wide_app.dart';

/// Where people run this layout, tried at the size with the least room.
const _platforms = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.linux,
});

const _long =
    'A very long title that must wrap instead of pushing the other facts of '
    'its row out of the window';

Finder _inHeader(String label) => find.descendant(
  of: find.byType(DesktopHeader),
  matching: buttonLabelled(label),
);

Finder _entry(String label) => find.descendant(
  of: find.byType(DesktopSidebar),
  matching: find.text(label),
);

/// The header leaves room for the content under it.
void _expectShortHeader(WidgetTester tester, FitConfig c) => expect(
  tester.getSize(find.byType(DesktopHeader)).height,
  lessThan(c.size.height - 100),
);

TodayApp _today() {
  final book = builtinTaskTypes().singleWhere((t) => t.icon == 'book');
  final app = TodayApp()
    ..weeklyGoal = true
    ..add(
      _long,
      minute: 630,
      priority: TaskPriority.high,
      subtasks: ['A subtask with a long title that also has to wrap'],
      participants: [
        const TaskParticipant('a', 'Alexandrina Montgomery'),
        const TaskParticipant('b', 'Bartholomew Fitzgerald'),
      ],
    )
    ..add('Water the plants', period: DayPeriod.morning);
  app.details[_long] = TrackingDetail(
    id: _long,
    title: _long,
    revision: 0,
    setup: TrackingSetup(
      type: book,
      values: {'totalPages': 320, 'startingPage': 1},
      mainMetric: 'currentPage',
    ),
    logs: [
      ActivityLog(
        id: 'log',
        taskId: _long,
        recordedAt: DateTime(2026, 11, 16, 9),
        type: book,
        values: {'currentPage': 62, 'duration': 2700},
      ),
    ],
  );
  return app;
}

Future<void> _openToday(WidgetTester tester, TodayApp app, FitConfig c) =>
    app.pump(tester, size: c.size, pt: c.pt, dark: c.dark, scale: c.scale);

Future<WideApp> _openWide(
  WidgetTester tester,
  FitConfig c,
  String path, {
  WideApp? app,
}) async {
  app ??= WideApp();
  // The session card takes room in the sidebar.
  app.focusing = true;
  await app.pump(tester, size: c.size, pt: c.pt, dark: c.dark, scale: c.scale);
  await app.go(tester, path);
  _expectShortHeader(tester, c);
  return app;
}

WideApp _tracked() =>
    WideApp()
      ..tracking = (TrackingPagesFake()
        ..addFinished('a', _long, days: [9, 14]));

final _screens = <String, Future<void> Function(WidgetTester, FitConfig)>{
  'Today and the sidebar': (tester, c) async {
    final app = _today();
    await _openToday(tester, app, c);
    _expectShortHeader(tester, c);
    await reach(tester, [
      _inHeader(inLanguage(c, 'New task', 'Nova tarefa')),
      find.text('Water the plants'),
    ]);
    await reach(tester, [
      for (final (en, pt) in const [
        ('Today', 'Hoje'),
        ('Calendar', 'Calendário'),
        ('Progress', 'Progresso'),
        ('People', 'Pessoas'),
        ('Task types', 'Tipos de tarefa'),
        ('Finished tasks', 'Tarefas finalizadas'),
        ('Profile', 'Perfil'),
      ])
        _entry(inLanguage(c, en, pt)),
    ]);
    await app.close(tester);
  },
  'Calendar month and week': (tester, c) async {
    final app = CalendarApp()
      ..participants.add(const CalendarParticipant('a', 'Ana'))
      ..busyDay();
    await app.pump(
      tester,
      size: c.size,
      pt: c.pt,
      dark: c.dark,
      scale: c.scale,
    );
    final create = _inHeader(inLanguage(c, 'New task', 'Nova tarefa'));
    await reach(tester, [create]);
    final week = inLanguage(c, 'Week', 'Semana');
    await tapVisible(
      tester,
      find.byTooltip(week).evaluate().isEmpty
          ? find.text(week)
          : find.byTooltip(week),
    );
    await reach(tester, [create]);
    await app.close(tester);
  },
  'People': (tester, c) async {
    await _openWide(
      tester,
      c,
      '/people',
      app: WideApp()..directory = PeopleDirectory(),
    );
    await reach(tester, [
      _inHeader(inLanguage(c, 'New Person', 'Nova pessoa')),
      find.byKey(const ValueKey('person-row-c')),
    ]);
    // What has no column of its own is still said under the name.
    for (final fact in ['Cook dinner', inLanguage(c, 'Household', 'Casa')]) {
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('person-row-a')),
          matching: find.textContaining(fact),
        ),
        findsOneWidget,
      );
    }
  },
  'Progress': (tester, c) async {
    final app = WideApp();
    app.goals.goals.add(testGoal(_long));
    await _openWide(tester, c, '/progress', app: app);
    await reach(tester, [
      _inHeader(inLanguage(c, 'New goal', 'Nova meta')),
      find.byKey(const ValueKey('goal-$_long')),
    ]);
  },
  'Task types with a custom type': (tester, c) async {
    await _openWide(tester, c, '/task-types', app: _tracked());
    await tapVisible(tester, find.text('Watercolor').first);
    await reach(tester, [
      _inHeader(inLanguage(c, 'Create type', 'Criar tipo')),
      buttonLabelled(inLanguage(c, 'Save', 'Salvar')),
    ]);
  },
  'Finished tasks': (tester, c) async {
    await _openWide(tester, c, '/finished-tasks', app: _tracked());
    // Without room for the pane, the row is the way to the task.
    final reopen = buttonLabelled(
      inLanguage(c, 'Reopen task', 'Reabrir tarefa'),
    );
    await reach(tester, [
      reopen.evaluate().isEmpty
          ? find.byKey(const ValueKey('finished-row-a'))
          : reopen,
    ]);
  },
  'Task details': (tester, c) async {
    final app = _today();
    await _openToday(tester, app, c);
    await tapVisible(tester, find.text(_long).first);
    final open = find.text(
      inLanguage(c, 'Open progress and history', 'Abrir progresso e histórico'),
    );
    // Without room for Today's pane, selecting already opens the details.
    if (open.evaluate().isNotEmpty) await tapVisible(tester, open);
    _expectShortHeader(tester, c);
    await reach(tester, [
      _inHeader(inLanguage(c, 'Record progress', 'Registrar progresso')),
      buttonLabelled(inLanguage(c, 'Finish task', 'Finalizar tarefa')),
    ]);
    await app.close(tester);
  },
  'Profile': (tester, c) async {
    await _openWide(tester, c, '/profile');
    await reach(tester, [find.text('Português (Brasil)')]);
  },
  'First run': (tester, c) async {
    tester.platformDispatcher.textScaleFactorTestValue = c.scale;
    await pumpFirstRun(
      tester,
      size: c.size,
      scale: c.scale,
      pt: c.pt,
      dark: c.dark,
    );
    await reach(tester, [
      find.text('Activity Monitor'),
      find.text(
        inLanguage(c, 'Welcome to your rhythm', 'Boas-vindas ao seu ritmo'),
      ),
      find.byKey(const ValueKey('profile-name')),
      find.byType(FilledButton),
    ]);
  },
  'Focus': (tester, c) async {
    await FocusApp().open(
      tester,
      size: c.size,
      pt: c.pt,
      dark: c.dark,
      scale: c.scale,
    );
    await reach(tester, [
      find.byType(CheckboxListTile),
      find.byType(FilledButton).first,
    ]);
  },
  'Task editor': (tester, c) async {
    final app = _today();
    await _openToday(tester, app, c);
    await tapVisible(
      tester,
      _inHeader(inLanguage(c, 'New task', 'Nova tarefa')),
    );
    // The type with the most short fields.
    await tapVisible(tester, find.byType(TaskTypeSelect));
    await tapVisible(tester, find.text(inLanguage(c, 'Read', 'Leitura')));
    await tapVisible(tester, find.text(inLanguage(c, 'Book', 'Livro')));
    await reach(tester, [
      find.byKey(const ValueKey('priority-high')),
      buttonLabelled(inLanguage(c, 'Create task', 'Criar tarefa')),
    ]);
    await app.close(tester);
  },
  'Goal editor': (tester, c) async {
    final app = _today();
    await _openToday(tester, app, c);
    await tapVisible(tester, _entry(inLanguage(c, 'Progress', 'Progresso')));
    await tapVisible(tester, _inHeader(inLanguage(c, 'New goal', 'Nova meta')));
    await reach(tester, [
      find.byKey(const ValueKey('cadence')),
      buttonLabelled(inLanguage(c, 'Save', 'Salvar')),
    ]);
    await app.close(tester);
  },
};

void main() {
  setUpAll(loadAppFonts);

  for (final MapEntry(key: name, value: check) in _screens.entries) {
    for (final size in wideSizes) {
      for (final look in fitLooks) {
        final config = (
          size: size,
          pt: look.pt,
          dark: look.dark,
          scale: look.scale,
        );
        testWidgets(
          fitName(name, config),
          (tester) async {
            await check(tester, config);
          },
          variant: size == wideSizes.first
              ? _platforms
              : const DefaultTestVariant(),
        );
      }
    }
  }
}
