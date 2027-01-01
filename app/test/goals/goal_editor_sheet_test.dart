import 'package:app/domain/models/task.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late FakeLogs _logs;

TrackingSetup _pagesIn(String unit) => TrackingSetup(
  type: TaskType(
    id: 'custom-$unit',
    name: 'Reading',
    icon: 'book',
    fields: [
      TrackingField(
        id: 'pages-$unit',
        label: 'Pages',
        kind: FieldKind.number,
        scope: FieldScope.log,
        unit: unit,
      ),
    ],
  ),
);

List<Override> _overrides() => [
  taskEditorFactoryProvider.overrideWithValue(
    (request) async => TaskEditorViewModel(
      draft: TaskDraft.newTask(
        date: request.date,
        newId: () => 'newTask',
      ).copyWith(tracking: TrackingSetup(type: studyType())),
      newId: () => 'sub',
      validate: validateTaskDraft,
      save: (_) async => throw StateError('must not persist before goal save'),
    ),
  ),
  goalCalculatorProvider.overrideWithValue(calculateInline),
  ...profileReadyOverrides(),
  taskClockProvider.overrideWithValue(() => _now),
  goalRepositoryProvider.overrideWith((ref) async => _goals),
  trackingRepositoryProvider.overrideWith((ref) async => _logs),
  taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
];

void _screen(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Opens the editor as another screen, such as goal details, would.
Future<void> _open(
  WidgetTester tester, {
  String? id,
  bool pt = false,
  bool dark = false,
  Size size = const Size(320, 640),
  double scale = 2,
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
        home: Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () => openGoalEditor(
              context,
              ref,
              goalId: id == null ? null : GoalId(id),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextField, label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String key, String option) async {
  await _tap(tester, find.byKey(ValueKey(key)));
  // A long menu only builds the entries in sight.
  if (find.text(option).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(option),
      100,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.ensureVisible(find.text(option).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Finder _task(String id) => find.byKey(ValueKey('task-$id'));

CheckboxListTile _tile(WidgetTester tester, String id) =>
    tester.widget<CheckboxListTile>(_task(id));

void _expectIn(Finder container, String text) => expect(
  find.descendant(of: container, matching: find.text(text)),
  findsOneWidget,
);

void main() {
  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets('task suggestions fit $width pt=$pt dark=$dark', (
          tester,
        ) async {
          _logs.setups['book'] = TrackingSetup(type: builtinTaskTypes()[1]);
          await _open(
            tester,
            pt: pt,
            dark: dark,
            size: Size(width, 900),
            scale: width == 320 ? 2 : 1,
          );
          await _tap(tester, _task('book'));
          expect(find.text(pt ? 'Páginas lidas' : 'Pages read'), findsWidgets);
          await _tap(
            tester,
            find.text(pt ? 'Páginas lidas' : 'Pages read').first,
          );
          await _enter(tester, pt ? 'Quantidade' : 'Amount', '10');
          await _tap(tester, find.text(pt ? 'Mais opções' : 'More options'));
          expect(tester.takeException(), isNull);
          // A task without pages: the measure is cleared and explained.
          await _tap(tester, _task('walk'));
          expect(
            find.textContaining(pt ? 'Em comum:' : 'In common:'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
        testWidgets('new rate editor fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          await _open(
            tester,
            pt: pt,
            dark: dark,
            size: Size(width, 900),
            scale: width == 320 ? 2 : 1,
          );
          await _choose(
            tester,
            'measure',
            pt ? 'Taxa de conclusão' : 'Completion rate',
          );
          final field = find.widgetWithText(
            TextField,
            pt ? 'Quantidade' : 'Amount',
          );
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          expect(find.text('%'), findsWidgets);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        for (final measure in [
          const GoalMeasure(GoalMeasureKind.completionRate),
          const GoalMeasure(
            GoalMeasureKind.level,
            unit: 'kg',
            reading: GoalReading.latest,
          ),
          const GoalMeasure(GoalMeasureKind.finishedTasks),
          const GoalMeasure(
            GoalMeasureKind.sessions,
            direction: GoalDirection.atMost,
          ),
        ]) {
          testWidgets(
            'saved ${measure.kind.name} editor fits $width pt=$pt dark=$dark',
            (tester) async {
              final level = measure.kind == GoalMeasureKind.level;
              _goals.goals.add(
                Goal(
                  id: GoalId('fit'),
                  title: 'Fit',
                  measure: measure,
                  cadence: GoalCadence.week,
                  startDate: LocalDate(2027, 1, 17),
                  sourceTypeId: level ? null : 'type',
                  tasks: level
                      ? [GoalTaskLink(TaskId('study'), metricId: 'weight')]
                      : [],
                  targets: [GoalTarget(LocalDate(2027, 1, 17), 1)],
                ),
              );
              await _open(
                tester,
                id: 'fit',
                pt: pt,
                dark: dark,
                size: Size(width, 900),
                scale: width == 320 ? 2 : 1,
              );
              expect(find.byType(GoalEditorSheet), findsOneWidget);
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  }
  for (final pt in [false, true]) {
    testWidgets('creates a weekly book goal from a suggestion ($pt)', (
      tester,
    ) async {
      _logs.setups['book'] = TrackingSetup(type: builtinTaskTypes()[1]);
      await _open(tester, pt: pt, scale: 1);
      await _tap(tester, _task('book'));
      await _tap(tester, find.text(pt ? 'Páginas lidas' : 'Pages read').first);
      await _enter(tester, pt ? 'Quantidade' : 'Amount', '200');
      expect(
        find.textContaining(pt ? '200 páginas por semana' : '200 pages a week'),
        findsWidgets,
      );
      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );
      final goal = _goals.saves.single.$1;
      expect(goal.measure.kind, GoalMeasureKind.metric);
      expect(goal.measure.unit, 'pages');
      expect(goal.cadence, GoalCadence.week);
      expect(goal.title.value, isNotEmpty);
      expect(goal.tasks.single.metricId, 'currentPage');
    });
    testWidgets('a stored rate opens and keeps its source ($pt)', (
      tester,
    ) async {
      _goals.goals.add(
        Goal(
          id: GoalId('rate'),
          title: 'Rate',
          measure: const GoalMeasure(GoalMeasureKind.completionRate),
          cadence: GoalCadence.week,
          startDate: LocalDate(2027, 1, 17),
          sourceTypeId: 'study',
          tasks: [],
          targets: [GoalTarget(LocalDate(2027, 1, 17), 50)],
        ),
      );
      await _open(tester, id: 'rate', pt: pt);
      expect(
        find.text(pt ? 'Taxa de conclusão' : 'Completion rate'),
        findsWidgets,
      );
      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );
      expect(_goals.saves.single.$1.sourceTypeId, 'study');
      expect(
        _goals.saves.single.$1.measure.kind,
        GoalMeasureKind.completionRate,
      );
    });
  }
  testWidgets('a suggestion can be chosen with the keyboard', (tester) async {
    final semantics = tester.ensureSemantics();
    _logs.setups['book'] = TrackingSetup(type: builtinTaskTypes()[1]);
    await _open(tester, scale: 1);
    await _tap(tester, _task('book'));
    final suggestion = find.text('Pages read').first;
    await tester.ensureVisible(suggestion);
    await tester.pumpAndSettle();
    Focus.of(tester.element(suggestion)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('unit')), findsOneWidget);
    expect(
      tester.getSemantics(suggestion).flagsCollection.isSelected.toBoolOrNull(),
      isTrue,
    );
    semantics.dispose();
  });
  testWidgets('more options opens when it contains a validation error', (
    tester,
  ) async {
    await _open(tester, scale: 1);
    await _tap(tester, _task('study'));
    await _enter(tester, 'Hours', '1');
    await _enter(tester, 'Title', 'Study');
    await _tap(tester, find.text('More options'));
    await _enter(tester, 'Description', 'x' * 10001);
    await _tap(tester, find.text('More options'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.text('Keep the description within 10,000 characters.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Description'), findsOneWidget);
  });
  for (final pt in [false, true]) {
    testWidgets('tasks that share no measure say why ($pt)', (tester) async {
      await _open(tester, pt: pt, scale: 1, size: const Size(900, 1800));
      await _tap(tester, _task('study'));
      await _tap(tester, _task('walk'));

      for (final text
          in pt
              ? [
                  'Em comum: Sessões, Dias ativos, Ocorrências concluídas, Taxa de conclusão, Tarefas finalizadas.',
                  'Não é comum a todas: Tempo registrado.',
                  'Walking: Precisa de um tipo de tarefa com Duração.',
                ]
              : [
                  'In common: Sessions, Active days, Completed occurrences, Completion rate, Finished tasks.',
                  'Not shared: Tracked time.',
                  'Walking: Needs a task type with Duration.',
                ]) {
        expect(find.text(text), findsOneWidget);
      }
      // The target waits for a measure.
      expect(
        find.widgetWithText(TextField, pt ? 'Horas' : 'Hours'),
        findsNothing,
      );
    });
  }
  for (final pt in [false, true]) {
    testWidgets('a completion rate is summed up as a share ($pt)', (
      tester,
    ) async {
      await _open(tester, pt: pt, scale: 1, size: const Size(900, 1800));
      await _tap(tester, _task('walk'));
      await _choose(
        tester,
        'measure',
        pt ? 'Taxa de conclusão' : 'Completion rate',
      );
      await _enter(tester, pt ? 'Quantidade' : 'Amount', '80');
      expect(
        find.text(
          pt
              ? '80% das ocorrências planejadas por semana, de 1 tarefa'
              : '80% of planned occurrences a week, from 1 task',
        ),
        findsOneWidget,
      );
    });

    testWidgets('numbers in different units are listed ($pt)', (tester) async {
      _logs.setups['book'] = TrackingSetup(type: builtinTaskTypes()[1]);
      _logs.setups['laps'] = _pagesIn('laps');
      await _open(tester, pt: pt, scale: 1, size: const Size(900, 1800));
      await _tap(tester, _task('book'));
      await _tap(tester, _task('laps'));
      expect(
        find.textContaining(
          pt ? 'Os valores usam: laps.' : 'Its values use: laps.',
        ),
        findsOneWidget,
      );
    });
  }
  testWidgets('a blank title is filled with the suggestion shown', (
    tester,
  ) async {
    await _open(tester, scale: 1);
    await _tap(tester, _task('study'));
    await _enter(tester, 'Hours', '2');
    expect(find.text('Left blank, the title is “2 h a week”.'), findsOneWidget);
    _goals.saveFailure = const GoalFailure('storageUnavailable');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.textContaining('Enter a title'), findsNothing);
    _goals.saveFailure = null;
    await _enter(tester, 'Hours', '3');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(_goals.saves.single.$1.title.value, '3 h a week');
  });
  testWidgets('more options announces whether it is open', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, scale: 1);
    final header = find.text('More options');
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(header).flagsCollection.isExpanded.toBoolOrNull(),
      isFalse,
    );
    expect(find.widgetWithText(TextField, 'Description'), findsNothing);
    await _tap(tester, header);
    expect(
      tester.getSemantics(header).flagsCollection.isExpanded.toBoolOrNull(),
      isTrue,
    );
    expect(find.widgetWithText(TextField, 'Description'), findsOneWidget);
    semantics.dispose();
  });
  testWidgets('tasks come before the measure and the title', (tester) async {
    await _open(tester, scale: 1, size: const Size(390, 2000));
    await _tap(tester, _task('study'));
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final order = [
      top(_task('study')),
      top(find.text('Suggestions')),
      top(find.byKey(const ValueKey('measure'))),
      top(find.byKey(const ValueKey('cadence'))),
      top(find.widgetWithText(TextField, 'Hours')),
      top(find.widgetWithText(TextField, 'Title')),
      top(find.text('More options')),
    ];
    expect(order, [...order]..sort());
  });
  testWidgets('a typed title is kept when the summary changes', (tester) async {
    await _open(tester, scale: 1);
    await _tap(tester, _task('study'));
    await _enter(tester, 'Title', 'My title');
    await _enter(tester, 'Hours', '2');
    expect(find.textContaining('2 h a week, from 1 task'), findsWidgets);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(_goals.saves.single.$1.title.value, 'My title');
  });
  for (final pt in [false, true]) {
    testWidgets('saved readings and refusal are explained ($pt)', (
      tester,
    ) async {
      _logs.setups['study'] = readingSetup();
      _logs.setups['other'] = readingSetup();
      _goals.goals.add(readingGoal());
      await _open(
        tester,
        id: 'reading',
        pt: pt,
        size: const Size(900, 1800),
        scale: 1,
      );
      await tester.ensureVisible(_task('study'));
      await tester.pumpAndSettle();
      _expectIn(
        _task('study'),
        pt
            ? 'São medições, e esta meta soma todas elas.'
            : 'These are readings, and this goal adds them up.',
      );
      await tester.ensureVisible(_task('other'));
      await tester.pumpAndSettle();
      _expectIn(
        _task('other'),
        pt
            ? 'Só tem medições, como um peso, que não se somam.'
            : 'Only has readings, such as a weight, which do not add up.',
      );
    });
  }

  testWidgets('new linked task opens inside goal creation', (tester) async {
    await _open(tester, scale: 1);
    final button = find.text('Create a task');
    expect(button, findsOneWidget);
    await _tap(tester, button);
    expect(find.text('Add to goal'), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(TaskEditorSheet),
            matching: find.byType(TextField),
          )
          .first,
      'New practice',
    );
    await _tap(tester, find.text('Add to goal'));
    expect(_tile(tester, 'newTask').value, isTrue);
    expect(_goals.saves, isEmpty);
  });
  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs()
      ..setups.addAll({
        'study': TrackingSetup(type: studyType()),
        'walk': TrackingSetup(),
      })
      ..titles.addAll({'study': 'English', 'walk': 'Walking'});
  });

  testWidgets('creates a goal from Progress', (tester) async {
    _screen(tester, const Size(400, 2000), 1);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: _overrides(),
        child: const ActivityMonitorApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Progress').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('New goal'));
    await tester.pumpAndSettle();
    await _enter(tester, 'Title', 'Weekly English');
    await _enter(tester, 'Hours', '2');
    await _enter(tester, 'Minutes', '30');
    await _tap(tester, _task('study'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(find.byType(GoalEditorSheet), findsNothing);
    expect(_goals.saves.single.$1.targets.single.target, 9000);
    expect(find.text('Weekly English'), findsOneWidget);
    // On its card and in the weekly total.
    expect(find.text('0 of 150 min'), findsNWidgets(2));
  });

  testWidgets('saves the supplied pages unit selected in Portuguese', (
    tester,
  ) async {
    _logs.setups['en'] = _pagesIn('pages');
    await _open(tester, pt: true);
    await _enter(tester, 'Título', 'Leitura');
    await _choose(tester, 'measure', 'Total de um valor numérico');
    await _choose(tester, 'unit', 'páginas');
    await _enter(tester, 'Quantidade', '10');
    await _tap(tester, _task('en'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Salvar'));
    expect(_goals.saves.single.$1.measure.unit, 'pages');
    expect(_goals.goals.single.measure.unit, 'pages');
  });

  for (final pt in [false, true]) {
    testWidgets('keeps tasks and asks for a shared measure Portuguese=$pt', (
      tester,
    ) async {
      await _open(tester, pt: pt);
      await _tap(tester, _task('study'));
      await _tap(tester, _task('walk'));
      expect(_tile(tester, 'study').value, isTrue);
      expect(_tile(tester, 'walk').value, isTrue);
      expect(
        find.text(
          pt
              ? 'Escolha uma medida que todas as tarefas selecionadas possam fornecer.'
              : 'Choose a measure that all selected tasks can provide.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('offers units without any task Portuguese=$pt', (tester) async {
      _logs.setups.clear();
      _logs.taskTypes.addAll(builtinTaskTypes());
      await _open(tester, pt: pt, dark: pt);

      await _choose(
        tester,
        'measure',
        pt ? 'Total de um valor numérico' : 'Total of a number',
      );
      await _choose(tester, 'unit', pt ? 'páginas' : 'pages');
      final target = tester.widget<TextField>(
        find.widgetWithText(TextField, pt ? 'Quantidade' : 'Amount'),
      );
      expect(target.decoration!.suffixText, pt ? 'páginas' : 'pages');

      final guidance = find.text(
        pt
            ? 'Nenhuma tarefa registra esta unidade ainda. Crie uma tarefa de um destes tipos e depois vincule-a aqui: Livro.'
            : 'No task records this unit yet. Create a task of one of these types, then link it here: Book.',
        skipOffstage: false,
      );
      expect(guidance, findsOneWidget);
      await tester.ensureVisible(guidance);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows errors and keeps the draft Portuguese=$pt', (
      tester,
    ) async {
      await _open(tester, pt: pt, dark: pt);
      await _tap(tester, find.text(pt ? 'Mais opções' : 'More options'));
      await _enter(tester, pt ? 'Descrição' : 'Description', 'Kept');

      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );

      for (final message in [
        pt
            ? 'Informe um título com até 200 caracteres.'
            : 'Enter a title of up to 200 characters.',
        pt ? 'Informe um alvo.' : 'Enter a target.',
        pt ? 'Vincule pelo menos uma tarefa.' : 'Link at least one task.',
      ]) {
        expect(find.text(message, skipOffstage: false), findsOneWidget);
      }
      expect(find.text('Kept', skipOffstage: false), findsOneWidget);
      expect(_goals.saves, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('guides a reload after a stale save Portuguese=$pt', (
      tester,
    ) async {
      _goals.goals.add(testGoal('g'));
      await _open(tester, id: 'g', pt: pt);
      await _enter(tester, pt ? 'Título' : 'Title', 'Mine');
      _goals.goals[0] = revised(_goals.goals.single, 1, title: 'Theirs');

      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );

      expect(
        find.text(
          pt
              ? 'Esta meta mudou em outro lugar. Recarregue para ver a versão atual; suas alterações não salvas serão substituídas.'
              : 'This goal changed elsewhere. Reload to see the latest version; your unsaved changes will be replaced.',
        ),
        findsOneWidget,
      );
      expect(find.text('Mine', skipOffstage: false), findsOneWidget);

      await _tap(tester, find.text(pt ? 'Recarregar' : 'Reload'));

      expect(find.text('Theirs', skipOffstage: false), findsOneWidget);
      expect(find.text('Mine', skipOffstage: false), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows target history and manages breaks Portuguese=$pt', (
      tester,
    ) async {
      _goals.goals.add(
        testGoal('g')
            .reviseTarget(7200, LocalDate(2027, 1, 12))
            .copyWith(
              state: GoalState.paused,
              breaks: [
                GoalBreak(
                  id: 'pause',
                  kind: GoalBreakKind.pause,
                  from: LocalDate(2027, 1, 18),
                ),
              ],
            ),
      );
      await _open(tester, id: 'g', pt: pt, dark: !pt);

      for (final text
          in pt
              ? [
                  'Histórico de alvos',
                  'A partir de 3 de jan. de 2027: 600 min',
                  'A partir de 10 de jan. de 2027: 120 min',
                  'Pausada desde 18 de jan. de 2027',
                ]
              : [
                  'Target history',
                  'From Jan 3, 2027: 600 min',
                  'From Jan 10, 2027: 120 min',
                  'Paused since Jan 18, 2027',
                ]) {
        expect(find.text(text, skipOffstage: false), findsOneWidget);
      }
      final add = find.text(pt ? 'Adicionar folga' : 'Add break');
      await _tap(tester, add);
      final remove = find.byTooltip(pt ? 'Remover folga' : 'Remove break');
      expect(remove, findsOneWidget);

      // Choose an earlier first day through the date picker.
      final from = find.textContaining(pt ? 'De:' : 'From:');
      await _tap(tester, from);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pop(DateTime(2027, 1, 5));
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(FilledButton, pt ? 'Salvar' : 'Save'),
      );

      final saved = _goals.saves.single.$1;
      expect(saved.breaks.last.from, LocalDate(2027, 1, 5));
      expect(saved.breaks.last.until, LocalDate(2027, 1, 20));
      expect(saved.state, GoalState.paused);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits fixed dates at 320 doubled Portuguese=$pt', (
      tester,
    ) async {
      await _open(tester, pt: pt);

      await _choose(tester, 'cadence', pt ? 'Datas definidas' : 'Fixed dates');
      await _tap(
        tester,
        find.text(pt ? 'Adicionar data final' : 'Add end date'),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pop(DateTime(2027, 3, 31));
      await tester.pumpAndSettle();
      await _choose(
        tester,
        'measure',
        pt ? 'Ocorrências concluídas' : 'Completed occurrences',
      );

      expect(find.textContaining('2027', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('keeps the end date and its clear action together at $scale, '
          'Portuguese=$pt', (tester) async {
        await _open(tester, pt: pt, scale: scale);
        await _choose(
          tester,
          'cadence',
          pt ? 'Datas definidas' : 'Fixed dates',
        );
        await _tap(
          tester,
          find.text(pt ? 'Adicionar data final' : 'Add end date'),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .pop(DateTime(2027, 3, 31));
        await tester.pumpAndSettle();

        final clear = find.byTooltip(
          pt ? 'Remover data final' : 'Remove end date',
        );
        await tester.ensureVisible(clear);
        await tester.pumpAndSettle();
        final date = tester.getRect(
          find.ancestor(
            of: find.textContaining('2027').last,
            matching: find.byWidgetPredicate((w) => w is TextButton),
          ),
        );
        final button = tester.getRect(clear);
        expect(button.left, greaterThanOrEqualTo(date.right));
        expect(button.center.dy, closeTo(date.center.dy, 1));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in [const Size(400, 900), const Size(1280, 900)]) {
    testWidgets('cancelling either new form stores nothing at ${size.width}', (
      tester,
    ) async {
      await _open(tester, size: size, scale: 1);
      await _enter(tester, 'Title', 'Draft goal');
      final title = find
          .descendant(
            of: find.byType(TaskEditorSheet),
            matching: find.byType(TextField),
          )
          .first;

      await _tap(tester, find.text('Create a task'));
      await tester.enterText(title, 'Cancelled');
      await _tap(
        tester,
        find.descendant(
          of: find.byType(TaskEditorSheet),
          matching: find.byIcon(Icons.close),
        ),
      );
      await _tap(tester, find.text('Discard changes'));
      expect(find.byType(TaskEditorSheet), findsNothing);
      expect(_task('newTask'), findsNothing);

      await _tap(tester, find.text('Create a task'));
      await tester.enterText(title, 'Staged');
      await _tap(tester, find.text('Add to goal'));
      expect(_tile(tester, 'newTask').value, isTrue);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(GoalEditorSheet),
          matching: find.byIcon(Icons.close),
        ),
      );
      await _tap(tester, find.text('Discard'));

      expect(find.byType(GoalEditorSheet), findsNothing);
      expect(_goals.saves, isEmpty);
      expect(_goals.goals, isEmpty);
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('shows the whole chosen option at scale $scale', (
      tester,
    ) async {
      await _open(tester, scale: scale);

      for (final (key, option) in [
        ('measure', 'Tracked time'),
        ('cadence', 'Weekly'),
      ]) {
        final select = find.byKey(ValueKey(key));
        await tester.ensureVisible(select);
        await tester.pumpAndSettle();
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: select, matching: find.text(option)).first,
        );
        expect(
          text.size.height,
          greaterThanOrEqualTo(text.getMinIntrinsicHeight(text.size.width)),
          reason: '$option is clipped',
        );
      }
    });
  }

  testWidgets('keeps entries when saving fails and retries', (tester) async {
    await _open(tester, size: const Size(900, 1400), scale: 1);
    await _enter(tester, 'Title', 'English');
    await _enter(tester, 'Hours', '1');
    await _tap(tester, _task('study'));
    _goals.saveFailure = const GoalFailure('storageUnavailable');
    final save = find.widgetWithText(FilledButton, 'Save');

    await _tap(tester, save);

    expect(
      find.text('Could not save. Your entries are kept; try again.'),
      findsOneWidget,
    );
    _goals.saveFailure = null;
    await _tap(tester, save);
    expect(find.byType(GoalEditorSheet), findsNothing);
    expect(_goals.goals.single.title.value, 'English');
  });

  testWidgets('asks before discarding changes', (tester) async {
    await _open(tester);
    await _enter(tester, 'Title', 'Draft');

    await _tap(tester, find.byIcon(Icons.close));
    await _tap(tester, find.text('Keep editing'));
    expect(find.byType(GoalEditorSheet), findsOneWidget);

    await _tap(tester, find.byIcon(Icons.close));
    await _tap(tester, find.text('Discard'));
    expect(find.byType(GoalEditorSheet), findsNothing);
    expect(_goals.saves, isEmpty);
  });

  testWidgets('shows an archived goal as read-only', (tester) async {
    _goals.goals.add(testGoal('g', state: GoalState.archived));

    await _open(tester, id: 'g');

    expect(find.text('Archived goals are read-only.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
  });

  testWidgets('retries a goal that cannot be loaded', (tester) async {
    _goals.goals.add(testGoal('g'));
    _logs.failure = const TrackingFailure('storageUnavailable');
    await _open(tester, id: 'g');
    expect(find.text('Goals are unavailable right now.'), findsOneWidget);

    _logs.failure = null;
    await _tap(tester, find.text('Try again'));

    expect(find.widgetWithText(TextField, 'Title'), findsOneWidget);
  });
}
