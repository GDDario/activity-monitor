import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/ui/indicators/views/indicator_detail_view.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';

import '../desktop/fit_helpers.dart';
import '../desktop/fonts.dart';
import '../desktop/wide_app.dart';
import '../helpers/fake_goal_sources.dart';
import '../helpers/indicator_activity.dart';
import '../helpers/indicator_panel_fixture.dart';

/// Two looks a size, each pair having both languages and both themes. Text is
/// doubled in both languages where there is the least room.
const _cases = [
  (size: Size(320, 640), pt: false, dark: false, scale: 2.0),
  (size: Size(320, 640), pt: false, dark: true, scale: 2.0),
  (size: Size(320, 640), pt: true, dark: false, scale: 2.0),
  (size: Size(320, 640), pt: true, dark: true, scale: 2.0),
  (size: Size(390, 844), pt: false, dark: true, scale: 1.0),
  (size: Size(390, 844), pt: false, dark: false, scale: 1.0),
  (size: Size(390, 844), pt: true, dark: false, scale: 2.0),
  (size: Size(390, 844), pt: true, dark: true, scale: 2.0),
  (size: Size(840, 600), pt: false, dark: false, scale: 2.0),
  (size: Size(840, 600), pt: false, dark: true, scale: 2.0),
  (size: Size(840, 600), pt: true, dark: false, scale: 2.0),
  (size: Size(840, 600), pt: true, dark: true, scale: 2.0),
  (size: Size(1280, 720), pt: false, dark: true, scale: 2.0),
  (size: Size(1280, 720), pt: false, dark: false, scale: 2.0),
  (size: Size(1280, 720), pt: true, dark: true, scale: 2.0),
  (size: Size(1280, 720), pt: true, dark: false, scale: 1.0),
  (size: Size(1920, 1080), pt: false, dark: false, scale: 1.0),
  (size: Size(1920, 1080), pt: false, dark: true, scale: 1.0),
  (size: Size(1920, 1080), pt: true, dark: false, scale: 2.0),
  (size: Size(1920, 1080), pt: true, dark: true, scale: 2.0),
];

/// As long as a name may be.
const _long = 'A long name of sixty characters that has to wrap to be read';

Indicator _indicator(
  String id,
  IndicatorMeasure measure,
  IndicatorView view, {
  IndicatorPeriod? period,
  IndicatorSource source = const IndicatorSource.everything(),
}) => Indicator(
  id: id,
  measure: measure,
  view: view,
  source: source,
  period: period,
  wide: requiresWideIndicator(view),
  name: '$id: $_long'.substring(0, 60),
);

const _repeating = [
  GoalCadence.week,
  GoalCadence.month,
  GoalCadence.quarter,
  GoalCadence.year,
];

/// Every tile with [_openAndOverdue], its identity saying what it shows. A panel
/// holds no more than one of the two lists.
final _everyKind = [
  _indicator('number', IndicatorMeasure.trackedTime, IndicatorView.number),
  for (final period in IndicatorPeriod.values.skip(1))
    _indicator(
      'bars by ${period.name}',
      IndicatorMeasure.trackedTime,
      IndicatorView.overTime,
      period: period,
    ),
  _indicator('ranking', IndicatorMeasure.trackedTime, IndicatorView.ranking),
  for (final period in IndicatorPeriod.values.skip(1))
    _indicator(
      'rate bars by ${period.name}',
      IndicatorMeasure.completionRate,
      IndicatorView.overTime,
      period: period,
    ),
  _indicator('rate', IndicatorMeasure.completionRate, IndicatorView.progress),
  _indicator('reached', IndicatorMeasure.goalsReached, IndicatorView.progress),
  _indicator(
    'one goal',
    IndicatorMeasure.goal,
    IndicatorView.progress,
    source: const IndicatorSource.goal('weekly'),
  ),
  _indicator(
    'one goal as a number',
    IndicatorMeasure.goal,
    IndicatorView.number,
    source: const IndicatorSource.goal('weekly'),
  ),
  _indicator(
    'rate goal',
    IndicatorMeasure.goal,
    IndicatorView.number,
    source: const IndicatorSource.goal('rate'),
  ),
  _indicator(
    'empty rate goal',
    IndicatorMeasure.goal,
    IndicatorView.progress,
    source: const IndicatorSource.goal('empty-rate'),
  ),
  for (final cadence in _repeating)
    _indicator(
      'goal by ${cadence.name}',
      IndicatorMeasure.goal,
      IndicatorView.overTime,
      source: const IndicatorSource.goal('weekly'),
    ),
  _indicator('list', IndicatorMeasure.goalsReached, IndicatorView.list),
  _indicator(
    'nothing planned',
    IndicatorMeasure.completionRate,
    IndicatorView.number,
  ),
  _indicator('no goals', IndicatorMeasure.goalsReached, IndicatorView.number),
  _indicator(
    'missing source',
    IndicatorMeasure.completedTasks,
    IndicatorView.number,
    source: const IndicatorSource.task('gone'),
  ),
];

final _openAndOverdue = [
  _indicator('open list', IndicatorMeasure.openTasks, IndicatorView.list),
  _indicator(
    'open by quarter',
    IndicatorMeasure.openTasks,
    IndicatorView.number,
    period: IndicatorPeriod.quarter,
  ),
  _indicator('overdue list', IndicatorMeasure.overdueTasks, IndicatorView.list),
  _indicator('open empty', IndicatorMeasure.openTasks, IndicatorView.number),
  _indicator(
    'overdue empty',
    IndicatorMeasure.overdueTasks,
    IndicatorView.number,
  ),
  _indicator('open ranking', IndicatorMeasure.openTasks, IndicatorView.ranking),
  _indicator(
    'overdue ranking',
    IndicatorMeasure.overdueTasks,
    IndicatorView.ranking,
  ),
];

GoalStanding _standing(IndicatorSpan span) => (
  goal: testGoal(_long, target: 360000),
  progress: GoalProgress(
    expected: 301200,
    current: GoalPeriodResult(
      start: span.range.start,
      end: span.range.end,
      target: 360000,
      actual: 265800,
      result: GoalResult.inProgress,
    ),
  ),
);

final _details = [
  _indicator(
    'occurrences',
    IndicatorMeasure.completionRate,
    IndicatorView.progress,
  ),
  _indicator('days', IndicatorMeasure.activeDays, IndicatorView.number),
  _indicator('goals', IndicatorMeasure.goalsReached, IndicatorView.number),
  _indicator('empty', IndicatorMeasure.sessions, IndicatorView.number),
];

/// Rows of every kind, with the longest names and figures.
IndicatorReading _detail(IndicatorCalculation input) {
  final indicator = input.indicators.single;
  final span = IndicatorSpan(input.viewed, input.today, isPast: input.isPast);
  final days = [for (var i = 0; i < 4; i++) input.today.addDays(-i)];
  return IndicatorReading(
    indicator: indicator,
    span: span,
    value: indicator.id == 'empty' ? 0 : .5,
    whole: 24000,
    rows: switch (indicator.id) {
      'occurrences' => [
        for (final state in IndicatorOccurrenceState.values)
          IndicatorOccurrenceRow(
            taskId: state.name,
            title: _long,
            date: input.today,
            scheduledDate: input.today,
            state: state,
          ),
      ],
      'days' => [
        for (var i = 0; i < 3; i++)
          IndicatorTaskRow(
            taskId: '$i',
            title: _long,
            amount: days.length.toDouble(),
            days: days,
          ),
      ],
      'goals' => [
        IndicatorGoalRow(_standing(span), counted: false, reached: false),
      ],
      _ => const [],
    },
  );
}

/// Twelve periods of [cadence] with long figures, a break and no reading.
IndicatorReading _goalOverTime(
  Indicator indicator,
  IndicatorSpan span,
  GoalCadence cadence,
) {
  var period = GoalPeriod.containing(cadence, span.elapsed.end);
  final periods = <GoalPeriodResult>[];
  for (var i = 0; i < 12; i++) {
    periods.insert(
      0,
      GoalPeriodResult(
        start: period.range.start,
        end: period.range.end,
        target: 360000,
        actual: i % 4 == 1 ? null : 265800.0 + i * 3600,
        result: i % 4 == 2 ? GoalResult.onBreak : GoalResult.inProgress,
      ),
    );
    period = period.previous;
  }
  return IndicatorReading(
    indicator: indicator,
    span: span,
    value: periods.last.actual,
    goal: (
      goal: testGoal(_long, cadence: cadence, target: 360000),
      progress: GoalProgress(
        current: periods.last,
        history: periods.sublist(0, 11),
      ),
    ),
    periods: periods,
  );
}

/// Opens the details of each indicator and reads them to their end.
Future<void> _openDetails(
  WidgetTester tester,
  FitConfig c,
  String id, {
  bool fails = false,
}) async {
  final app = await _open(tester, c, [
    _details.singleWhere((indicator) => indicator.id == id),
  ]);
  final tile = find.byKey(ValueKey(id));
  await tester.scrollUntilVisible(
    tile,
    250,
    scrollable: find
        .descendant(
          of: find.byKey(const PageStorageKey('indicators-panel')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tapAt(tester.getTopLeft(tile) + const Offset(30, 24));
  await tester.pumpAndSettle();
  final details = find.byType(IndicatorDetailView);
  expect(details, findsOneWidget);
  _expectReadable(tester);
  if (fails) {
    app.panels.failure = 'storageUnavailable';
    app.panels.changed.add('panel');
    await tester.pumpAndSettle();
    await reach(tester, [
      find.descendant(
        of: details,
        matching: find.text(inLanguage(c, 'Try again', 'Tentar novamente')),
      ),
    ]);
  }
  final list = find
      .descendant(of: details, matching: find.byType(Scrollable))
      .first;
  final position = tester.state<ScrollableState>(list).position;
  // Read page by page, as the rows are built.
  while (position.pixels < position.maxScrollExtent) {
    position.jumpTo(position.pixels + position.viewportDimension);
    await tester.pumpAndSettle();
    _expectReadable(tester);
  }
  await reach(tester, [find.byTooltip(inLanguage(c, 'Close', 'Fechar'))]);
}

Future<List<IndicatorReading>> _readings(IndicatorCalculation input) async {
  if (input.detailed) return [_detail(input)];
  final examples = await examplePanelReadings(input);
  return [
    for (final (index, indicator) in input.indicators.indexed)
      _reading(input, indicator) ?? examples[index],
  ];
}

/// Large figures and each status; `null` leaves the example's reading.
IndicatorReading? _reading(IndicatorCalculation input, Indicator indicator) {
  final span = IndicatorSpan(
    indicator.period ?? input.viewed,
    input.today,
    isPast: input.isPast,
  );
  IndicatorReading reading({
    double? value,
    double? whole,
    List<double?> parts = const [],
    List<double> partWholes = const [],
    List<IndicatorEntry> entries = const [],
    IndicatorStatus status = IndicatorStatus.ready,
    GoalStanding? goal,
  }) => IndicatorReading(
    indicator: indicator,
    span: span,
    value: value,
    previous: value,
    whole: whole,
    parts: parts,
    partWholes: partWholes,
    entries: entries,
    status: status,
    goal: goal,
  );
  return switch (indicator.id) {
    'number' => reading(value: 4452000),
    'ranking' => reading(
      value: 90000,
      entries: const [
        IndicatorEntry(title: _long, value: 45600),
        IndicatorEntry(title: 'Work', value: 22000, builtinTitle: true),
        IndicatorEntry(title: 'Study', value: 15600, builtinTitle: true),
        IndicatorEntry(value: 6800),
      ],
    ),
    'one goal' => reading(goal: _standing(span)),
    final id when id.startsWith('goal by') => _goalOverTime(
      indicator,
      span,
      _repeating.byName(id.split(' ').last),
    ),
    'rate goal' || 'empty rate goal' => reading(
      goal: (
        goal: testGoal(
          'rate',
          kind: GoalMeasureKind.completionRate,
          target: 80,
        ),
        progress: GoalProgress(
          current: GoalPeriodResult(
            start: span.range.start,
            end: span.range.end,
            target: 80,
            actual: indicator.id == 'rate goal' ? 60 : null,
            planned: indicator.id == 'rate goal' ? 5 : 0,
            completed: indicator.id == 'rate goal' ? 3 : 0,
            result: GoalResult.inProgress,
          ),
        ),
      ),
    ),
    'nothing planned' => reading(status: IndicatorStatus.nothingPlanned),
    'no goals' => reading(status: IndicatorStatus.noGoals),
    'overdue empty' => reading(value: 0),
    'open empty' => reading(value: 0),
    'open by quarter' => reading(value: 12),
    'open list' => reading(
      value: 7,
      entries: [
        for (var i = 0; i < 5; i++)
          IndicatorEntry(title: _long, date: input.today),
      ],
    ),
    'overdue list' => reading(
      value: 7,
      entries: [
        for (var i = 0; i < 5; i++)
          IndicatorEntry(title: _long, date: input.today),
      ],
    ),
    'open ranking' => reading(
      value: 2,
      entries: const [IndicatorEntry(title: _long, value: 2)],
    ),
    'overdue ranking' => reading(
      value: 2,
      entries: const [IndicatorEntry(title: _long, value: 2)],
    ),
    'missing source' => reading(status: IndicatorStatus.sourceMissing),
    final id when id.startsWith('rate bars') => reading(
      value: 1,
      whole: 24000,
      // Nothing planned, zero, half and all, in turn.
      parts: List.generate(
        span.parts.length,
        (i) => [null, .0, .5, 1.0][i % 4],
      ),
      partWholes: List.generate(
        span.parts.length,
        (i) => i % 4 == 0 ? 0 : 24000,
      ),
    ),
    final id when id.startsWith('bars') => reading(
      value: 4452000,
      parts: List.generate(span.parts.length, (i) => 15600.0 * (i % 5)),
    ),
    _ => null,
  };
}

/// As long as a tag name may be.
const _longTag = 'A tag name as long as it may be.';

/// Tiles over a tag, named automatically, and their editor with the menu of
/// sources open.
Future<void> _tags(WidgetTester tester, FitConfig c) async {
  _reduceMotion(tester);
  final logs = ActivityLogs();
  final app = WideApp()..tracking = logs;
  logs
    ..addTask(app.tasks, _long, days: [16, 17], completed: {16})
    ..tagNames['t'] = _longTag
    ..taskTags[_long] = {'t'};
  app.panels.items.add(
    IndicatorPanel(
      id: 'panel',
      name: 'Panel',
      period: IndicatorPeriod.week,
      indicators: [
        for (final (id, view, tag) in [
          ('number', IndicatorView.number, 't'),
          ('ranking', IndicatorView.ranking, 't'),
          ('list', IndicatorView.list, 't'),
          ('gone', IndicatorView.number, 'gone'),
        ])
          Indicator(
            id: id,
            measure: IndicatorMeasure.openTasks,
            source: IndicatorSource.tag(tag),
            view: view,
            wide: requiresWideIndicator(view),
          ),
      ],
    ),
  );
  await app.pump(tester, size: c.size, pt: c.pt, dark: c.dark, scale: c.scale);
  await app.go(tester, '/indicators');
  final list = find
      .descendant(
        of: find.byKey(const PageStorageKey('indicators-panel')),
        matching: find.byType(Scrollable),
      )
      .first;
  for (final id in ['number', 'ranking', 'list', 'gone']) {
    await tester.scrollUntilVisible(
      find.byKey(ValueKey(id)),
      250,
      scrollable: list,
    );
    await tester.ensureVisible(find.byKey(ValueKey(id)));
    await tester.pumpAndSettle();
    _expectReadable(tester);
  }
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await tester.pumpAndSettle();
  await tapVisible(
    tester,
    find.descendant(
      of: find.byKey(const ValueKey('number')),
      matching: find.byTooltip(
        inLanguage(c, 'Indicator options', 'Opções do indicador'),
      ),
    ),
  );
  await tapVisible(
    tester,
    find.text(inLanguage(c, 'Edit indicator', 'Editar indicador')),
  );
  _expectReadable(tester);
  await tapVisible(
    tester,
    _inDialog(
      find.text(inLanguage(c, 'Tag: $_longTag', 'Marcador: $_longTag')),
    ),
  );
  _expectReadable(tester);
}

WideApp _app(List<Indicator>? indicators) {
  final app = WideApp()..indicatorCalculator = _readings;
  app.goals.goals.add(testGoal(_long));
  if (indicators != null) {
    app.panels.items.add(
      IndicatorPanel(
        id: 'panel',
        name: _long,
        period: IndicatorPeriod.week,
        indicators: indicators,
      ),
    );
  }
  return app;
}

Future<WideApp> _open(
  WidgetTester tester,
  FitConfig c, [
  List<Indicator>? indicators,
]) async {
  _reduceMotion(tester);
  final app = _app(indicators);
  await app.pump(tester, size: c.size, pt: c.pt, dark: c.dark, scale: c.scale);
  await app.go(tester, '/indicators');
  return app;
}

/// No text is truncated, clipped or broken in the middle of a word.
void _expectReadable(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    final text = paragraph.text.toPlainText();
    expect(paragraph.didExceedMaxLines, isFalse, reason: 'truncated: $text');
    expect(
      paragraph.size.height + .5,
      greaterThanOrEqualTo(
        paragraph.getMaxIntrinsicHeight(paragraph.size.width),
      ),
      reason: 'clipped: $text',
    );
    for (final word in RegExp(r'[^\s\-–/￼]+').allMatches(text)) {
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(
        lines.length,
        lessThan(2),
        reason: 'broken word "${word[0]}" of: $text',
      );
    }
  }
}

bool _compact(FitConfig c) => c.size.width < 840;

/// Chooses [en] in the panel's menu, or its button where wide windows have one.
Future<void> _panelAction(
  WidgetTester tester,
  FitConfig c,
  String en,
  String pt,
) async {
  final label = inLanguage(c, en, pt);
  if (_compact(c) || en == 'Delete panel') {
    await tapVisible(
      tester,
      find.byTooltip(inLanguage(c, 'Panel options', 'Opções do painel')),
    );
    await tapVisible(tester, find.text(label));
  } else {
    await tapVisible(tester, buttonLabelled(label));
  }
}

Finder _inDialog(Finder matching) =>
    find.descendant(of: find.byType(Dialog).last, matching: matching);

/// The sidebar's moving plant would keep `pumpAndSettle` going: every step would
/// be slow, and the undo offer would expire.
void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// Scrolls to each of [indicators] on the open panel, and gives what scrolls.
Future<Finder> _readEveryTile(
  WidgetTester tester,
  List<Indicator> indicators,
) async {
  _expectReadable(tester);
  final list = find
      .descendant(
        of: find.byKey(const PageStorageKey('indicators-panel')),
        matching: find.byType(Scrollable),
      )
      .first;
  for (final indicator in indicators) {
    final title = find.text(indicator.name!);
    await tester.scrollUntilVisible(title, 250, scrollable: list);
    await reach(tester, [title]);
    _expectReadable(tester);
  }
  return list;
}

/// Opens a panel made from the template [key], calculated as the application
/// does, and scrolls through it.
Future<void> _readTemplatePanel(
  WidgetTester tester,
  FitConfig c,
  String key,
) async {
  _reduceMotion(tester);
  final template = panelTemplate(key);
  var id = 0;
  final app = WideApp()
    ..panels.items.add(
      IndicatorPanel(
        id: 'panel',
        name: _long,
        period: template.period,
        indicators: template.buildIndicators(() => '${id++}'),
      ),
    );
  await app.pump(tester, size: c.size, pt: c.pt, dark: c.dark, scale: c.scale);
  await app.go(tester, '/indicators');
  _expectReadable(tester);
  final list = find
      .descendant(
        of: find.byKey(const PageStorageKey('indicators-panel')),
        matching: find.byType(Scrollable),
      )
      .first;
  final position = tester.state<ScrollableState>(list).position;
  while (position.extentAfter > 0) {
    position.jumpTo((position.pixels + 250).clamp(0, position.maxScrollExtent));
    await tester.pumpAndSettle();
    _expectReadable(tester);
  }
}

Future<void> _display(
  WidgetTester tester,
  FitConfig c,
  List<Indicator> indicators,
) async {
  await _open(tester, c, indicators);
  await tapVisible(tester, find.byKey(const ValueKey('display-indicators')));
  _expectReadable(tester);
  final close = find.byTooltip(inLanguage(c, 'Close', 'Fechar'));
  await reach(tester, [close]);
  await tester.scrollUntilVisible(
    find.text(indicators.last.name!),
    400,
    scrollable: find.byType(Scrollable).last,
    maxScrolls: 100,
  );
  _expectReadable(tester);
  await reach(tester, [close]);
}

Future<WideApp> _removeFirst(WidgetTester tester, FitConfig c) async {
  final app = await _open(tester, c, _everyKind);
  final tile = find.byKey(ValueKey(_everyKind.first.id));
  await tester.scrollUntilVisible(
    tile,
    250,
    scrollable: find
        .descendant(
          of: find.byKey(const PageStorageKey('indicators-panel')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tapVisible(
    tester,
    find.descendant(
      of: tile,
      matching: find.byTooltip(
        inLanguage(c, 'Indicator options', 'Opções do indicador'),
      ),
    ),
  );
  await tapVisible(
    tester,
    find.text(inLanguage(c, 'Remove from panel', 'Remover do painel')),
  );
  return app;
}

final _screens = <String, Future<void> Function(WidgetTester, FitConfig)>{
  'Indicator removal undo': (tester, c) async {
    await _removeFirst(tester, c);
    _expectReadable(tester);
    await reach(tester, [find.text(inLanguage(c, 'Undo', 'Desfazer'))]);
  },
  'Indicator removal undone': (tester, c) async {
    await _removeFirst(tester, c);
    await tapVisible(tester, find.text(inLanguage(c, 'Undo', 'Desfazer')));
    _expectReadable(tester);
    expect(
      find.text(inLanguage(c, 'Action undone', 'Ação desfeita')),
      findsOneWidget,
    );
  },
  'Indicator undo refused': (tester, c) async {
    final app = await _removeFirst(tester, c);
    final panel = app.panels.items.single;
    await app.panels.savePanel(
      IndicatorPanel(
        id: panel.id,
        name: panel.name,
        period: panel.period,
        indicators: panel.indicators,
      ),
      expected: panel.revision,
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text(inLanguage(c, 'Undo', 'Desfazer')));
    _expectReadable(tester);
    expect(
      find.text(
        inLanguage(
          c,
          'The panel changed and the removal could not be undone.',
          'O painel mudou e não foi possível desfazer a remoção.',
        ),
      ),
      findsOneWidget,
    );
  },
  'Indicator undo storage failure': (tester, c) async {
    final app = await _removeFirst(tester, c);
    app.panels.failure = 'storageUnavailable';
    await tapVisible(tester, find.text(inLanguage(c, 'Undo', 'Desfazer')));
    _expectReadable(tester);
    await reach(tester, [find.text(inLanguage(c, 'Undo', 'Desfazer'))]);
  },
  for (final indicator in _details)
    'Details of ${indicator.id}': (tester, c) =>
        _openDetails(tester, c, indicator.id),
  'Details that could not update': (tester, c) =>
      _openDetails(tester, c, 'occurrences', fails: true),
  'Tag indicators and editor': _tags,
  'Open and overdue indicators': (tester, c) async {
    await _open(tester, c, _openAndOverdue);
    await _readEveryTile(tester, _openAndOverdue);
  },
  'Open and overdue display mode': (tester, c) =>
      _display(tester, c, _openAndOverdue),
  'Indicators panel': (tester, c) async {
    final app = await _open(tester, c, _everyKind);
    final list = await _readEveryTile(tester, _everyKind);
    final menu = find.descendant(
      of: find.byType(IndicatorTile).last,
      matching: find.byTooltip(
        inLanguage(c, 'Indicator options', 'Opções do indicador'),
      ),
    );
    await tapVisible(tester, menu);
    await reach(tester, [
      find.text(inLanguage(c, 'Remove from panel', 'Remover do painel')),
    ]);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(list).position.jumpTo(0);
    app.panels.failure = 'storageUnavailable';
    app.panels.changed.add('panel');
    await tester.pumpAndSettle();
    _expectReadable(tester);
    final retry = find.text(inLanguage(c, 'Try again', 'Tentar novamente'));
    await tester.scrollUntilVisible(retry, 200, scrollable: list);
    await reach(tester, [retry]);
    tester.state<ScrollableState>(list).position.jumpTo(0);
    await tester.pumpAndSettle();
    await _panelAction(tester, c, 'Delete panel', 'Excluir painel');
    _expectReadable(tester);
    await reach(tester, [
      buttonLabelled(inLanguage(c, 'Cancel', 'Cancelar')),
      buttonLabelled(inLanguage(c, 'Delete panel', 'Excluir painel')),
    ]);
  },
  for (final key in ['strategy', 'weeklyReview', 'operations'])
    'Panel from $key': (tester, c) => _readTemplatePanel(tester, c, key),
  'Indicators first visit': (tester, c) async {
    await _open(tester, c);
    _expectReadable(tester);
    await tester.scrollUntilVisible(
      find.text(inLanguage(c, 'Start empty', 'Começar do zero')),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('indicators-templates')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await reach(tester, [
      buttonLabelled(inLanguage(c, 'Start empty', 'Começar do zero')),
    ]);
    _expectReadable(tester);
  },
  'New panel': (tester, c) async {
    await _open(tester, c, []);
    if (_compact(c)) {
      await _panelAction(tester, c, 'New panel', 'Novo painel');
    } else {
      await tapVisible(
        tester,
        buttonLabelled(inLanguage(c, 'New panel', 'Novo painel')),
      );
    }
    _expectReadable(tester);
    await reach(tester, [
      _inDialog(find.byType(TextFormField)),
      _inDialog(find.text(inLanguage(c, 'Empty panel', 'Painel vazio'))),
      buttonLabelled(inLanguage(c, 'Create panel', 'Criar painel')),
      _inDialog(find.byIcon(Icons.close)),
    ]);
  },
  'Customize panel': (tester, c) async {
    await _open(tester, c, [
      for (var i = 0; i < IndicatorPanel.indicatorLimit; i++)
        _indicator(
          'row $i',
          IndicatorMeasure.completedTasks,
          IndicatorView.number,
          period: IndicatorPeriod.quarter,
        ),
    ]);
    await _panelAction(tester, c, 'Customize', 'Personalizar');
    _expectReadable(tester);
    final menus = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton &&
          (widget.tooltip?.startsWith(
                inLanguage(c, 'Options for row ', 'Opções de row '),
              ) ??
              false),
    );
    await reach(tester, [
      find.byType(TextFormField),
      menus.first,
      menus.last,
      buttonLabelled(inLanguage(c, 'Add indicator', 'Adicionar indicador')),
      buttonLabelled(inLanguage(c, 'Save panel', 'Salvar painel')),
    ]);
    await tapVisible(tester, menus.last);
    await tapVisible(tester, find.text(inLanguage(c, 'Remove', 'Remover')));
    await tapVisible(
      tester,
      buttonLabelled(inLanguage(c, 'Cancel', 'Cancelar')),
    );
    _expectReadable(tester);
    await reach(tester, [
      buttonLabelled(inLanguage(c, 'Keep editing', 'Continuar editando')),
      buttonLabelled(inLanguage(c, 'Discard', 'Descartar')),
    ]);
  },
  'Dragging an indicator': (tester, c) async {
    final indicator = _indicator(
      'number',
      IndicatorMeasure.trackedTime,
      IndicatorView.number,
    );
    await _open(tester, c, [indicator]);
    await _panelAction(tester, c, 'Customize', 'Personalizar');
    final handle = find.byTooltip(
      inLanguage(c, 'Drag ${indicator.name}', 'Arrastar ${indicator.name}'),
    );
    await tester.ensureVisible(handle);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    _expectReadable(tester);
    await gesture.cancel();
    await tester.pumpAndSettle();
  },
  'Add indicator': (tester, c) async {
    await _open(tester, c, []);
    await _panelAction(tester, c, 'Customize', 'Personalizar');
    await tapVisible(
      tester,
      buttonLabelled(inLanguage(c, 'Add indicator', 'Adicionar indicador')),
    );
    _expectReadable(tester);
    await reach(tester, [
      _inDialog(find.byType(TextFormField)),
      _inDialog(find.byType(IndicatorTile)),
      buttonLabelled(inLanguage(c, 'Add to panel', 'Adicionar ao painel')),
    ]);
    // The longest choices, in the open menu.
    await tapVisible(
      tester,
      _inDialog(
        find.text(inLanguage(c, 'Same as the panel', 'Igual ao painel')),
      ),
    );
    _expectReadable(tester);
  },
  'Indicators display mode': (tester, c) => _display(tester, c, _everyKind),
  'Past indicators': (tester, c) async {
    await _open(tester, c, _everyKind);
    await tapVisible(
      tester,
      find.byTooltip(inLanguage(c, 'Previous week', 'Semana anterior')),
    );
    _expectReadable(tester);
    await reach(tester, [
      find.byTooltip(inLanguage(c, 'Next week', 'Próxima semana')),
      find.text(inLanguage(c, 'Back to now', 'Voltar para agora')),
    ]);
    // On narrow screens the button scrolls with the panel.
    final display = find.byKey(const ValueKey('display-indicators'));
    await tester.scrollUntilVisible(
      display,
      -200,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('indicators-panel')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapVisible(tester, display);
    _expectReadable(tester);
  },
};

void main() {
  setUpAll(loadAppFonts);

  for (final MapEntry(key: name, value: check) in _screens.entries) {
    for (final config in _cases) {
      testWidgets(fitName(name, config), (tester) => check(tester, config));
    }
  }
}
