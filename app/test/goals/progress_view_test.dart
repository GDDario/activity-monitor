import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/views/progress_view.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late FakeLogs _logs;
late FakeCompletions _tasks;

class _DelayedGoals extends FakeGoals {
  Completer<List<Goal>>? pending;
  @override
  Future<List<Goal>> loadGoals({bool includeArchived = false}) =>
      pending?.future ?? super.loadGoals(includeArchived: includeArchived);
}

Future<void> _pump(
  WidgetTester tester, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
  VoidCallback? onCreateGoal,
  ValueChanged<GoalId>? onOpenGoal,
  Future<GoalRepository> Function()? repository,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final router = GoRouter(
    initialLocation: '/progress',
    routes: [
      GoRoute(
        path: '/progress',
        builder: (context, state) =>
            ProgressView(onCreateGoal: onCreateGoal, onOpenGoal: onOpenGoal),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith(
          (ref) => repository?.call() ?? Future.value(_goals),
        ),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => _tasks),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        locale: Locale(pt ? 'pt' : 'en'),
        supportedLocales: const [Locale('en'), Locale('pt')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

/// A weekly goal of [minutes] over its own task.
Goal _timed(String title, num minutes, {List<String>? tasks}) =>
    testGoal(title, tasks: tasks ?? [title], target: minutes * 60);

Finder _within(String title, String text) => find.descendant(
  of: find.byKey(ValueKey('goal-$title')),
  matching: find.text(text),
);

void main() {
  test('goal breaks use folga in Portuguese', () {
    const pt = ProgressStrings(true, DefaultMaterialLocalizations());
    expect(pt.breaks, 'Folgas');
    expect(pt.addBreak, 'Adicionar folga');
    expect(pt.removeBreak, 'Remover folga');
    expect(pt.noBreaks, 'Nenhuma folga.');
    expect(pt.manualBreak, 'Folga');
    expect(pt.result(GoalResult.onBreak), 'Folga');
  });

  test('goal summaries use task and measure plurals in both languages', () {
    const en = ProgressStrings(false, DefaultMaterialLocalizations());
    const pt = ProgressStrings(true, DefaultMaterialLocalizations());
    expect(
      en.goalSummary(GoalMeasureKind.metric, 'pages', '1', GoalCadence.week, 1),
      '1 page a week, from 1 task',
    );
    expect(
      pt.goalSummary(
        GoalMeasureKind.metric,
        'pages',
        '200',
        GoalCadence.week,
        2,
      ),
      '200 páginas por semana, de 2 tarefas',
    );
    expect(
      en.goalSummary(GoalMeasureKind.sessions, null, '2', GoalCadence.month, 2),
      '2 sessions a month, from 2 tasks',
    );
    expect(
      pt.goalSummary(
        GoalMeasureKind.activeDays,
        null,
        '1',
        GoalCadence.week,
        1,
      ),
      '1 dia ativo por semana, de 1 tarefa',
    );
  });
  test('goal units are translated only for supplied units', () {
    const pt = ProgressStrings(true, DefaultMaterialLocalizations());
    const en = ProgressStrings(false, DefaultMaterialLocalizations());
    expect(pt.amount(GoalMeasureKind.metric, 'pages', 2, 4), '2 de 4 páginas');
    expect(pt.amount(GoalMeasureKind.metric, 'seconds', 2, null), '2 segundos');
    expect(pt.amount(GoalMeasureKind.metric, 'book', 2, null), '2 book');
    expect(pt.amount(GoalMeasureKind.metric, '', 2, null), '2');
    expect(pt.total(GoalMeasureKind.metric, 'pages'), 'Total · páginas');
    expect(en.amount(GoalMeasureKind.metric, 'pages', 2, 4), '2 of 4 pages');
  });

  test('units that read the same can be told apart', () {
    const pt = ProgressStrings(true, DefaultMaterialLocalizations());
    expect(pt.unitNames(['', 'pages', 'páginas']), {
      '': 'Sem unidade',
      'pages': 'páginas (pages)',
      'páginas': 'páginas',
    });
    expect(pt.unitNames(['pages', 'km']), {'pages': 'páginas', 'km': 'km'});

    const other = 'Os valores usam outra unidade:';
    expect(pt.unitMismatch(['pages'], 'km'), '$other páginas.');
    expect(
      pt.unitMismatch(['páginas'], 'pages'),
      '$other páginas (a meta usa pages).',
    );
    expect(pt.unitMismatch(['pages'], 'páginas'), '$other páginas (pages).');
  });
  test('a custom unit named like the blank unit stays distinct', () {
    for (final (pt, label, prefix) in [
      (true, 'Sem unidade', 'Os valores usam outra unidade:'),
      (false, 'No unit', 'Its values use another unit:'),
    ]) {
      final strings = ProgressStrings(pt, const DefaultMaterialLocalizations());
      expect(strings.unitNames(['', label]), {'': label, label: '“$label”'});
      expect(strings.unitMismatch([label], ''), '$prefix “$label”.');
      expect(strings.unitMismatch([''], label), '$prefix $label.');
    }
  });
  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs();
    _tasks = FakeCompletions();
  });

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        for (final measure in [
          const GoalMeasure(GoalMeasureKind.completionRate),
          const GoalMeasure(
            GoalMeasureKind.level,
            unit: 'kg',
            reading: GoalReading.best,
          ),
          const GoalMeasure(GoalMeasureKind.finishedTasks),
          const GoalMeasure(
            GoalMeasureKind.sessions,
            direction: GoalDirection.atMost,
          ),
        ]) {
          testWidgets('${measure.kind.name} fits $width pt=$pt dark=$dark', (
            tester,
          ) async {
            _goals.goals.add(
              Goal(
                id: GoalId('rate'),
                title: 'Rate',
                measure: measure,
                cadence: GoalCadence.week,
                startDate: LocalDate(2027, 1, 17),
                tasks: [
                  GoalTaskLink(
                    TaskId('study'),
                    metricId: measure.kind == GoalMeasureKind.level
                        ? 'weight'
                        : null,
                  ),
                ],
                targets: [GoalTarget(LocalDate(2027, 1, 17), 50)],
              ),
            );
            await _pump(
              tester,
              pt: pt,
              dark: dark,
              size: Size(width, 900),
              scale: width == 320 ? 2 : 1,
            );
            if (measure.kind == GoalMeasureKind.completionRate) {
              expect(
                find.text(
                  pt
                      ? 'Nada planejado neste período.'
                      : 'Nothing planned in this period.',
                ),
                findsWidgets,
              );
            } else if (measure.kind == GoalMeasureKind.level) {
              expect(
                find.text(
                  pt
                      ? 'Nenhuma leitura neste período.'
                      : 'No reading in this period.',
                ),
                findsWidgets,
              );
            } else if (measure.kind == GoalMeasureKind.finishedTasks) {
              // Nothing was finished, which is a count like any other.
              expect(
                find.text(
                  pt ? '0 de 50 tarefas finalizadas' : '0 of 50 finished tasks',
                ),
                findsWidgets,
              );
            } else if (measure.kind != GoalMeasureKind.sessions) {
              expect(
                find.text(pt ? 'Sem leitura' : 'No reading'),
                findsWidgets,
              );
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets('rate with counts fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          _goals.goals.add(
            testGoal(
              'rate',
              kind: GoalMeasureKind.completionRate,
              start: LocalDate(2027, 1, 17),
              target: 80,
            ),
          );
          addRateOccurrences(_tasks);
          await _pump(
            tester,
            pt: pt,
            dark: dark,
            size: Size(width, 900),
            scale: width == 320 ? 2 : 1,
          );
          expect(
            find.text(
              pt ? '3 de 4 planejadas, alvo 80%' : '3 of 4 planned, target 80%',
            ),
            findsWidgets,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  group('states', () {
    testWidgets('shows progress while goals load', (tester) async {
      final pending = Completer<GoalRepository>();
      await _pump(tester, repository: () => pending.future, settle: false);
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(LoadingCard), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      pending.complete(_goals);
      await tester.pumpAndSettle();
      expect(find.byType(LoadingCard), findsNothing);
    });

    testWidgets('refresh retains goals while showing a quiet thread', (
      tester,
    ) async {
      final goals = _DelayedGoals()..goals.add(_timed('English', 150));
      _goals = goals;
      await _pump(tester);
      expect(find.text('English'), findsWidgets);
      goals.pending = Completer<List<Goal>>();
      goals.changed.add(GoalId('English'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('English'), findsWidgets);
      expect(find.byType(QuietThread), findsOneWidget);
      goals.pending!.complete(goals.goals);
      await tester.pumpAndSettle();
    });

    for (final pt in [false, true]) {
      testWidgets('invites a first goal Portuguese=$pt', (tester) async {
        var created = 0;
        await _pump(tester, pt: pt, onCreateGoal: () => created++);

        expect(
          find.text(pt ? 'Crie sua primeira meta' : 'Set your first goal'),
          findsOneWidget,
        );
        expect(
          find.textContaining(pt ? 'arquivadas' : 'archived'),
          findsNothing,
        );
        await tester.tap(find.text(pt ? 'Nova meta' : 'New goal'));
        expect(created, 1);
      });

      testWidgets('reports unavailable storage and retries Portuguese=$pt', (
        tester,
      ) async {
        _goals.failure = const GoalFailure('storageUnavailable');
        await _pump(tester, pt: pt);

        final message = find.text(
          pt
              ? 'As metas não estão disponíveis agora.'
              : 'Goals are unavailable right now.',
        );
        expect(message, findsOneWidget);
        expect(
          find.text(pt ? 'Crie sua primeira meta' : 'Set your first goal'),
          findsNothing,
        );

        _goals.failure = null;
        _goals.goals.add(_timed('English', 150));
        await tester.tap(find.text(pt ? 'Tentar novamente' : 'Try again'));
        await tester.pumpAndSettle();

        expect(message, findsNothing);
        expect(find.text('English'), findsOneWidget);
      });
    }

    testWidgets('retries when storage cannot be opened', (tester) async {
      var attempts = 0;
      await _pump(
        tester,
        repository: () async => ++attempts == 1
            ? throw const GoalFailure('storageUnavailable')
            : _goals,
      );
      expect(find.text('Goals are unavailable right now.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Set your first goal'), findsOneWidget);
    });

    testWidgets('new goals cannot be started without an editor', (
      tester,
    ) async {
      await _pump(tester);

      final button = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('New goal'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('goals', () {
    testWidgets('shows the current result, amount, and bar with its text', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final opened = <GoalId>[];
      _goals.goals.add(_timed('English', 150));
      _logs.logs.add(
        studyLog('log', LocalDate(2027, 1, 18), taskId: 'English', hours: 1.5),
      );

      await _pump(tester, onOpenGoal: opened.add);

      expect(find.text('Weekly'), findsOneWidget);
      expect(_within('English', 'In progress'), findsOneWidget);
      expect(_within('English', '90 of 150 min'), findsOneWidget);
      expect(_within('English', '60%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        closeTo(.6, 1e-9),
      );
      expect(
        find.bySemanticsLabel(RegExp('English: 90 of 150 min, 60%')),
        findsOneWidget,
      );
      await tester.tap(find.text('English'));
      expect(opened, [GoalId('English')]);
      semantics.dispose();
    });

    testWidgets('uses calm results and shows more than 100 %', (tester) async {
      _goals.goals.addAll([
        _timed('over', 60),
        _timed('even', 60),
        testGoal('rest', state: GoalState.paused).copyWith(
          breaks: [
            GoalBreak(
              id: 'pause',
              kind: GoalBreakKind.pause,
              from: LocalDate(2027, 1, 10),
            ),
          ],
        ),
        testGoal(
          'ended',
          cadence: GoalCadence.fixed,
          end: LocalDate(2027, 1, 10),
        ),
        testGoal(
          'later',
          cadence: GoalCadence.month,
          start: LocalDate(2027, 3, 10),
        ),
      ]);
      _logs.logs.addAll([
        studyLog('a', LocalDate(2027, 1, 18), taskId: 'over', hours: 2),
        studyLog('b', LocalDate(2027, 1, 18), taskId: 'even'),
      ]);

      await _pump(tester);

      expect(_within('over', 'Exceeded'), findsOneWidget);
      expect(_within('over', '200%'), findsOneWidget);
      expect(_within('even', 'Met'), findsOneWidget);
      expect(_within('rest', 'Paused'), findsOneWidget);
      expect(_within('rest', 'Break'), findsOneWidget);
      expect(_within('ended', 'Needs attention'), findsOneWidget);
      expect(_within('later', 'Starts Mar 10, 2027'), findsOneWidget);
      expect(
        find.textContaining(RegExp('fail', caseSensitive: false)),
        findsNothing,
      );
      for (final header in ['Weekly', 'Monthly', 'Fixed dates']) {
        expect(find.text(header), findsOneWidget);
      }
    });

    testWidgets('a period without a target has no percentage or bar', (
      tester,
    ) async {
      _goals.goals.add(
        _timed(
          'English',
          150,
        ).copyWith(targets: [GoalTarget(LocalDate(2027, 2, 7), 3600)]),
      );
      _logs.logs.add(
        studyLog('log', LocalDate(2027, 1, 18), taskId: 'English'),
      );

      await _pump(tester);

      expect(_within('English', '60 min'), findsOneWidget);
      expect(_within('English', 'No target for this period'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('60 min'), findsNWidgets(2));
    });

    for (final pt in [false, true]) {
      testWidgets('names what each measure counts Portuguese=$pt', (
        tester,
      ) async {
        _goals.goals.addAll([
          testGoal('sessions', kind: GoalMeasureKind.sessions, target: 3),
          testGoal('days', kind: GoalMeasureKind.activeDays, target: 1),
          testGoal('done', kind: GoalMeasureKind.occurrences, target: 4),
          testGoal(
            'pages',
            kind: GoalMeasureKind.metric,
            metric: 'duration',
            target: 5000.5,
          ),
        ]);
        _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18)));
        _tasks.completed.add((
          taskId: TaskId('study'),
          effectiveDate: LocalDate(2027, 1, 18),
        ));

        await _pump(tester, pt: pt);

        expect(
          _within('sessions', pt ? '1 de 3 sessões' : '1 of 3 sessions'),
          findsOneWidget,
        );
        expect(
          _within('days', pt ? '1 de 1 dia ativo' : '1 of 1 active day'),
          findsOneWidget,
        );
        expect(
          _within('done', pt ? '1 de 4 ocorrências' : '1 of 4 occurrences'),
          findsOneWidget,
        );
        expect(
          _within(
            'pages',
            pt ? '3.600 de 5.000,5 páginas' : '3,600 of 5,000.5 pages',
          ),
          findsOneWidget,
        );
      });

      testWidgets('says that a goal has no linked tasks Portuguese=$pt', (
        tester,
      ) async {
        _goals.goals.addAll([testGoal('empty', tasks: []), testGoal('linked')]);
        final note = pt ? 'Nenhuma tarefa vinculada' : 'No linked tasks';

        await _pump(tester, pt: pt);

        expect(_within('empty', note), findsOneWidget);
        expect(_within('linked', note), findsNothing);
      });

      testWidgets('keeps archived goals apart Portuguese=$pt', (tester) async {
        final opened = <GoalId>[];
        _goals.goals.add(testGoal('old', state: GoalState.archived));
        await _pump(tester, pt: pt, onOpenGoal: opened.add);

        expect(
          find.text(pt ? 'Nenhuma meta atual' : 'No current goals'),
          findsOneWidget,
        );
        expect(find.text('old'), findsNothing);

        await tester.tap(
          find.text(
            pt ? 'Mostrar metas arquivadas (1)' : 'Show archived goals (1)',
          ),
        );
        await tester.pumpAndSettle();

        expect(_within('old', pt ? 'Arquivada' : 'Archived'), findsOneWidget);
        expect(_within('old', pt ? 'Semanal' : 'Weekly'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        await tester.tap(find.text('old'));
        expect(opened, [GoalId('old')]);

        await tester.tap(
          find.text(pt ? 'Ocultar metas arquivadas' : 'Hide archived goals'),
        );
        await tester.pumpAndSettle();
        expect(find.text('old'), findsNothing);
      });
    }

    testWidgets('reflects goal, log, and occurrence changes', (tester) async {
      await _pump(tester);

      _goals.goals.add(testGoal('done', kind: GoalMeasureKind.occurrences));
      _goals.changed.add(GoalId('done'));
      await tester.pumpAndSettle();
      expect(_within('done', '0 of 36,000 occurrences'), findsOneWidget);

      _tasks.completed.add((
        taskId: TaskId('study'),
        effectiveDate: LocalDate(2027, 1, 18),
      ));
      _tasks.changeOccurrences();
      await tester.pumpAndSettle();
      expect(_within('done', '1 of 36,000 occurrences'), findsOneWidget);

      _goals.goals.add(_timed('English', 150));
      _logs.logs.add(
        studyLog('log', LocalDate(2027, 1, 18), taskId: 'English'),
      );
      _logs.changed.add('English');
      await tester.pumpAndSettle();
      expect(_within('English', '60 of 150 min'), findsOneWidget);
    });
  });

  group('totals', () {
    testWidgets('distinguishes units of totals in one cadence', (tester) async {
      _goals.goals.addAll([
        for (final (id, unit) in [
          ('builtin', 'pages'),
          ('custom', 'páginas'),
          ('blank', ''),
          ('distance', 'km'),
        ])
          Goal(
            id: GoalId(id),
            title: id,
            measure: GoalMeasure(GoalMeasureKind.metric, unit: unit),
            cadence: GoalCadence.week,
            startDate: LocalDate(2027, 1, 4),
            tasks: const [],
            targets: [GoalTarget(LocalDate(2027, 1, 4), 10)],
          ),
      ]);
      await _pump(tester, pt: true);
      expect(find.text('Total · páginas (pages)'), findsOneWidget);
      expect(find.text('Total · páginas'), findsOneWidget);
      expect(find.text('Total · Valores numéricos'), findsOneWidget);
      expect(find.text('Total · km'), findsOneWidget);
    });

    testWidgets('sums the targets of seven goals with their own tasks', (
      tester,
    ) async {
      _goals.goals.addAll([
        for (final (i, minutes) in [150, 300, 120, 90, 180, 180, 60].indexed)
          _timed('goal $i', minutes),
      ]);

      await _pump(tester);

      expect(find.text('Total · Time'), findsOneWidget);
      expect(find.text('0 of 1,080 min'), findsOneWidget);
      expect(find.textContaining('overlap'), findsNothing);
    });

    for (final pt in [false, true]) {
      testWidgets('counts shared activity once and says so Portuguese=$pt', (
        tester,
      ) async {
        _goals.goals.addAll([
          _timed('English', 150, tasks: ['study']),
          _timed('Learning', 300, tasks: ['study']),
        ]);
        _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18)));

        await _pump(tester, pt: pt);

        expect(
          find.text(pt ? 'Total · Tempo' : 'Total · Time'),
          findsOneWidget,
        );
        expect(
          find.text(pt ? '60 de 450 min' : '60 of 450 min'),
          findsOneWidget,
        );
        expect(
          find.text(
            pt
                ? 'Algumas metas se sobrepõem. A atividade compartilhada conta '
                      'uma única vez.'
                : 'Some goals overlap. Shared activity counts only once.',
          ),
          findsOneWidget,
        );
      });
    }
  });

  for (final pt in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets('fits 320 with doubled text Portuguese=$pt dark=$dark', (
        tester,
      ) async {
        _goals.goals.addAll([
          testGoal('A rather long goal title that has to wrap', tasks: []),
          _timed('English', 828 * 60, tasks: ['study']),
          testGoal('Learning', state: GoalState.paused),
          testGoal('old', state: GoalState.archived),
        ]);
        _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 1000));

        await _pump(
          tester,
          pt: pt,
          dark: dark,
          size: const Size(320, 640),
          scale: 2,
          onCreateGoal: () {},
          onOpenGoal: (_) {},
        );

        final list = find.byType(Scrollable).first;
        final toggle = find.text(
          pt ? 'Mostrar metas arquivadas (1)' : 'Show archived goals (1)',
        );
        await tester.scrollUntilVisible(toggle, 150, scrollable: list);
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('old'),
          150,
          scrollable: list,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final pt in [false, true]) {
    for (final size in [const Size(1024, 768), const Size(1440, 900)]) {
      testWidgets('is readable wide at ${size.width.toInt()} px '
          'Portuguese=$pt (AC-GOL-026)', (tester) async {
        _goals.goals.addAll([
          _timed('English', 150, tasks: ['study']),
          testGoal('Learning', state: GoalState.paused),
        ]);
        _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 1));

        await _pump(
          tester,
          pt: pt,
          size: size,
          scale: 2,
          onCreateGoal: () {},
          onOpenGoal: (_) {},
        );

        expect(tester.takeException(), isNull);
        expect(find.text('English'), findsOneWidget);
        expect(find.text('Learning'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'\d+%')), findsWidgets);
      });
    }
  }
}
