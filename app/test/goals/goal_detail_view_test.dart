import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/ui/progress/views/progress_view.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late FakeLogs _logs;
late FakeCompletions _tasks;
late GoalDetailViewModel _model;
final _opened = <TaskId>[];
var _edited = 0;
var _closed = false;

Future<void> _pump(
  WidgetTester tester,
  String id, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  _model = GoalDetailViewModel(
    LoadGoalProgress(
      _goals,
      _logs,
      _tasks,
      clock: () => _now,
      calculate: calculateInline,
    ),
    GoalId(id),
  );
  addTearDown(_model.dispose);
  _closed = false;
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
      locale: Locale(pt ? 'pt' : 'en'),
      supportedLocales: const [Locale('en'), Locale('pt')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Navigator(
        onDidRemovePage: (_) => _closed = true,
        pages: [
          const MaterialPage<void>(child: SizedBox()),
          MaterialPage<void>(
            child: GoalDetailView(
              model: _model,
              onEdit: () => _edited++,
              onOpenTask: _opened.add,
            ),
          ),
        ],
      ),
    ),
  );
  await _model.load();
  await tester.pumpAndSettle();
}

Goal _weekly({
  String id = 'english',
  List<GoalTarget>? targets,
  List<GoalBreak> breaks = const [],
  List<String> tasks = const ['study'],
  double target = 9000,
  GoalState state = GoalState.active,
  LocalDate? archivedOn,
}) => Goal(
  id: GoalId(id),
  title: 'English',
  measure: const GoalMeasure(GoalMeasureKind.time),
  cadence: GoalCadence.week,
  startDate: LocalDate(2027, 1, 4),
  state: state,
  archivedOn: archivedOn,
  tasks: [for (final t in tasks) GoalTaskLink(TaskId(t))],
  targets: targets ?? [GoalTarget(LocalDate(2027, 1, 4), target)],
  breaks: breaks,
);

void main() {
  for (final pt in [false, true]) {
    testWidgets('details explain saved reading totals ($pt)', (tester) async {
      _logs.setups['study'] = readingSetup();
      _goals.goals.add(readingGoal());
      await _pump(tester, 'reading', pt: pt);
      expect(
        find.text(
          pt
              ? 'São medições, e esta meta soma todas elas.'
              : 'These are readings, and this goal adds them up.',
        ),
        findsOneWidget,
      );
    });
  }

  group('from the goals list', () {
    testWidgets('a goal opens its details', (tester) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _goals = FakeGoals()..goals.add(_weekly());
      _logs = FakeLogs()
        ..titles['study'] = 'Study'
        ..setups['study'] = TrackingSetup(type: studyType());
      _tasks = FakeCompletions();
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            goalCalculatorProvider.overrideWithValue(calculateInline),
            ...profileReadyOverrides(),
            taskClockProvider.overrideWithValue(() => _now),
            goalRepositoryProvider.overrideWith((ref) async => _goals),
            trackingRepositoryProvider.overrideWith((ref) async => _logs),
            taskRepositoryProvider.overrideWith((ref) async => _tasks),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (context, state) => Consumer(
                    builder: (context, ref, _) => ProgressView(
                      onOpenGoal: (id) => openGoalDetails(context, ref, id),
                    ),
                  ),
                ),
              ],
            ),
            theme: ActivityTheme.light(),
            supportedLocales: const [Locale('en'), Locale('pt')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('goal-english')));
      await tester.pumpAndSettle();

      expect(find.text('Current period'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);
    });
  });

  setUp(() {
    _goals = FakeGoals();
    _logs = FakeLogs();
    _tasks = FakeCompletions();
    _logs.setups['study'] = TrackingSetup(type: studyType());
    _logs.titles['study'] = 'Study';
    _opened.clear();
    _edited = 0;
  });

  group('current period', () {
    for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
      for (final pt in [false, true]) {
        for (final dark in [false, true]) {
          testWidgets('missing reading details fit $width pt=$pt dark=$dark', (
            tester,
          ) async {
            _goals.goals.add(
              Goal(
                id: GoalId('fit-rate'),
                title: 'Rate',
                measure: const GoalMeasure(GoalMeasureKind.completionRate),
                cadence: GoalCadence.week,
                startDate: LocalDate(2027, 1, 17),
                tasks: [GoalTaskLink(TaskId('study'))],
                targets: [GoalTarget(LocalDate(2027, 1, 17), 50)],
              ),
            );
            await _pump(
              tester,
              'fit-rate',
              pt: pt,
              dark: dark,
              size: Size(width, 900),
              scale: width == 320 ? 2 : 1,
            );
            expect(
              find.text(
                pt
                    ? 'Nada planejado neste período.'
                    : 'Nothing planned in this period.',
              ),
              findsWidgets,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
    for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
      for (final pt in [false, true]) {
        for (final dark in [false, true]) {
          testWidgets('rate details with counts fit $width pt=$pt dark=$dark', (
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
              'rate',
              pt: pt,
              dark: dark,
              size: Size(width, 900),
              scale: width == 320 ? 2 : 1,
            );
            expect(
              find.text(
                pt
                    ? '3 de 4 planejadas, alvo 80%'
                    : '3 of 4 planned, target 80%',
              ),
              findsWidgets,
            );
            expect(
              find.textContaining(pt ? 'por dia' : 'per day'),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
    for (final pt in [false, true]) {
      testWidgets('rate history shows counts and its closed result ($pt)', (
        tester,
      ) async {
        final start = LocalDate(2027, 1, 10);
        _goals.goals.add(
          testGoal(
            'rate',
            kind: GoalMeasureKind.completionRate,
            start: start,
            target: 80,
          ),
        );
        for (var i = 0; i < 5; i++) {
          final id = OccurrenceId('history-$i');
          final date = start.addDays(i);
          _tasks.occurrences[id] = TaskOccurrence(
            id: id,
            taskId: TaskId('study'),
            scheduledDate: date,
            effectiveDate: date,
            completed: i < 3,
          );
        }
        await _pump(tester, 'rate', pt: pt);
        expect(
          find.textContaining(
            pt ? '3 de 5 planejadas, alvo 80%' : '3 of 5 planned, target 80%',
          ),
          findsWidgets,
        );
        expect(
          find.text(pt ? 'Pede atenção' : 'Needs attention'),
          findsWidgets,
        );
      });
      testWidgets('a limit has no remaining or pace wording ($pt)', (
        tester,
      ) async {
        _goals.goals.add(
          Goal(
            id: GoalId('limit'),
            title: 'Limit',
            measure: const GoalMeasure(
              GoalMeasureKind.sessions,
              direction: GoalDirection.atMost,
            ),
            cadence: GoalCadence.week,
            startDate: LocalDate(2027, 1, 4),
            tasks: [GoalTaskLink(TaskId('study'))],
            targets: [GoalTarget(LocalDate(2027, 1, 4), 2)],
          ),
        );
        await _pump(tester, 'limit', pt: pt);
        expect(
          find.textContaining(pt ? 'Restante:' : 'Remaining:'),
          findsNothing,
        );
        expect(
          find.textContaining(pt ? 'Para alcançar:' : 'To reach it:'),
          findsNothing,
        );
      });
      testWidgets(
        'a missing reading is named without claiming a missing target ($pt)',
        (tester) async {
          _goals.goals.add(
            Goal(
              id: GoalId('rate'),
              title: 'Rate',
              measure: const GoalMeasure(GoalMeasureKind.completionRate),
              cadence: GoalCadence.week,
              startDate: LocalDate(2027, 1, 4),
              tasks: [GoalTaskLink(TaskId('study'))],
              targets: [GoalTarget(LocalDate(2027, 1, 4), 50)],
            ),
          );
          await _pump(tester, 'rate', pt: pt);
          expect(
            find.text(
              pt
                  ? 'Nada planejado neste período.'
                  : 'Nothing planned in this period.',
            ),
            findsWidgets,
          );
          expect(
            find.text(
              pt ? 'Sem alvo neste período' : 'No target for this period',
            ),
            findsNothing,
          );
        },
      );
    }
    for (final pt in [false, true]) {
      testWidgets('shows amount, remaining, percent, pace Portuguese=$pt', (
        tester,
      ) async {
        _goals.goals.add(_weekly());
        _logs.logs.addAll([
          studyLog('a', LocalDate(2027, 1, 18), hours: .5),
          studyLog('b', LocalDate(2027, 1, 19)),
        ]);
        await _pump(tester, 'english', pt: pt);

        expect(
          find.text(pt ? '90 de 150 min' : '90 of 150 min'),
          findsOneWidget,
        );
        expect(find.text('60%'), findsOneWidget);
        expect(find.text(pt ? 'Em andamento' : 'In progress'), findsOneWidget);
        expect(
          find.text(pt ? 'Restante: 60 min' : 'Remaining: 60 min'),
          findsOneWidget,
        );
        // 60 minutes over Wednesday to Saturday.
        expect(
          find.text(
            pt ? 'Para alcançar: 15 min por dia' : 'To reach it: 15 min a day',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('shows 200 % and exceeded', (tester) async {
      _goals.goals.add(_weekly(target: 3600));
      _logs.logs.add(studyLog('a', LocalDate(2027, 1, 18), hours: 2));
      await _pump(tester, 'english');

      expect(find.text('200%'), findsOneWidget);
      expect(find.text('Exceeded'), findsOneWidget);
      expect(find.textContaining('Remaining: 0'), findsOneWidget);
      expect(find.textContaining('a day'), findsNothing);
    });

    testWidgets('yearly goals show expected progress and both paces', (
      tester,
    ) async {
      _goals.goals.add(
        Goal(
          id: GoalId('year'),
          title: 'Year',
          measure: const GoalMeasure(GoalMeasureKind.time),
          cadence: GoalCadence.year,
          startDate: LocalDate(2027, 1, 1),
          tasks: [GoalTaskLink(TaskId('study'))],
          targets: [GoalTarget(LocalDate(2027, 1, 1), 828 * 3600)],
        ),
      );
      await _pump(tester, 'year');

      expect(find.textContaining('Expected by now:'), findsOneWidget);
      expect(find.textContaining('to reach the expected pace'), findsOneWidget);
      expect(find.textContaining('a day'), findsOneWidget);
      expect(find.textContaining('a week'), findsOneWidget);
    });

    testWidgets('fixed goals show expected progress, no history', (
      tester,
    ) async {
      _goals.goals.add(
        Goal(
          id: GoalId('fixed'),
          title: 'Fixed',
          measure: const GoalMeasure(GoalMeasureKind.time),
          cadence: GoalCadence.fixed,
          startDate: LocalDate(2027, 1, 11),
          endDate: LocalDate(2027, 1, 30),
          tasks: [GoalTaskLink(TaskId('study'))],
          targets: [GoalTarget(LocalDate(2027, 1, 11), 36000)],
        ),
      );
      _logs.logs.add(studyLog('a', LocalDate(2027, 1, 18), hours: 8));
      await _pump(tester, 'fixed');

      expect(find.textContaining('Expected by now:'), findsOneWidget);
      expect(find.textContaining('ahead of the expected pace'), findsOneWidget);
      expect(find.text('History'), findsNothing);
    });
  });

  group('history', () {
    testWidgets('lists closed weeks, a break, and the consistency', (
      tester,
    ) async {
      _goals.goals.add(
        _weekly(
          breaks: [
            GoalBreak(
              id: 'b',
              kind: GoalBreakKind.manual,
              from: LocalDate(2027, 1, 10),
              until: LocalDate(2027, 1, 16),
            ),
          ],
        ),
      );
      // Week 01-03: met. Week 01-10: break. Week 01-17: current.
      _logs.logs.add(studyLog('a', LocalDate(2027, 1, 5), hours: 2.5));
      await _pump(tester, 'english');

      expect(find.text('Met'), findsOneWidget);
      // Both the closed break week and the manual break in the list.
      expect(find.text('Break'), findsWidgets);
      expect(find.text('1 of 1 weeks'), findsOneWidget);
      expect(find.text('Consistency'), findsOneWidget);
    });

    testWidgets('a closed week with zero minutes needs attention', (
      tester,
    ) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      expect(find.text('Needs attention'), findsNWidgets(2));
      expect(find.text('0 of 2 weeks'), findsOneWidget);
      expect(find.textContaining('failed'), findsNothing);
    });

    testWidgets('a closed period without a target uses neutral wording', (
      tester,
    ) async {
      _goals.goals.add(
        _weekly(targets: [GoalTarget(LocalDate(2027, 1, 17), 3600)]),
      );
      await _pump(tester, 'english');

      expect(find.text('No target set'), findsNWidgets(2));
      expect(find.text('Needs attention'), findsNothing);
      expect(find.text('0 of 2 weeks'), findsNothing);
    });

    testWidgets('lists target revisions', (tester) async {
      _goals.goals.add(
        _weekly(
          targets: [
            GoalTarget(LocalDate(2027, 1, 4), 9000),
            GoalTarget(LocalDate(2027, 1, 17), 10800),
          ],
        ),
      );
      await _pump(tester, 'english');

      expect(find.text('Target history'), findsOneWidget);
      expect(find.textContaining('150 min'), findsWidgets);
      expect(find.textContaining('180 min'), findsWidgets);
    });

    testWidgets('long histories show the latest periods first', (tester) async {
      _goals.goals.add(
        Goal(
          id: GoalId('old'),
          title: 'Old',
          measure: const GoalMeasure(GoalMeasureKind.time),
          cadence: GoalCadence.week,
          startDate: LocalDate(2026, 1, 5),
          tasks: [GoalTaskLink(TaskId('study'))],
          targets: [GoalTarget(LocalDate(2026, 1, 5), 3600)],
        ),
      );
      await _pump(tester, 'old', size: const Size(400, 6000));

      expect(find.text('Show earlier periods'), findsOneWidget);
      await tester.ensureVisible(find.text('Show earlier periods'));
      await tester.tap(find.text('Show earlier periods'));
      await tester.pumpAndSettle();
      expect(find.text('Show recent periods only'), findsOneWidget);
    });
  });

  group('linked tasks', () {
    testWidgets('open their details', (tester) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.ensureVisible(find.text('Study'));
      await tester.tap(find.text('Study'));

      expect(_opened, [TaskId('study')]);
    });

    testWidgets('name tasks that no longer record time', (tester) async {
      _goals.goals.add(_weekly(tasks: ['study', 'notes']));
      _logs.setups['notes'] = TrackingSetup(type: generalTaskType());
      _logs.titles['notes'] = 'Notes';
      await _pump(tester, 'english');

      expect(
        find.text('No longer records time. Earlier time still counts.'),
        findsOneWidget,
      );
      expect(find.text('Notes'), findsOneWidget);
    });

    testWidgets('invite linking when there are none', (tester) async {
      _goals.goals.add(_weekly(tasks: []));
      await _pump(tester, 'english');

      expect(find.text('No linked tasks'), findsOneWidget);
    });
  });

  group('actions', () {
    testWidgets('pausing and resuming update state and history', (
      tester,
    ) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
      expect(find.textContaining('Since '), findsOneWidget);
      expect(_goals.goals.single.state, GoalState.paused);

      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsNothing);
      expect(find.text('Pause'), findsOneWidget);
      expect(find.textContaining('Since '), findsNothing);
      expect(_goals.goals.single.state, GoalState.active);
    });

    testWidgets('archived goals are read-only', (tester) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();

      expect(find.text('Archived goals are read-only.'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Edit goal'), findsNothing);
      expect(find.text('Pause'), findsNothing);
      expect(find.text('Archive'), findsNothing);
      expect(find.text('Restore'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Archived'), findsNothing);
      expect(find.text('Archive'), findsOneWidget);
      expect(_goals.goals.single.state, GoalState.active);
    });

    testWidgets('editing opens the editor', (tester) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.tap(find.text('Edit goal'));

      expect(_edited, 1);
    });

    testWidgets('deleting asks first and can be cancelled', (tester) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete "English"?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(_goals.goals, hasLength(1));
      expect(_closed, isFalse);
    });

    testWidgets('confirming deletes the goal and closes the details', (
      tester,
    ) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(_goals.goals, isEmpty);
      expect(_closed, isTrue);
    });

    testWidgets('a failed action says so calmly', (tester) async {
      _goals.goals.add(_weekly());
      await _pump(tester, 'english');
      _goals.saveFailure = const GoalFailure('storageUnavailable');

      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not save the change. Try again.'),
        findsOneWidget,
      );
      expect(find.text('Pause'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('a missing goal is reported', (tester) async {
      await _pump(tester, 'missing');

      expect(find.text('This goal is no longer available.'), findsOneWidget);
    });

    testWidgets('unavailable storage offers retry', (tester) async {
      _goals.goals.add(_weekly());
      _logs.failure = const TrackingFailure('storageUnavailable');
      await _pump(tester, 'english');

      expect(find.text('Goals are unavailable right now.'), findsOneWidget);
      _logs.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('English'), findsWidgets);
    });
  });

  group('layout', () {
    for (final dark in [false, true]) {
      testWidgets('fits 320 px with doubled text dark=$dark', (tester) async {
        _goals.goals.add(_weekly(tasks: ['study', 'notes']));
        _logs.setups['notes'] = TrackingSetup(type: generalTaskType());
        _logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));
        await _pump(
          tester,
          'english',
          dark: dark,
          size: const Size(320, 2400),
          scale: 2,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Pause'), findsOneWidget);
      });
    }

    for (final pt in [false, true]) {
      for (final size in [const Size(1024, 768), const Size(1440, 900)]) {
        testWidgets('is readable wide at ${size.width.toInt()} px '
            'Portuguese=$pt (AC-GOL-026)', (tester) async {
          _goals.goals.add(_weekly(tasks: ['study', 'notes']));
          _logs.setups['notes'] = TrackingSetup(type: generalTaskType());
          _logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));
          await _pump(tester, 'english', pt: pt, size: size, scale: 2);

          expect(tester.takeException(), isNull);
          expect(find.text(pt ? 'Pausar' : 'Pause'), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp(r'\d+%')), findsWidgets);
        });
      }
    }

    testWidgets('exposes the result in words, not only a bar', (tester) async {
      _goals.goals.add(_weekly());
      _logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));
      await _pump(tester, 'english');

      expect(find.bySemanticsLabel('60 of 150 min, 40%'), findsOneWidget);
    });
  });
}
