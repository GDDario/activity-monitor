import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/goal_card.dart';
import 'package:app/ui/progress/widgets/goal_row.dart';
import 'package:app/ui/progress/widgets/task_goals_section.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);
final _weekStart = LocalDate(2027, 1, 17);
final _book = builtinTaskTypes().firstWhere((t) => t.id == builtinBookTypeId);
final _general = builtinTaskTypes().first;
const _page = builtinBookCurrentPageFieldId;

late FakeGoals _goals;
late FakeLogs _logs;
late FakeCompletions _tasks;

Goal _typeGoal({
  String id = 'books',
  GoalMeasureKind kind = GoalMeasureKind.metric,
  String? type,
}) {
  final metric = kind == GoalMeasureKind.metric;
  return Goal(
    id: GoalId(id),
    title: 'Reading',
    measure: GoalMeasure(kind, unit: metric ? 'pages' : null),
    cadence: GoalCadence.week,
    startDate: _weekStart,
    tasks: const [],
    sourceTypeId: type ?? _book.id,
    sourceFieldId: metric ? _page : null,
    targets: [GoalTarget(_weekStart, 200)],
  );
}

Future<GoalEditorViewModel> _editor([String? id]) async {
  var next = 0;
  final model = GoalEditorViewModel(
    _goals,
    _logs,
    goalId: id == null ? null : GoalId(id),
    newId: () => 'new-${++next}',
    clock: () => _now,
    startOfDay: utcStartOfDay,
  );
  addTearDown(model.dispose);
  await model.load();
  return model;
}

LoadGoalProgress _load() => LoadGoalProgress(
  _goals,
  _logs,
  _tasks,
  clock: () => _now,
  startOfDay: utcStartOfDay,
  calculate: calculateInline,
);

void _screen(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

List<Override> _overrides() => [
  goalCalculatorProvider.overrideWithValue(calculateInline),
  ...profileReadyOverrides(),
  taskClockProvider.overrideWithValue(() => _now),
  goalRepositoryProvider.overrideWith((ref) async => _goals),
  trackingRepositoryProvider.overrideWith((ref) async => _logs),
  taskRepositoryProvider.overrideWith((ref) async => _tasks),
];

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  _screen(tester, size, scale);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: _overrides(),
      child: MaterialApp(
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        locale: Locale(pt ? 'pt' : 'en'),
        supportedLocales: const [Locale('en'), Locale('pt')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String key, String option) async {
  await _tap(tester, find.byKey(ValueKey(key)));
  if (find.text(option).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(option),
      100,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await _tap(tester, find.text(option).last);
}

Future<void> _openEditor(
  WidgetTester tester, {
  String? id,
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  await _pump(
    tester,
    Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => openGoalEditor(
          context,
          ref,
          goalId: id == null ? null : GoalId(id),
        ),
        child: const Text('open'),
      ),
    ),
    pt: pt,
    dark: dark,
    size: size,
    scale: scale,
  );
  await _tap(tester, find.text('open'));
}

Future<void> _openDetails(
  WidgetTester tester,
  String id, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  final model = GoalDetailViewModel(_load(), GoalId(id));
  addTearDown(model.dispose);
  await _pump(
    tester,
    GoalDetailView(model: model, onOpenTask: (_) {}),
    pt: pt,
    dark: dark,
    size: size,
    scale: scale,
  );
  await model.load();
  await tester.pumpAndSettle();
}

ActivityLog _read(String task, int page) => ActivityLog(
  id: '$task-$page',
  taskId: task,
  recordedAt: DateTime.utc(2027, 1, 18, 12),
  type: _book,
  values: {_page: page, 'duration': 3600},
);

void main() {
  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs()
      ..taskTypes.addAll([_book, _general])
      ..setups.addAll({
        'novel': TrackingSetup(type: _book),
        'walk': TrackingSetup(type: _general),
      })
      ..titles.addAll({'novel': 'A novel', 'walk': 'Walking'});
    _tasks = FakeCompletions();
  });

  group('editor', () {
    test('saves a number over a type without any task', () async {
      final model = await _editor();
      model
        ..setByType(true)
        ..setSourceType(_book.id);
      model.chooseSuggestion(model.suggestions.suggestions.first);
      model.setAmount('200');

      expect(model.unit, 'pages');
      expect(await model.save(), isFalse); // No title was given.
      model.setTitle('Reading');
      expect(await model.save(), isTrue);

      final goal = _goals.saves.single.$1;
      expect(goal.sourceTypeId, _book.id);
      expect(goal.sourceFieldId, _page);
      expect(goal.measure.unit, 'pages');
      expect(goal.tasks, isEmpty);
    });

    test('asks for a type and a value', () async {
      final model = await _editor();
      model
        ..setByType(true)
        ..setTitle('Reading')
        ..setMeasure(GoalMeasureKind.metric)
        ..setAmount('200');
      expect(model.errors, {'source': 'required'});

      model.setSourceType(_general.id);
      expect(model.measureCleared, isTrue);
      expect(model.errors.keys, ['measure']);
    });

    test('time needs Duration and level is not offered', () async {
      final model = await _editor();
      model
        ..setByType(true)
        ..setSourceType(_general.id);

      expect(model.suggestions.measures, isNot(contains(GoalMeasureKind.time)));
      expect(
        model.suggestions.measures,
        isNot(contains(GoalMeasureKind.level)),
      );
    });

    test('keeps each choice and saves only the one in view', () async {
      _logs.setups['other'] = TrackingSetup(type: _book);
      final model = await _editor();
      model.toggleTask(TaskId('novel'), true);
      model.setMeasure(GoalMeasureKind.time);
      model
        ..setByType(true)
        ..setSourceType(_book.id)
        ..setHours('2')
        ..setTitle('Reading');
      expect(model.draft.links.keys, [TaskId('novel')]);

      model.setByType(false);
      expect(model.draft.links.keys, [TaskId('novel')]);
      expect(model.draft.typeId, _book.id);
      expect(await model.save(), isTrue);

      final goal = _goals.saves.single.$1;
      expect(goal.sourceTypeId, isNull);
      expect(goal.tasks.single.taskId, TaskId('novel'));
    });

    test('drops a metric when the measure changed out of view', () async {
      final model = await _editor();
      model.toggleTask(TaskId('novel'), true);
      model.setMeasure(GoalMeasureKind.metric);
      model
        ..setByType(true)
        ..setSourceType(_book.id)
        ..setMeasure(GoalMeasureKind.sessions)
        ..setByType(false)
        ..setAmount('3')
        ..setTitle('Reading');

      expect(await model.save(), isTrue);
      expect(_goals.saves.single.$1.tasks.single.metricId, isNull);
    });

    test('a saved goal keeps its source, even a missing one', () async {
      _goals.goals.add(_typeGoal(type: 'gone'));
      final model = await _editor('books');
      model
        ..setByType(false)
        ..setSourceType(_book.id)
        ..setTitle('Edited');

      expect(model.draft.byType, isTrue);
      expect(await model.save(), isTrue);
      final goal = _goals.saves.single.$1;
      expect(goal.sourceTypeId, 'gone');
      expect(goal.sourceFieldId, _page);
    });
  });

  test('goals shown follow a task that changes type', () async {
    _goals.goals.add(_typeGoal(kind: GoalMeasureKind.sessions));
    _logs.logs.add(_read('novel', 10));
    final model = ProgressViewModel(_load());
    addTearDown(model.dispose);
    await model.load();
    double actual() =>
        model.groups!.single.goals.single.progress.current!.actual!;
    expect(actual(), 1);

    _logs.setups['novel'] = TrackingSetup(type: _general);
    _tasks.changeOccurrences();
    await pumpEventQueue();

    expect(actual(), 0);
  });

  for (final pt in [false, true]) {
    testWidgets('creates a goal over every book ($pt)', (tester) async {
      await _openEditor(tester, pt: pt);
      await _tap(
        tester,
        find.text(pt ? 'Todas as tarefas de um tipo' : 'Every task of a type'),
      );
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        find.text(
          pt
              ? 'As tarefas criadas depois também contam.'
              : 'Tasks created later count too.',
        ),
        findsOneWidget,
      );
      await _choose(tester, 'source-type', pt ? 'Livro' : 'Book');
      await _tap(
        tester,
        find.widgetWithText(ListTile, pt ? 'Páginas lidas' : 'Pages read'),
      );
      expect(
        find.text(pt ? 'Páginas lidas (páginas)' : 'Pages read (pages)'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, pt ? 'Quantidade' : 'Amount'),
        '200',
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          pt
              ? '200 páginas por semana, de todas as tarefas do tipo Livro'
              : '200 pages a week, from every Book task',
        ),
        findsOneWidget,
      );
      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );
      final goal = _goals.saves.single.$1;
      expect(goal.sourceTypeId, _book.id);
      expect(
        goal.title.value,
        pt ? '200 páginas por semana' : '200 pages a week',
      );
    });

    testWidgets('a saved source is shown and fixed ($pt)', (tester) async {
      _goals.goals.add(_typeGoal());
      await _openEditor(tester, id: 'books', pt: pt);

      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('source-chosen')))
            .enabled,
        isFalse,
      );
      expect(find.text(pt ? 'Livro' : 'Book'), findsOneWidget);
      expect(
        find.text(
          pt
              ? 'A origem de uma meta salva não muda.'
              : 'The source of a saved goal stays the same.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('details name the type and what contributed ($pt)', (
      tester,
    ) async {
      _goals.goals.add(_typeGoal());
      _logs.logs.add(_read('novel', 30));
      await _openDetails(tester, 'books', pt: pt);

      expect(
        find.text(pt ? 'Todas as tarefas do tipo Livro' : 'Every Book task'),
        findsOneWidget,
      );
      expect(find.text('A novel'), findsOneWidget);
      expect(find.text('Walking'), findsNothing);
    });

    testWidgets('a missing type is said on details and lists ($pt)', (
      tester,
    ) async {
      final goal = _typeGoal(type: 'gone');
      _goals.goals.add(goal);
      final message = pt
          ? 'Este tipo de tarefa não existe mais.'
          : 'This task type no longer exists.';
      await _openDetails(tester, 'books', pt: pt);
      expect(find.text(message), findsOneWidget);

      final progress = (await _load().execute(goal.id)).progress;
      for (final Widget item in [
        GoalCard(goal: goal, progress: progress),
        GoalRow(goal: goal, progress: progress),
      ]) {
        await _pump(tester, Material(child: item), pt: pt);
        expect(find.text(message), findsOneWidget);
      }
    });

    testWidgets('task details say the type counts, with no unlink ($pt)', (
      tester,
    ) async {
      _goals.goals.add(_typeGoal());
      _logs.logs.add(_read('novel', 30));
      await _pump(
        tester,
        Scaffold(body: TaskGoalsSection(taskId: TaskId('novel'))),
        pt: pt,
      );

      expect(
        find.text(
          pt
              ? 'Conta todas as tarefas do tipo Livro'
              : 'Counts every Book task',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.link_off), findsNothing);
    });
  }

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        final size = Size(width, 900);
        final scale = width == 320 ? 2.0 : 1.0;
        testWidgets('type source editor fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          await _openEditor(
            tester,
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          await _tap(tester, find.byKey(const ValueKey('source-by-type')));
          await _choose(tester, 'source-type', pt ? 'Livro' : 'Book');
          await _tap(
            tester,
            find.widgetWithText(ListTile, pt ? 'Páginas lidas' : 'Pages read'),
          );
          expect(find.byType(GoalEditorSheet), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
        testWidgets('type goal details fit $width pt=$pt dark=$dark', (
          tester,
        ) async {
          _goals.goals.add(_typeGoal());
          _logs.logs.add(_read('novel', 30));
          await _openDetails(
            tester,
            'books',
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  for (final pt in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets('pane and task goals fit a type pt=$pt dark=$dark', (
        tester,
      ) async {
        _goals.goals.add(_typeGoal());
        _logs.logs.add(_read('novel', 30));
        await _pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: TaskGoalsSection(taskId: TaskId('novel')),
            ),
          ),
          pt: pt,
          dark: dark,
          size: const Size(320, 900),
          scale: 2,
        );
        expect(tester.takeException(), isNull);

        final model = GoalDetailViewModel(_load(), GoalId('books'));
        addTearDown(model.dispose);
        await model.load();
        await _pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: GoalDetailContent(model: model, pane: true),
              ),
            ),
          ),
          pt: pt,
          dark: dark,
          size: const Size(1280, 900),
        );
        expect(find.text('A novel'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
