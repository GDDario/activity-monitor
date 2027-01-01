import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/goal_card.dart';
import 'package:app/ui/progress/widgets/goal_row.dart';
import 'package:app/ui/progress/widgets/task_goals_section.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/profile_ready.dart';

// 2027-01-20 is a Wednesday; its week runs from 01-17 to 01-23.
final _now = DateTime.utc(2027, 1, 20, 15);
final _today = LocalDate(2027, 1, 20);
final _start = LocalDate(2027, 1, 3);

late FakeGoals _goals;
late FakeLogs _logs;
late FakeCompletions _tasks;

Goal _limit() => Goal(
  id: GoalId('series'),
  title: 'Series',
  measure: const GoalMeasure(
    GoalMeasureKind.time,
    direction: GoalDirection.atMost,
  ),
  cadence: GoalCadence.week,
  startDate: _start,
  tasks: [GoalTaskLink(TaskId('study'))],
  targets: [GoalTarget(_start, 5 * 3600)],
);

GoalProgress _progress(num hours) => goalProgress(
  _limit(),
  GoalActivity(logs: [studyLog('now', _today, hours: hours)]),
  _today,
  startOfDay: utcStartOfDay,
);

void _screen(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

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
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => _now),
        goalRepositoryProvider.overrideWith((ref) async => _goals),
        trackingRepositoryProvider.overrideWith((ref) async => _logs),
        taskRepositoryProvider.overrideWith((ref) async => _tasks),
      ],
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

Widget _scrolled(Widget child) =>
    Scaffold(body: SingleChildScrollView(child: child));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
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
  WidgetTester tester, {
  bool pt = false,
  bool dark = false,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  final model = GoalDetailViewModel(
    LoadGoalProgress(
      _goals,
      _logs,
      _tasks,
      clock: () => _now,
      startOfDay: utcStartOfDay,
      calculate: calculateInline,
    ),
    GoalId('series'),
  );
  addTearDown(model.dispose);
  await model.load();
  await _pump(
    tester,
    GoalDetailView(model: model, onOpenTask: (_) {}),
    pt: pt,
    dark: dark,
    size: size,
    scale: scale,
  );
}

IndicatorTile _tile(IndicatorView view, num hours) => IndicatorTile(
  reading: IndicatorReading(
    indicator: Indicator(
      id: 'one',
      measure: IndicatorMeasure.goal,
      source: const IndicatorSource.goal('series'),
      view: view,
    ),
    span: IndicatorSpan(IndicatorPeriod.week, _today),
    value: hours * 3600,
    whole: 5 * 3600,
    goal: (goal: _limit(), progress: _progress(hours)),
  ),
);

void main() {
  setUp(() {
    _goals = FakeGoals()..goals.add(_limit());
    _logs = FakeLogs()
      ..taskTypes.add(studyType())
      ..setups['study'] = TrackingSetup(type: studyType())
      ..logs.addAll([
        // A week with nothing, then one at the limit and one above it.
        studyLog('met', LocalDate(2027, 1, 5), hours: 5),
        studyLog('over', LocalDate(2027, 1, 12), hours: 6),
        studyLog('now', _today, hours: 3),
      ]);
    _tasks = FakeCompletions();
  });

  final standings = [
    (3, false, '3 h of at most 5 h', '2 h left'),
    (3, true, '3 h de no máximo 5 h', 'Restam 2 h'),
    (4, true, '4 h de no máximo 5 h', 'Resta 1 h'),
    (5, false, '5 h of at most 5 h', 'At the limit'),
    (5, true, '5 h de no máximo 5 h', 'No limite'),
    (6, false, '6 h of at most 5 h', '1 h above the limit'),
    (6, true, '6 h de no máximo 5 h', '1 h acima do limite'),
  ];
  for (final (hours, pt, amount, standing) in standings) {
    for (final row in [false, true]) {
      testWidgets('${row ? 'row' : 'card'} says "$standing"', (tester) async {
        final semantics = tester.ensureSemantics();
        final progress = _progress(hours);
        await _pump(
          tester,
          _scrolled(
            row
                ? GoalRow(goal: _limit(), progress: progress)
                : GoalCard(goal: _limit(), progress: progress),
          ),
          pt: pt,
        );

        expect(find.text(amount), findsOneWidget);
        expect(find.text(standing), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          hours >= 5 ? 1 : hours / 5,
        );
        expect(
          find.bySemanticsLabel(RegExp('$amount, $standing')),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }
  }

  testWidgets('details show the limit, its history and what is left', (
    tester,
  ) async {
    await _openDetails(tester);

    expect(find.text('3 h of at most 5 h'), findsOneWidget);
    expect(find.text('2 h left'), findsOneWidget);
    expect(find.textContaining('Remaining'), findsNothing);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('0 min of at most 5 h'), findsNothing);
    expect(find.text('5 h of at most 5 h'), findsOneWidget);
    expect(find.text('6 h of at most 5 h'), findsOneWidget);
    expect(find.text('Met'), findsOneWidget);
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.textContaining(': at most 5 h'), findsOneWidget);
  });

  testWidgets('task details say it is a limit', (tester) async {
    await _pump(tester, _scrolled(TaskGoalsSection(taskId: TaskId('study'))));

    expect(find.text('At most 5 h'), findsOneWidget);
    expect(find.text('This period: 3 h'), findsOneWidget);
  });

  for (final (view, value) in [
    (IndicatorView.progress, '3 h'),
    (IndicatorView.number, '3 h'),
  ]) {
    testWidgets('One goal as ${view.name} says it is a limit', (tester) async {
      await _pump(tester, _scrolled(_tile(view, 3)));

      expect(find.text(value), findsOneWidget);
      expect(find.text('3 h of at most 5 h · 2 h left'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });
  }

  testWidgets('the editor offers at most and sums it up', (tester) async {
    await _openEditor(tester);
    await _tap(tester, find.widgetWithText(CheckboxListTile, 'study'));
    await _tap(tester, find.text('At most'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '5');
    await tester.pumpAndSettle();

    expect(find.text('At most 5 h a week, from 1 task'), findsOneWidget);
    expect(
      find.text('Left blank, the title is “At most 5 h a week”.'),
      findsOneWidget,
    );
  });

  testWidgets('the editor shows a saved limit without changing it', (
    tester,
  ) async {
    await _openEditor(tester, id: 'series', pt: true);

    final choice = tester.widget<SegmentedButton<GoalDirection>>(
      find.byType(SegmentedButton<GoalDirection>),
    );
    expect(choice.selected, {GoalDirection.atMost});
    expect(choice.onSelectionChanged, isNull);
    expect(find.text('No mínimo'), findsOneWidget);
    expect(find.textContaining(': no máximo 5 h'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        final size = Size(width, 900);
        final scale = width == 320 ? 2.0 : 1.0;
        testWidgets('limit fits $width pt=$pt dark=$dark', (tester) async {
          Future<void> show(Widget child) => _pump(
            tester,
            _scrolled(child),
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          await show(GoalCard(goal: _limit(), progress: _progress(6)));
          await show(GoalRow(goal: _limit(), progress: _progress(6)));
          await show(TaskGoalsSection(taskId: TaskId('study')));
          await show(_tile(IndicatorView.progress, 6));
          await _openDetails(
            tester,
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
        });
        testWidgets('limit editor fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          await _openEditor(
            tester,
            id: 'series',
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          expect(find.byType(GoalEditorSheet), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
