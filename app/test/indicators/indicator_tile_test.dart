import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/widgets/indicator_chart.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';
import 'package:app/ui/progress/progress_strings.dart';

import '../helpers/fake_goal_sources.dart';

final _saturday = LocalDate(2026, 12, 26);

IndicatorReading _reading({
  IndicatorMeasure measure = IndicatorMeasure.completedTasks,
  IndicatorView view = IndicatorView.number,
  IndicatorSource source = const IndicatorSource.everything(),
  IndicatorPeriod period = IndicatorPeriod.week,
  IndicatorPeriod? ownPeriod,
  LocalDate? today,
  bool isPast = false,
  double? value,
  double? previous,
  double? whole,
  List<double?> parts = const [],
  List<double> partWholes = const [],
  List<IndicatorEntry> entries = const [],
  IndicatorStatus status = IndicatorStatus.ready,
  GoalStanding? goal,
  List<GoalPeriodResult> periods = const [],
  String? sourceName,
  bool fieldRemoved = false,
}) => IndicatorReading(
  indicator: Indicator(
    id: 'indicator',
    measure: measure,
    source: source,
    view: view,
    period: ownPeriod,
    wide: {
      IndicatorView.overTime,
      IndicatorView.ranking,
      IndicatorView.list,
    }.contains(view),
  ),
  span: IndicatorSpan(ownPeriod ?? period, today ?? _saturday, isPast: isPast),
  value: value,
  previous: previous,
  whole: whole,
  parts: parts,
  partWholes: partWholes,
  entries: entries,
  status: status,
  goal: goal,
  periods: periods,
  sourceName: sourceName,
  fieldRemoved: fieldRemoved,
);

/// A week starting [weeks] before the one of Dec 20.
GoalPeriodResult _week(
  int weeks, {
  double? actual,
  double? target = 100,
  GoalResult? result = GoalResult.notMet,
  bool isLimit = false,
  bool isLevel = false,
  int? planned,
  int? completed,
}) => GoalPeriodResult(
  start: LocalDate(2026, 12, 20).addDays(-7 * weeks),
  end: _saturday.addDays(-7 * weeks),
  target: target,
  actual: actual,
  result: result,
  isLimit: isLimit,
  isLevel: isLevel,
  planned: planned,
  completed: completed,
);

IndicatorReading _overTime(
  List<GoalPeriodResult> periods, {
  GoalMeasureKind kind = GoalMeasureKind.sessions,
  GoalDirection direction = GoalDirection.atLeast,
}) {
  final goal = Goal(
    id: GoalId('Run'),
    title: 'Run',
    measure: GoalMeasure(
      kind,
      unit: kind == GoalMeasureKind.level ? 'kg' : null,
      reading: kind == GoalMeasureKind.level ? GoalReading.latest : null,
      direction: direction,
    ),
    cadence: GoalCadence.week,
    startDate: periods.first.start,
    tasks: [
      GoalTaskLink(
        TaskId('study'),
        metricId: kind == GoalMeasureKind.level ? 'weight' : null,
      ),
    ],
    targets: [GoalTarget(periods.first.start, 80)],
  );
  return _reading(
    measure: IndicatorMeasure.goal,
    source: const IndicatorSource.goal('Run'),
    view: IndicatorView.overTime,
    value: periods.last.actual,
    goal: (
      goal: goal,
      progress: GoalProgress(
        current: periods.last,
        history: periods.sublist(0, periods.length - 1),
      ),
    ),
    periods: periods,
  );
}

Finder _bar(int index) => find.byKey(ValueKey(('bar', index)));
Finder _target(int index) => find.byKey(ValueKey(('target', index)));

/// The words of each bar, as its tooltip and the announcement give them.
List<String> _words(WidgetTester tester) => [
  for (final tooltip in tester.widgetList<Tooltip>(find.byType(Tooltip)))
    tooltip.message!,
];

Future<void> _pump(
  WidgetTester tester,
  IndicatorReading reading, {
  double width = 420,
  double scale = 1,
  bool pt = false,
  IndicatorTileActions? actions,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ActivityTheme.light(),
      locale: pt ? const Locale('pt', 'BR') : const Locale('en', 'US'),
      supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: SizedBox(
              width: width,
              child: MediaQuery.withClampedTextScaling(
                minScaleFactor: scale,
                maxScaleFactor: scale,
                child: IndicatorTile(reading: reading, actions: actions),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('outstanding list announces its entries and remaining count', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.overdueTasks,
        view: IndicatorView.list,
        value: 6,
        entries: [
          IndicatorEntry(title: 'Walk', date: _saturday),
          for (var i = 0; i < 4; i++)
            IndicatorEntry(title: 'Task $i', date: _saturday),
        ],
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Overdue tasks.*6.*Now')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Walk'), findsOneWidget);
    expect(find.bySemanticsLabel('and 1 more'), findsOneWidget);
    semantics.dispose();
  });
  testWidgets('outstanding lists show dates, remainder and now', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.openTasks,
        view: IndicatorView.list,
        value: 6,
        previous: 20,
        entries: [
          IndicatorEntry(title: 'Walk', date: LocalDate(2026, 12, 27)),
          for (var i = 0; i < 4; i++)
            IndicatorEntry(title: 'Task $i', date: _saturday),
        ],
      ),
    );
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('and 1 more'), findsOneWidget);
    expect(find.textContaining('last week'), findsNothing);
  });

  for (final (measure, en, pt) in [
    (
      IndicatorMeasure.openTasks,
      'Nothing left in this period.',
      'Nada mais neste período.',
    ),
    (IndicatorMeasure.overdueTasks, 'Nothing is late.', 'Nada está atrasado.'),
  ]) {
    testWidgets('zero ${measure.name} is calm in both languages', (
      tester,
    ) async {
      await _pump(tester, _reading(measure: measure, value: 0));
      expect(find.text(en), findsOneWidget);
      await _pump(tester, _reading(measure: measure, value: 0), pt: true);
      expect(find.text(pt), findsOneWidget);
    });
  }
  testWidgets('open tasks of an own period say now and which period', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.openTasks,
        value: 2,
        ownPeriod: IndicatorPeriod.month,
      ),
    );
    expect(find.text('Now · This month'), findsOneWidget);
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.overdueTasks,
        value: 2,
        ownPeriod: IndicatorPeriod.month,
      ),
    );
    expect(find.text('Now'), findsOneWidget);
  });

  testWidgets('a past empty goal list uses period wording', (tester) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goalsReached,
        isPast: true,
        status: IndicatorStatus.noGoals,
      ),
    );
    expect(find.text('No active goals in this period.'), findsOneWidget);
  });
  for (final (period, date, en, pt) in [
    (
      IndicatorPeriod.day,
      LocalDate(2024, 2, 29),
      '16 the day before',
      '16 no dia anterior',
    ),
    (
      IndicatorPeriod.week,
      LocalDate(2026, 12, 26),
      '16 in the week before',
      '16 na semana anterior',
    ),
    (
      IndicatorPeriod.month,
      LocalDate(2024, 2, 29),
      '16 in the month before',
      '16 no mês anterior',
    ),
    (
      IndicatorPeriod.quarter,
      LocalDate(2024, 3, 31),
      '16 in the quarter before',
      '16 no trimestre anterior',
    ),
    (
      IndicatorPeriod.year,
      LocalDate(2024, 12, 31),
      '16 in the year before',
      '16 no ano anterior',
    ),
  ]) {
    for (final portuguese in [false, true]) {
      testWidgets('closed past $period comparison is localized ($portuguese)', (
        tester,
      ) async {
        await _pump(
          tester,
          _reading(
            period: period,
            today: date,
            value: 18,
            previous: 16,
            isPast: true,
          ),
          pt: portuguese,
        );
        expect(find.text(portuguese ? pt : en), findsOneWidget);
      });
    }
  }
  testWidgets('short values center over the first and last bars', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        view: IndicatorView.overTime,
        value: 27,
        parts: [15, 0, 0, 0, 0, 0, 12],
      ),
      width: 350,
    );
    for (final (index, value) in [(0, '15'), (6, '12')]) {
      final bar = find.descendant(
        of: find.byType(Tooltip).at(index),
        matching: find.byType(DecoratedBox),
      );
      expect(
        tester.getCenter(find.text(value)).dx,
        closeTo(tester.getCenter(bar).dx, .01),
      );
    }
  });

  for (final (period, count, width, barWidth) in [
    (IndicatorPeriod.week, 7, 460.0, 36.0),
    (IndicatorPeriod.month, 31, 350.0, 8.0),
  ]) {
    testWidgets('$period bars fit and are centered in their slots', (
      tester,
    ) async {
      await _pump(
        tester,
        _reading(
          view: IndicatorView.overTime,
          period: period,
          value: 42,
          parts: List<double>.filled(count, 2),
        ),
        width: width,
      );
      final slot = find.byType(Tooltip).first;
      final bar = find.descendant(
        of: slot,
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(bar).width, closeTo(barWidth, .01));
      expect(tester.getCenter(bar).dx, closeTo(tester.getCenter(slot).dx, .01));
    });
  }

  testWidgets('indicator titles and ranking entries have the canvas weights', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        view: IndicatorView.ranking,
        entries: const [IndicatorEntry(id: 'work', title: 'Work', value: 7)],
      ),
    );
    for (final (label, weight) in [
      ('Completed tasks by type', FontWeight.w600),
      ('Work', FontWeight.w500),
      ('7', FontWeight.w600),
    ]) {
      expect(tester.widget<Text>(find.text(label)).style?.fontWeight, weight);
    }
  });

  testWidgets('number announces the neutral comparison and the period', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _reading(value: 18, previous: 16));
    expect(
      find.bySemanticsLabel(
        RegExp(r'Completed tasks.*18.*This week.*16 at this point last week'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets(
    'a day chart falls back to its number and compares to yesterday',
    (tester) async {
      await _pump(
        tester,
        _reading(
          view: IndicatorView.overTime,
          period: IndicatorPeriod.day,
          value: 8,
          previous: 9,
        ),
      );
      expect(find.text('9 yesterday'), findsOneWidget);
      expect(find.byType(Tooltip), findsNothing);
    },
  );

  testWidgets('Portuguese names and time comparisons use localized words', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.trackedTime,
        source: const IndicatorSource.type('study'),
        sourceName: 'Estudo',
        value: 21900,
        previous: 21000,
      ),
      pt: true,
    );
    expect(find.text('Tempo registrado, Estudo'), findsOneWidget);
    expect(find.text('6 h 5 min'), findsOneWidget);
    expect(
      find.text('5 h 50 min neste ponto da semana passada'),
      findsOneWidget,
    );
  });

  testWidgets('an own period is visible on a number', (tester) async {
    await _pump(
      tester,
      _reading(
        period: IndicatorPeriod.year,
        ownPeriod: IndicatorPeriod.week,
        value: 46,
        previous: 41,
      ),
    );
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets(
    'the chart announces every part and distinguishes a future day from zero',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _reading(
          view: IndicatorView.overTime,
          ownPeriod: IndicatorPeriod.week,
          today: LocalDate(2026, 12, 22),
          value: 8,
          previous: 7,
          parts: [3, 0, 5, 0, 0, 0, 0],
        ),
      );
      final chart = find.bySemanticsLabel(
        RegExp(
          r'December 20, 2026.*3.*December 21, 2026.*0.*December 22, 2026.*5.*December 23, 2026.*Upcoming.*December 26, 2026.*Upcoming',
        ),
      );
      expect(chart, findsOneWidget);
      expect(find.byType(Tooltip), findsNWidgets(7));
      expect(find.text('This week'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('the month axis uses five spaced day labels', (tester) async {
    await _pump(
      tester,
      _reading(
        view: IndicatorView.overTime,
        period: IndicatorPeriod.month,
        value: 42,
        parts: List<double>.filled(31, 0),
      ),
    );
    for (final day in ['1', '8', '15', '22', '29']) {
      expect(find.text(day), findsOneWidget);
    }
  });

  testWidgets(
    'ranking provides the entries and the Others aggregate in one semantic image',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _reading(
          view: IndicatorView.ranking,
          entries: const [
            IndicatorEntry(id: 'work', title: 'Work', value: 7),
            IndicatorEntry(value: 2),
          ],
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Work.*7.*Others.*2')),
        findsOneWidget,
      );
      semantics.dispose();
    },
  );

  for (final width in [239.0, 240.0]) {
    testWidgets(
      'progress at $width px has the right shape and the planned count',
      (tester) async {
        await _pump(
          tester,
          _reading(
            measure: IndicatorMeasure.completionRate,
            view: IndicatorView.progress,
            value: .6,
            whole: 5,
          ),
          width: width,
        );
        expect(
          find.byType(LinearProgressIndicator),
          width < 240 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(CircularProgressIndicator),
          width < 240 ? findsNothing : findsOneWidget,
        );
        expect(find.text('3 of 5 planned'), findsOneWidget);
      },
    );
  }

  final goal = (
    goal: testGoal('Read daily'),
    progress: GoalProgress(
      current: GoalPeriodResult(
        start: LocalDate(2026, 12, 20),
        end: _saturday,
        target: 3600,
        actual: 7200,
        result: GoalResult.exceeded,
      ),
    ),
  );

  testWidgets('the goals list names the result and amount of each goal', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goalsReached,
        view: IndicatorView.list,
        value: 1,
        whole: 1,
        entries: [IndicatorEntry(goal: goal)],
      ),
    );
    expect(find.text('Read daily'), findsOneWidget);
    expect(find.text('Exceeded'), findsOneWidget);
    expect(find.text('2 h of 1 h'), findsOneWidget);
    expect(find.text('200%'), findsOneWidget);
  });

  for (final pt in [false, true]) {
    testWidgets('goals with no count remain visible in the list ($pt)', (
      tester,
    ) async {
      await _pump(
        tester,
        _reading(
          measure: IndicatorMeasure.goalsReached,
          view: IndicatorView.list,
          status: IndicatorStatus.noGoals,
          entries: [IndicatorEntry(goal: goal)],
        ),
        pt: pt,
      );
      expect(find.text('Read daily'), findsOneWidget);
      expect(
        find.text(
          pt ? 'Ainda não há metas para contar.' : 'No goals to count yet.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('the goals chart announces the values of each goal', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goalsReached,
        view: IndicatorView.list,
        value: 1,
        whole: 1,
        entries: [IndicatorEntry(goal: goal)],
      ),
    );
    expect(
      find.bySemanticsLabel('Read daily, Exceeded, 2 h of 1 h, 200%'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a progress ring is announced with its values', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.completionRate,
        view: IndicatorView.progress,
        value: .6,
        whole: 5,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('60%.*3 of 5 planned'))),
      isSemantics(isImage: true),
    );
    semantics.dispose();
  });

  testWidgets('one goal uses its own dates and result', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('goal'),
        view: IndicatorView.progress,
        period: IndicatorPeriod.year,
        value: 7200,
        whole: 3600,
        goal: goal,
      ),
    );
    expect(
      find.bySemanticsLabel(
        RegExp(r'Read daily.*200%.*Dec.*20.*Dec.*26.*Exceeded'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('one goal names its unit in Portuguese', (tester) async {
    await _pump(
      tester,
      pt: true,
      _reading(
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('goal'),
        view: IndicatorView.progress,
        goal: (
          goal: testGoal('Ler', kind: GoalMeasureKind.metric, metric: 'pages'),
          progress: GoalProgress(
            current: GoalPeriodResult(
              start: LocalDate(2026, 12, 20),
              end: _saturday,
              target: 10,
              actual: 2,
              result: GoalResult.inProgress,
            ),
          ),
        ),
      ),
    );
    expect(find.text('2 de 10 páginas'), findsOneWidget);
  });

  for (final pt in [false, true]) {
    testWidgets('one rate goal shows its actual and counts ($pt)', (
      tester,
    ) async {
      final standing = (
        goal: testGoal(
          'Rate',
          kind: GoalMeasureKind.completionRate,
          target: 80,
        ),
        progress: GoalProgress(
          current: GoalPeriodResult(
            start: LocalDate(2026, 12, 20),
            end: _saturday,
            target: 80,
            actual: 60,
            planned: 5,
            completed: 3,
            result: GoalResult.inProgress,
          ),
        ),
      );
      await _pump(
        tester,
        _reading(
          measure: IndicatorMeasure.goal,
          source: const IndicatorSource.goal('goal'),
          goal: standing,
        ),
        pt: pt,
      );
      expect(find.text('60%'), findsOneWidget);
      expect(
        find.text(
          pt ? '3 de 5 planejadas, alvo 80%' : '3 of 5 planned, target 80%',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('one goal as a number shows the amount, not the percentage', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('goal'),
        value: 1,
        whole: 30,
        goal: (
          goal: testGoal(
            'Livros lidos',
            kind: GoalMeasureKind.occurrences,
            target: 30,
          ),
          progress: GoalProgress(
            current: GoalPeriodResult(
              start: LocalDate(2026, 12, 1),
              end: LocalDate(2026, 12, 31),
              target: 30,
              actual: 1,
              result: GoalResult.inProgress,
            ),
          ),
        ),
      ),
      pt: true,
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('1 de 30 ocorrências'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'^Livros lidos\. 1\. .*1 de 30')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a time goal as a number shows its duration', (tester) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('goal'),
        value: 7200,
        whole: 3600,
        goal: goal,
      ),
    );
    expect(find.text('2 h'), findsOneWidget);
    expect(find.text('2 h of 1 h'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('a goal without a current period shows no number', (
    tester,
  ) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.goal,
        source: const IndicatorSource.goal('goal'),
        goal: (goal: goal.goal, progress: GoalProgress()),
      ),
    );
    expect(find.text('0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (measure, status, message) in [
    (
      IndicatorMeasure.completionRate,
      IndicatorStatus.nothingPlanned,
      'Nothing planned in this period.',
    ),
    (
      IndicatorMeasure.goalsReached,
      IndicatorStatus.noGoals,
      'No active goals yet.',
    ),
  ]) {
    testWidgets('$status shows words instead of a number', (tester) async {
      await _pump(tester, _reading(measure: measure, status: status));
      expect(find.text(message), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('0%'), findsNothing);
    });
  }

  testWidgets('zero is displayed as a number', (tester) async {
    await _pump(tester, _reading(value: 0, previous: 12), width: 180, scale: 2);
    expect(find.text('0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing source offers the edit and remove callbacks', (
    tester,
  ) async {
    final pressed = <String>[];
    await _pump(
      tester,
      _reading(
        source: const IndicatorSource.task('gone'),
        status: IndicatorStatus.sourceMissing,
      ),
      actions: IndicatorTileActions(
        onEdit: () => pressed.add('edit'),
        onRemove: () => pressed.add('remove'),
      ),
    );
    expect(find.text('This task no longer exists.'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.tap(find.text('Remove'));
    expect(pressed, ['edit', 'remove']);
  });

  testWidgets('the panel menu forwards removing an indicator', (tester) async {
    var removed = false;
    await _pump(
      tester,
      _reading(value: 0),
      actions: IndicatorTileActions(onRemove: () => removed = true),
    );
    await tester.tap(find.byTooltip('Indicator options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from panel'));
    await tester.pumpAndSettle();
    expect(removed, isTrue);
  });

  testWidgets('a read-only tile has no edit controls', (tester) async {
    await _pump(
      tester,
      _reading(status: IndicatorStatus.sourceMissing),
      width: 240,
      scale: 2,
    );
    expect(find.byTooltip('Indicator options'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final view in [IndicatorView.number, IndicatorView.progress]) {
    testWidgets('a long $view figure shrinks to stay on one line', (
      tester,
    ) async {
      final reading = view == IndicatorView.number
          ? _reading(measure: IndicatorMeasure.trackedTime, value: 15600)
          : _reading(
              measure: IndicatorMeasure.goalsReached,
              view: view,
              value: 1234,
              whole: 5678,
            );
      await _pump(tester, reading, width: 150, scale: 2);
      final figure = find.text(
        view == IndicatorView.number ? '4 h 20 min' : '1,234 of 5,678',
      );
      final paragraph = tester.renderObject<RenderParagraph>(figure);
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
          )
          .map((box) => box.top)
          .toSet();
      expect(lines, hasLength(1));
      expect(
        tester.getRect(figure).right,
        lessThanOrEqualTo(tester.getRect(find.byType(IndicatorTile)).right),
      );
    });
  }

  for (final (pt, message) in [
    (false, 'This field is no longer recorded.'),
    (true, 'Este campo não é mais registrado.'),
  ]) {
    testWidgets('a removed field is said beside its value, pt: $pt', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final pressed = <String>[];
      await _pump(
        tester,
        _reading(value: 20, fieldRemoved: true),
        pt: pt,
        actions: IndicatorTileActions(
          onEdit: () => pressed.add('edit'),
          onRemove: () => pressed.add('remove'),
        ),
      );
      expect(find.text('20'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('20.*$message')), findsOneWidget);
      await tester.tap(find.text(pt ? 'Editar' : 'Edit'));
      await tester.tap(find.text(pt ? 'Remover' : 'Remove'));
      expect(pressed, ['edit', 'remove']);
      semantics.dispose();
    });
  }

  testWidgets('a removed field fits a narrow read-only tile', (tester) async {
    await _pump(
      tester,
      _reading(value: 20, fieldRemoved: true),
      width: 150,
      scale: 2,
    );
    expect(find.text('This field is no longer recorded.'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tasks completed early for a later day show their bar', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _reading(
        view: IndicatorView.overTime,
        today: LocalDate(2026, 12, 22),
        value: 7,
        parts: [3, 0, 0, 0, 4, 0, 0],
      ),
    );
    final thursday = find.byType(Tooltip).at(4);
    expect(
      find.descendant(of: thursday, matching: find.byType(DecoratedBox)),
      findsOneWidget,
    );
    expect(
      tester.widget<Tooltip>(thursday).message,
      endsWith('December 24, 2026: 4'),
    );
    expect(find.text('4'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(r'December 23, 2026: Upcoming.*December 24, 2026: 4'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a completion rate short of all is rounded down', (tester) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.completionRate,
        value: 249 / 250,
        previous: .29,
        whole: 250,
      ),
    );
    expect(find.text('99%'), findsOneWidget);
    expect(find.text('29% at this point last week'), findsOneWidget);
  });

  IndicatorReading rateBars({IndicatorPeriod period = IndicatorPeriod.week}) =>
      _reading(
        measure: IndicatorMeasure.completionRate,
        view: IndicatorView.overTime,
        period: period,
        // Tuesday: Sunday had no plans and the later days are still to come.
        today: LocalDate(2026, 12, 22),
        value: 2 / 8,
        whole: 8,
        parts: period == IndicatorPeriod.day
            ? const []
            : [null, .5, 0, null, null, null, null],
        partWholes: period == IndicatorPeriod.day
            ? const []
            : [0, 4, 4, 0, 0, 0, 0],
      );

  Finder barOf(int index) => find.descendant(
    of: find.byType(Tooltip).at(index),
    matching: find.byType(DecoratedBox),
  );

  testWidgets('completion rate bars have a fixed scale to 100%', (
    tester,
  ) async {
    await _pump(tester, rateBars());
    expect(tester.getSize(barOf(1)).height, 64);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('2 of 8 planned'), findsOneWidget);
    // The largest and the current part carry their rate.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('a rate at zero differs from nothing planned and later days', (
    tester,
  ) async {
    await _pump(tester, rateBars());
    expect(barOf(0), findsNothing);
    expect(barOf(3), findsNothing);
    expect(tester.getSize(barOf(2)).height, 2);
    final mark = tester.widget<DecoratedBox>(barOf(2)).decoration;
    expect(
      (mark as BoxDecoration).color,
      ActivityPalette.of(tester.element(barOf(2))).outline,
    );
  });

  for (final (pt, messages) in [
    (
      false,
      [
        'Sunday, December 20, 2026: Nothing planned',
        'Monday, December 21, 2026: 50%, 2 of 4 planned',
        'Tuesday, December 22, 2026: 0%, 0 of 4 planned',
        'Wednesday, December 23, 2026: Upcoming',
      ],
    ),
    (
      true,
      [
        'domingo, 20 de dezembro de 2026: Nada planejado',
        'segunda-feira, 21 de dezembro de 2026: 50%, 2 de 4 planejadas',
        'terça-feira, 22 de dezembro de 2026: 0%, 0 de 4 planejadas',
        'quarta-feira, 23 de dezembro de 2026: Ainda por vir',
      ],
    ),
  ]) {
    testWidgets('each part of a completion rate is described ($pt)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, rateBars(), pt: pt);
      for (final (index, message) in messages.indexed) {
        expect(
          tester.widget<Tooltip>(find.byType(Tooltip).at(index)).message,
          message,
        );
      }
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(messages.join('; ')))),
        findsOneWidget,
      );
      semantics.dispose();
    });
  }

  testWidgets('a completion rate viewed by day is only its number', (
    tester,
  ) async {
    await _pump(tester, rateBars(period: IndicatorPeriod.day));
    expect(find.byType(Tooltip), findsNothing);
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('no time reads as zero minutes', (tester) async {
    await _pump(
      tester,
      _reading(
        measure: IndicatorMeasure.trackedTime,
        period: IndicatorPeriod.quarter,
        value: 0,
        previous: 0,
      ),
    );
    expect(find.text('0 min'), findsOneWidget);
    expect(find.text('0 min at this point last quarter'), findsOneWidget);
  });

  // A narrow year labels every third month, so only its first bar has one.
  for (final (period, width, ends) in [
    (IndicatorPeriod.month, 1000.0, {0: '1', 28: '29'}),
    (IndicatorPeriod.quarter, 1000.0, {0: 'Oct 1', 12: 'Dec 20'}),
    (IndicatorPeriod.year, 600.0, {0: 'Jan'}),
  ]) {
    testWidgets('$period end axis labels are centered under their bars', (
      tester,
    ) async {
      // Wide enough for the text of each label to fit around its bar.
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final today = LocalDate(2026, 12, 31);
      await _pump(
        tester,
        _reading(
          view: IndicatorView.overTime,
          period: period,
          today: today,
          value: 42,
          parts: List.filled(IndicatorSpan(period, today).parts.length, 2),
        ),
        width: width,
      );
      for (final MapEntry(key: index, value: label) in ends.entries) {
        final bar = find.descendant(
          of: find.byType(Tooltip).at(index),
          matching: find.byType(DecoratedBox),
        );
        expect(
          tester.getCenter(find.text(label)).dx,
          closeTo(tester.getCenter(bar).dx, .01),
          reason: label,
        );
      }
    });
  }

  group('one goal over time', () {
    final periods = [
      _week(3, actual: 90),
      _week(2, actual: 10, result: GoalResult.onBreak),
      _week(1, actual: 0, target: 150),
      _week(0, actual: 40, target: 150, result: GoalResult.inProgress),
    ];

    testWidgets('gives each period, amount, target and result as text', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _overTime(periods));
      expect(_words(tester), [
        'Nov 29, 2026 – Dec 5, 2026: 90 of 100 sessions, 90%, Needs attention',
        'Dec 6, 2026 – Dec 12, 2026: Break',
        'Dec 13, 2026 – Dec 19, 2026: 0 of 150 sessions, 0%, Needs attention',
        'Dec 20, 2026 – Dec 26, 2026: 40 of 150 sessions, 26%, In progress',
      ]);
      expect(find.bySemanticsLabel(_words(tester).join('; ')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('speaks Portuguese', (tester) async {
      await _pump(tester, _overTime(periods), pt: true);
      expect(_words(tester)[1], endsWith(': Folga'));
      expect(
        _words(tester).last,
        endsWith(': 40 de 150 sessões, 26%, Em andamento'),
      );
      expect(find.text('Alvo'), findsOneWidget);
      expect(find.text('Folga'), findsOneWidget);
      expect(find.text('Em andamento'), findsWidgets);
    });

    testWidgets('marks each target across its place, on one scale', (
      tester,
    ) async {
      await _pump(tester, _overTime(periods));
      final baseline = tester.getRect(_bar(0)).bottom;
      double height(Finder bar) => tester.getSize(bar).height;
      double level(int index) =>
          baseline - tester.getRect(_target(index)).center.dy;
      expect(level(0), closeTo(height(_bar(0)) * 100 / 90, 1));
      expect(level(2), closeTo(height(_bar(0)) * 150 / 90, 1));
      expect(level(3), closeTo(level(2), .01));
      expect(height(_bar(3)), closeTo(height(_bar(0)) * 40 / 90, .01));
      expect(
        tester.getSize(_target(0)).width,
        greaterThan(tester.getSize(_bar(0)).width),
      );
      expect(find.text('Target'), findsOneWidget);
    });

    testWidgets('a break has no bar and is named, and zero keeps its mark', (
      tester,
    ) async {
      await _pump(tester, _overTime(periods));
      expect(_bar(1), findsNothing);
      expect(_target(1), findsNothing);
      expect(find.text('Break'), findsOneWidget);
      expect(tester.getSize(_bar(2)).height, 2);
    });

    testWidgets('names the current period as in progress under it', (
      tester,
    ) async {
      await _pump(
        tester,
        _overTime([
          _week(1, actual: 90),
          _week(0, actual: 120, result: GoalResult.exceeded),
        ]),
      );
      expect(_words(tester).last, endsWith('Exceeded, In progress'));
      expect(
        tester.getCenter(find.text('In progress')).dx,
        greaterThan(tester.getCenter(find.byType(Tooltip).first).dx),
      );
    });

    testWidgets('a period without target or reading says so', (tester) async {
      await _pump(
        tester,
        _overTime(kind: GoalMeasureKind.level, [
          _week(2, actual: 82, target: null, result: null, isLevel: true),
          _week(1, target: 80, result: null, isLevel: true),
          _week(0, target: null, result: GoalResult.inProgress, isLevel: true),
        ]),
      );
      expect(_words(tester), [
        endsWith(': 82 kg, No target set'),
        endsWith(': No reading in this period, Target: at least 80 kg'),
        endsWith(': No reading in this period, In progress'),
      ]);
      expect(_target(0), findsNothing);
      expect(_target(1), findsOneWidget);
      expect(_bar(1), findsNothing);
      expect(_bar(2), findsNothing);
      // Also under a current period without a bar.
      expect(
        find.descendant(
          of: find.byType(IndicatorChart),
          matching: find.text('In progress'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a level shows its readings against its target', (
      tester,
    ) async {
      await _pump(
        tester,
        _overTime(
          kind: GoalMeasureKind.level,
          direction: GoalDirection.atMost,
          [
            _week(1, actual: 79, target: 78, isLevel: true),
            _week(
              0,
              actual: 78,
              target: 78,
              result: GoalResult.met,
              isLevel: true,
            ),
          ],
        ),
      );
      expect(_words(tester), [
        endsWith(': 79 kg, target 78 kg at most, Needs attention'),
        endsWith(': 78 kg, target 78 kg at most, Met, In progress'),
      ]);
      expect(_bar(0), findsOneWidget);
      expect(_target(1), findsOneWidget);
      expect(find.text('Target'), findsOneWidget);
      expect(find.text('Limit'), findsNothing);
      // The figure, and the same reading above its bar.
      expect(find.text('78 kg'), findsNWidgets(2));
    });

    testWidgets('no target draws no line and no legend', (tester) async {
      await _pump(
        tester,
        _overTime([_week(0, actual: 3, target: null, result: null)]),
      );
      expect(_target(0), findsNothing);
      expect(find.text('Target'), findsNothing);
    });

    testWidgets('a limit is the line, and a rate goes to 100%', (tester) async {
      await _pump(
        tester,
        _overTime(direction: GoalDirection.atMost, [
          _week(0, actual: 3, target: 5, result: null, isLimit: true),
        ]),
      );
      expect(find.text('Limit'), findsOneWidget);
      expect(_words(tester).single, contains('3 of at most 5 sessions'));

      await _pump(
        tester,
        _overTime(kind: GoalMeasureKind.completionRate, [
          _week(1, actual: 60, target: 80, planned: 5, completed: 3),
          _week(0, target: 80, planned: 0, completed: 0, result: null),
        ]),
      );
      expect(_words(tester), [
        endsWith(': 3 of 5 planned, target 80%, 60%, Needs attention'),
        endsWith(': Nothing planned in this period, Target: 80%, In progress'),
      ]);
      final baseline = tester.getRect(_bar(0)).bottom;
      expect(
        tester.getSize(_bar(0)).height /
            (baseline - tester.getRect(_target(0)).center.dy),
        closeTo(60 / 80, .01),
      );
    });

    testWidgets('a goal that has not begun shows no chart', (tester) async {
      await _pump(
        tester,
        _reading(
          measure: IndicatorMeasure.goal,
          source: const IndicatorSource.goal('goal'),
          view: IndicatorView.overTime,
          goal: (goal: goal.goal, progress: GoalProgress()),
        ),
      );
      expect(find.byType(Tooltip), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('periods with nothing to scale are still named', (
      tester,
    ) async {
      await _pump(
        tester,
        _overTime([
          _week(1, result: GoalResult.onBreak),
          _week(0, result: GoalResult.onBreak),
        ]),
      );
      expect(
        find.descendant(of: find.byType(Tooltip), matching: find.text('Break')),
        findsNWidgets(2),
      );
      expect(find.text('In progress'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a figure stays above the bars it reaches over', (
      tester,
    ) async {
      await _pump(
        tester,
        _overTime(kind: GoalMeasureKind.time, [
          for (var i = 11; i > 1; i--) _week(i, actual: 60, target: null),
          _week(1, actual: 12000, target: null),
          _week(0, actual: 4200, target: null),
        ]),
      );
      final figure = tester.getRect(find.text('1 h 10 min').last);
      expect(figure.overlaps(tester.getRect(_bar(10))), isFalse);
    });

    testWidgets('says nothing of what was expected by now', (tester) async {
      final reading = _overTime(periods);
      await _pump(
        tester,
        _reading(
          measure: IndicatorMeasure.goal,
          source: const IndicatorSource.goal('Run'),
          view: IndicatorView.overTime,
          periods: periods,
          goal: (
            goal: reading.goal!.goal,
            progress: GoalProgress(current: periods.last, expected: 12),
          ),
        ),
      );
      expect(find.textContaining('Expected'), findsNothing);
    });

    testWidgets('thins the axis labels when there is no room', (tester) async {
      final many = [for (var i = 11; i >= 0; i--) _week(i, actual: 10)];
      await _pump(tester, _overTime(many), width: 320, scale: 2);
      expect(find.text('Dec 20'), findsOneWidget);
      expect(find.text('Dec 13'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  for (final view in [IndicatorView.number, IndicatorView.progress]) {
    for (final (pt, sentence) in [
      (false, 'Expected by now: 12 sessions'),
      (true, 'Esperado até agora: 12 sessões'),
    ]) {
      testWidgets('one goal says what was expected by now ($view, $pt)', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        IndicatorReading reading(double? expected) => _reading(
          measure: IndicatorMeasure.goal,
          source: const IndicatorSource.goal('goal'),
          view: view,
          goal: (
            goal: testGoal(
              'Run',
              kind: GoalMeasureKind.sessions,
              cadence: GoalCadence.year,
              target: 30,
            ),
            progress: GoalProgress(
              current: GoalPeriodResult(
                start: LocalDate(2026, 1, 1),
                end: LocalDate(2026, 12, 31),
                target: 30,
                actual: 10,
                result: GoalResult.inProgress,
              ),
              expected: expected,
            ),
          ),
        );
        await _pump(tester, reading(12), pt: pt);
        expect(find.text(sentence), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(sentence)), findsOneWidget);
        await _pump(tester, reading(null), pt: pt);
        expect(find.textContaining(sentence.split(':').first), findsNothing);
        semantics.dispose();
      });
    }
  }

  test('a completion rate is the whole percent of done out of planned', () {
    const strings = IndicatorStrings(
      ProgressStrings(false, DefaultMaterialLocalizations()),
    );
    final reading = _reading(measure: IndicatorMeasure.completionRate);
    final wrong = [
      for (var planned = 1; planned <= 400; planned++)
        for (var done = 0; done <= planned; done++)
          if (strings.amount(reading, done / planned) !=
              '${done * 100 ~/ planned}%')
            '$done of $planned',
    ];
    expect(wrong, isEmpty);
  });
}
