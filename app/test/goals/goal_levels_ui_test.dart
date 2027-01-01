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
import 'package:app/ui/progress/progress_strings.dart';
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

Goal _level({String unit = 'kg', double target = 78}) => Goal(
  id: GoalId('level'),
  title: 'Weight',
  measure: GoalMeasure(
    GoalMeasureKind.level,
    unit: unit,
    reading: GoalReading.latest,
    direction: GoalDirection.atMost,
  ),
  cadence: GoalCadence.week,
  startDate: _start,
  tasks: [GoalTaskLink(TaskId('study'), metricId: 'weight')],
  targets: [GoalTarget(_start, target)],
);

ActivityLog _weighed(String id, LocalDate date, num weight) => ActivityLog(
  id: id,
  taskId: 'study',
  recordedAt: DateTime.utc(date.year, date.month, date.day, 12),
  type: readingSetup().type,
  values: {'weight': weight},
);

GoalProgress _progress(num? weight) => goalProgress(
  _level(),
  GoalActivity(
    logs: [if (weight != null) _weighed('now', _today, weight)],
    setups: {TaskId('study'): readingSetup()},
  ),
  _today,
  startOfDay: utcStartOfDay,
);

IndicatorTile _tile(IndicatorView view, num? weight) => IndicatorTile(
  reading: IndicatorReading(
    indicator: Indicator(
      id: 'one',
      measure: IndicatorMeasure.goal,
      source: const IndicatorSource.goal('level'),
      view: view,
    ),
    span: IndicatorSpan(IndicatorPeriod.week, _today),
    value: weight?.toDouble(),
    whole: 78,
    goal: (goal: _level(), progress: _progress(weight)),
  ),
);

void _expectNoProgress() {
  expect(find.textContaining('%'), findsNothing);
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.byType(LinearProgressIndicator), findsNothing);
  expect(find.textContaining('Remaining'), findsNothing);
  expect(find.textContaining('pace'), findsNothing);
}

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
    GoalId('level'),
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

void main() {
  setUp(() {
    _goals = FakeGoals()..goals.add(_level());
    _logs = FakeLogs()
      ..setups['study'] = readingSetup()
      ..logs.addAll([
        // A week above the target's reach, one without readings, and today.
        _weighed('met', LocalDate(2027, 1, 5), 77.5),
        _weighed('now', _today, 79),
      ]);
    _tasks = FakeCompletions();
  });

  for (final (pt, amount) in [
    (false, '79 kg, target 78 kg at most'),
    (true, '79 kg, alvo 78 kg no máximo'),
  ]) {
    for (final row in [false, true]) {
      testWidgets('${row ? 'row' : 'card'} says "$amount"', (tester) async {
        final progress = _progress(79);
        await _pump(
          tester,
          _scrolled(
            row
                ? GoalRow(goal: _level(), progress: progress)
                : GoalCard(goal: _level(), progress: progress),
          ),
          pt: pt,
        );

        expect(find.text(amount), findsOneWidget);
        _expectNoProgress();
      });
    }
  }

  testWidgets('a card without a reading says so, not zero', (tester) async {
    await _pump(
      tester,
      _scrolled(GoalCard(goal: _level(), progress: _progress(null))),
    );

    expect(find.text('No reading in this period.'), findsOneWidget);
    expect(find.textContaining('0 kg'), findsNothing);
    _expectNoProgress();
  });

  test('a revised target keeps the letters of its unit', () {
    const measure = GoalMeasure(
      GoalMeasureKind.level,
      unit: 'L',
      direction: GoalDirection.atMost,
      reading: GoalReading.latest,
    );
    const strings = ProgressStrings(false, DefaultMaterialLocalizations());

    expect(strings.revisedTarget(measure, 5), 'at most 5 L');
  });

  test('a duration is read down to the second', () {
    const strings = ProgressStrings(false, DefaultMaterialLocalizations());

    expect(strings.levelValue('seconds', 1500), '25 min');
    expect(strings.levelValue('seconds', 1530), '25 min 30 s');
    expect(strings.levelValue('seconds', 45), '45 s');
  });

  test('a long name stays out of the suggested title', () {
    const strings = ProgressStrings(false, DefaultMaterialLocalizations());
    String title(String name) => strings.goalQuantity(
      GoalMeasureKind.level,
      'kg',
      '78',
      GoalCadence.month,
      limit: true,
      reading: GoalReading.latest,
      name: name,
    );

    expect(
      title('Weight'),
      'Weight: at most 78 kg, latest reading, each month',
    );
    expect(title('a' * 200), 'At most 78 kg, latest reading, each month');
  });

  testWidgets('details show the level, its history and no pace', (
    tester,
  ) async {
    await _openDetails(tester);

    expect(find.text('79 kg, target 78 kg at most'), findsOneWidget);
    expect(find.text('77.5 kg, target 78 kg at most'), findsOneWidget);
    expect(find.text('No reading in this period.'), findsOneWidget);
    expect(find.textContaining(': at most 78 kg'), findsOneWidget);
    _expectNoProgress();
  });

  testWidgets('task details name the level target', (tester) async {
    await _pump(tester, _scrolled(TaskGoalsSection(taskId: TaskId('study'))));

    expect(find.text('At most 78 kg'), findsOneWidget);
    expect(find.text('This period: 79 kg'), findsOneWidget);
  });

  for (final view in [IndicatorView.progress, IndicatorView.number]) {
    testWidgets('One goal as ${view.name} shows a number', (tester) async {
      await _pump(tester, _scrolled(_tile(view, 79)));

      expect(find.text('79 kg'), findsOneWidget);
      expect(find.text('79 kg, target 78 kg at most'), findsOneWidget);
      _expectNoProgress();
    });
  }

  testWidgets('the editor reaches a level and sums it up', (tester) async {
    await _openEditor(tester);
    await _tap(tester, find.widgetWithText(CheckboxListTile, 'study'));
    await _tap(tester, find.byKey(const ValueKey('measure')));
    await _tap(tester, find.text('Reach a level').last);

    expect(find.text('Weight (kg)'), findsOneWidget);
    expect(find.text('The last value recorded in the period.'), findsOneWidget);
    await _tap(tester, find.text('At most'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '78');
    await tester.pumpAndSettle();

    const title = 'Weight: at most 78 kg, latest reading, each week';
    expect(find.text('$title, from 1 task'), findsOneWidget);
    expect(find.text('Left blank, the title is “$title”.'), findsOneWidget);
  });

  testWidgets('the editor shows a saved level without changing it', (
    tester,
  ) async {
    await _openEditor(tester, id: 'level', pt: true);

    final number = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(number.onChanged, isNull);
    final latest = tester.widget<ListTile>(
      find.byKey(const ValueKey('reading-latest')),
    );
    expect(latest.selected, isTrue);
    expect(latest.onTap, isNull);
    expect(find.text('Mais recente'), findsOneWidget);
    expect(find.textContaining(': no máximo 78 kg'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 840.0, 1280.0, 1920.0]) {
    for (final pt in [false, true]) {
      for (final dark in [false, true]) {
        final size = Size(width, 900);
        final scale = width == 320 ? 2.0 : 1.0;
        testWidgets('level fits $width pt=$pt dark=$dark', (tester) async {
          Future<void> show(Widget child) => _pump(
            tester,
            _scrolled(child),
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          await show(GoalCard(goal: _level(), progress: _progress(79)));
          await show(GoalRow(goal: _level(), progress: _progress(null)));
          await show(TaskGoalsSection(taskId: TaskId('study')));
          await show(_tile(IndicatorView.progress, 79));
          await _openDetails(
            tester,
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
        });
        testWidgets('level editor fits $width pt=$pt dark=$dark', (
          tester,
        ) async {
          await _openEditor(
            tester,
            id: 'level',
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          expect(find.byType(GoalEditorSheet), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
        testWidgets('new level fits $width pt=$pt dark=$dark', (tester) async {
          await _openEditor(
            tester,
            pt: pt,
            dark: dark,
            size: size,
            scale: scale,
          );
          await _tap(tester, find.widgetWithText(CheckboxListTile, 'study'));
          await _tap(tester, find.byKey(const ValueKey('measure')));
          // The menu only builds the entries it shows.
          final level = find.text(pt ? 'Alcançar um nível' : 'Reach a level');
          await tester.scrollUntilVisible(
            level,
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await _tap(tester, level.last);
          expect(find.byKey(const ValueKey('level-number')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
