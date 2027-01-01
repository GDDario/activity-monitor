import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
import 'package:app/ui/tracking/views/open_tracking.dart';

import '../helpers/fake_goal_sources.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);

late FakeGoals _goals;
late _Logs _logs;
late FakeCompletions _tasks;
final _screen = GlobalKey();

class _Logs extends FakeLogs {
  @override
  Future<TrackingDetail> loadDetail(String id) async => TrackingDetail(
    id: id,
    title: 'Algebra',
    revision: 0,
    setup: setups[id]!,
    logs: [
      for (final log in logs)
        if (log.taskId == id) log,
    ],
  );
}

/// Opens the details of the task `study`, as a card does.
Future<void> _open(
  WidgetTester tester, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 1800),
  double scale = 1,
  Future<GoalRepository> Function()? repository,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith(
          (ref) => repository?.call() ?? Future.value(_goals),
        ),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => _tasks),
      ],
      child: RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
          locale: Locale(pt ? 'pt' : 'en'),
          supportedLocales: const [Locale('en'), Locale('pt')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => openTaskTracking(context, ref, 'study'),
                child: const Text('open'),
              ),
            ),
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

Finder _linked(String id) => find.byKey(ValueKey('task-goal-$id'));
Finder _offered(String id) => find.byKey(ValueKey('link-goal-$id'));
Finder _within(Finder finder, String text) =>
    find.descendant(of: finder, matching: find.text(text));
Finder _button(Finder within) => find.descendant(
  of: within,
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

Goal _pages() => Goal(
  id: GoalId('Pages'),
  title: 'Pages',
  measure: const GoalMeasure(GoalMeasureKind.metric, unit: 'pages'),
  cadence: GoalCadence.week,
  startDate: LocalDate(2027, 1, 4),
  tasks: const [],
  targets: [GoalTarget(LocalDate(2027, 1, 4), 100)],
);

TrackingSetup _twoMetrics({String unit = 'pages'}) => TrackingSetup(
  type: TaskType(
    id: 'custom',
    name: 'Custom',
    icon: 'task',
    fields: [
      for (final name in ['Read', 'Written'])
        TrackingField(
          id: name.toLowerCase(),
          label: name,
          kind: FieldKind.number,
          scope: FieldScope.log,
          unit: unit,
        ),
    ],
  ),
);

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary =
        _screen.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('../.scratches/task25/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// The app fonts make the layout and the review images realistic.
Future<void> _loadAppFonts() async {
  var directory = File(Platform.resolvedExecutable).parent;
  final files = <String, File>{
    'Manrope': File('assets/fonts/Manrope.ttf'),
    'Newsreader': File('assets/fonts/Newsreader.ttf'),
    'Roboto': File('assets/fonts/Manrope.ttf'),
  };
  for (var i = 0; i < 6; i++, directory = directory.parent) {
    final icons = File(
      '${directory.path}/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      files['MaterialIcons'] = icons;
      break;
    }
  }
  for (final MapEntry(key: family, value: file) in files.entries) {
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_loadAppFonts);
  setUp(() {
    _goals = FakeGoals();
    _logs = _Logs()..setups['study'] = TrackingSetup(type: studyType());
    _tasks = FakeCompletions();
  });

  for (final pt in [false, true]) {
    testWidgets('a missing contribution is named ($pt)', (tester) async {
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
      await _open(tester, pt: pt);
      await tester.ensureVisible(_linked('rate'));
      expect(
        _within(
          _linked('rate'),
          pt
              ? 'Nada planejado neste período.'
              : 'Nothing planned in this period.',
        ),
        findsOneWidget,
      );
    });
    testWidgets(
      'a rate contribution names its own completed and planned tasks ($pt)',
      (tester) async {
        _goals.goals.add(
          testGoal(
            'rate',
            kind: GoalMeasureKind.completionRate,
            start: LocalDate(2027, 1, 17),
            target: 80,
          ),
        );
        addRateOccurrences(_tasks);
        await _open(tester, pt: pt);
        await tester.ensureVisible(_linked('rate'));
        expect(
          _within(
            _linked('rate'),
            pt
                ? 'Neste período: 75%, 3 de 4 planejadas'
                : 'This period: 75%, 3 of 4 planned',
          ),
          findsOneWidget,
        );
      },
    );
    testWidgets('link picker explains readings ($pt)', (tester) async {
      _logs.setups['study'] = readingSetup();
      _goals.goals.add(_pages());
      await _open(tester, pt: pt);
      await _tap(tester, find.text(pt ? 'Vincular uma meta' : 'Link a goal'));
      expect(
        _within(
          _offered('Pages'),
          pt
              ? 'Só tem medições, como um peso, que não se somam.'
              : 'Only has readings, such as a weight, which do not add up.',
        ),
        findsOne,
      );
      expect(
        tester.widget<FilledButton>(_button(_offered('Pages'))).onPressed,
        isNull,
      );
    });
  }

  for (final pt in [false, true]) {
    testWidgets('lists goals with this period and links another '
        'Portuguese=$pt', (tester) async {
      final semantics = tester.ensureSemantics();
      _goals.goals.addAll([
        testGoal('English'),
        testGoal('Focus', tasks: ['reading'], cadence: GoalCadence.month),
      ]);
      _logs.logs.add(studyLog('log', LocalDate(2027, 1, 18), hours: 2));
      await _open(tester, pt: pt);

      expect(find.text(pt ? 'Contribui para' : 'Contributes to'), findsOne);
      expect(
        _within(
          _linked('English'),
          pt ? 'Neste período: 120 min' : 'This period: 120 min',
        ),
        findsOne,
      );
      expect(_linked('Focus'), findsNothing);

      await _tap(tester, find.text(pt ? 'Vincular uma meta' : 'Link a goal'));
      expect(_offered('English'), findsNothing);
      // Each offer's button names its goal to screen readers.
      expect(
        find.bySemanticsLabel(
          RegExp(pt ? 'Vincular a Focus' : 'Link to Focus'),
        ),
        findsOne,
      );
      await _tap(tester, _button(_offered('Focus')));

      expect(_offered('Focus'), findsNothing);
      expect(_linked('Focus'), findsOne);
      expect(_goals.goals.last.tasks.map((t) => t.taskId.value), [
        'reading',
        'study',
      ]);
      semantics.dispose();
    });
  }

  testWidgets('explains why a goal cannot take the task', (tester) async {
    _logs.setups['study'] = TrackingSetup(
      type: TaskType(id: 'plain', name: 'Plain', icon: 'task', fields: []),
    );
    _goals.goals.addAll([testGoal('Timed', tasks: []), _pages()]);
    await _open(tester);

    await _tap(tester, find.text('Link a goal'));

    expect(
      _within(_offered('Timed'), 'Needs a task type with Duration.'),
      findsOne,
    );
    expect(
      _within(_offered('Pages'), 'Has no numeric value to add up.'),
      findsOne,
    );
    for (final id in ['Timed', 'Pages']) {
      expect(
        tester.widget<ButtonStyleButton>(_button(_offered(id))).enabled,
        isFalse,
      );
    }
  });

  testWidgets('chooses the value a numeric goal adds up', (tester) async {
    _logs.setups['study'] = _twoMetrics();
    _goals.goals.add(_pages());
    await _open(tester);
    await _tap(tester, find.text('Link a goal'));

    expect(_within(_offered('Pages'), 'Value to add up'), findsOne);
    await _tap(tester, find.byKey(const ValueKey('link-metric-Pages')));
    await tester.tap(find.text('Written').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Link'));

    expect(_goals.goals.single.tasks.single.metricId, 'written');
    expect(_within(_linked('Pages'), 'This period: 0 pages'), findsOne);
  });

  testWidgets('names the unit of a goal in Portuguese', (tester) async {
    _logs.setups['study'] = _twoMetrics();
    _goals.goals.add(
      _pages().copyWith(
        tasks: [GoalTaskLink(TaskId('study'), metricId: 'read')],
      ),
    );
    await _open(tester, pt: true);

    expect(_within(_linked('Pages'), 'Neste período: 0 páginas'), findsOne);
  });

  testWidgets('tells a unit from one that reads the same in Portuguese', (
    tester,
  ) async {
    _logs.setups['study'] = _twoMetrics(unit: 'páginas');
    _goals.goals.add(_pages());
    await _open(tester, pt: true);
    await _tap(tester, find.text('Vincular uma meta'));

    expect(
      _within(
        _offered('Pages'),
        'Os valores usam outra unidade: páginas (a meta usa pages).',
      ),
      findsOne,
    );
  });

  testWidgets('unlinks the last task and keeps the goal', (tester) async {
    _goals.goals.add(testGoal('English'));
    await _open(tester);

    await _tap(tester, find.byTooltip('Unlink from English'));

    expect(_goals.goals.single.tasks, isEmpty);
    expect(_linked('English'), findsNothing);
    expect(find.text('This task does not feed a goal yet.'), findsOne);
  });

  testWidgets('keeps the picker open after a failed link', (tester) async {
    _goals.goals.add(testGoal('English', tasks: []));
    await _open(tester);
    await _tap(tester, find.text('Link a goal'));
    _goals.saveFailure = const GoalFailure('storageUnavailable');

    await _tap(tester, _button(_offered('English')));

    expect(find.text('Could not save the link. Try again.'), findsWidgets);
    expect(_offered('English'), findsOne);

    _goals.saveFailure = null;
    await _tap(tester, _button(_offered('English')));
    expect(_offered('English'), findsNothing);
    expect(_linked('English'), findsOne);
  });

  testWidgets('says when there is no other goal', (tester) async {
    await _open(tester);

    await _tap(tester, find.text('Link a goal'));

    expect(
      find.text('There is no other current goal. Create goals in Progress.'),
      findsOne,
    );
  });

  testWidgets('keeps task details usable without goals and retries', (
    tester,
  ) async {
    var attempts = 0;
    await _open(
      tester,
      repository: () async => ++attempts == 1
          ? throw const GoalFailure('storageUnavailable')
          : _goals,
    );
    expect(find.text('Record progress'), findsOne);
    expect(find.text('Goals are unavailable right now.'), findsOne);

    await _tap(tester, find.text('Try again'));

    expect(find.text('Goals are unavailable right now.'), findsNothing);
    expect(find.text('Link a goal'), findsOne);
  });

  for (final (name, pt, dark, size, scale) in [
    ('compact', false, false, const Size(390, 844), 1.0),
    ('large-text-pt-dark', true, true, const Size(320, 700), 2.0),
    ('wide', false, false, const Size(1000, 844), 1.0),
  ]) {
    testWidgets('fits $name', (tester) async {
      final semantics = tester.ensureSemantics();
      _logs.setups['study'] = _twoMetrics();
      _goals.goals.addAll([
        _pages().copyWith(tasks: const []),
        testGoal('Study ten hours every single week', tasks: []),
        testGoal(
          'Keep reading before going to sleep',
          kind: GoalMeasureKind.sessions,
          state: GoalState.paused,
          target: 4,
        ),
      ]);
      await _open(tester, pt: pt, dark: dark, size: size, scale: scale);

      final heading = find.text(pt ? 'Contribui para' : 'Contributes to');
      await tester.ensureVisible(heading);
      await Scrollable.ensureVisible(tester.element(heading));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capture(tester, 'section-$name');

      await _tap(tester, find.text(pt ? 'Vincular uma meta' : 'Link a goal'));
      expect(tester.takeException(), isNull);
      await _capture(tester, 'picker-$name');
      await tester.ensureVisible(
        _button(_offered('Study ten hours every single week')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capture(tester, 'picker-end-$name');
      semantics.dispose();
    });
  }
  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        for (final hasPlans in [false, true]) {
          testWidgets(
            'rate contribution fits $width pt=$pt dark=$dark plans=$hasPlans',
            (tester) async {
              _goals.goals.add(
                testGoal(
                  'rate',
                  kind: GoalMeasureKind.completionRate,
                  start: LocalDate(2027, 1, 17),
                  target: 80,
                ),
              );
              if (hasPlans) addRateOccurrences(_tasks);
              await _open(
                tester,
                pt: pt,
                dark: dark,
                size: Size(width, 900),
                scale: width == 320 ? 2 : 1,
              );
              await tester.ensureVisible(_linked('rate'));
              await tester.pumpAndSettle();
              final text = hasPlans
                  ? (pt
                        ? 'Neste período: 75%, 3 de 4 planejadas'
                        : 'This period: 75%, 3 of 4 planned')
                  : (pt
                        ? 'Nada planejado neste período.'
                        : 'Nothing planned in this period.');
              expect(_within(_linked('rate'), text), findsOneWidget);
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  }
}
