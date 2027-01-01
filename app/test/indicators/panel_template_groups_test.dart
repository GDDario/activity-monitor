import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/panel_template.dart';

import '../desktop/wide_app.dart';

const _headings = ['Direction', 'Management', 'Day to day', 'By subject'];
const _headingsPt = ['Direção', 'Gestão', 'Dia a dia', 'Por assunto'];
const _names = [
  'Strategy',
  'Weekly review',
  'Operations',
  'Overview',
  'Reading',
  'Focus and study',
  'Goals',
];

Future<WideApp> _open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool pt = false,
}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final app = WideApp();
  await app.pump(tester, size: size, pt: pt);
  await app.go(tester, '/indicators');
  return app;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _inDialog(Finder matching) =>
    find.descendant(of: find.byType(Dialog), matching: matching);

Finder _cardOf(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(Card)).first;

/// [texts] appear once each, from top to bottom in this order.
void _expectInOrder(
  WidgetTester tester,
  List<String> texts, [
  Finder Function(Finder) within = _anywhere,
]) {
  final tops = [
    for (final text in texts) tester.getTopLeft(within(find.text(text))).dy,
  ];
  expect(tops, [...tops]..sort(), reason: '$texts');
}

Finder _anywhere(Finder finder) => finder;

void main() {
  for (final (pt, headings) in [(false, _headings), (true, _headingsPt)]) {
    testWidgets('first visit puts templates under headings, pt $pt', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, pt: pt);
      _expectInOrder(tester, [
        headings[0],
        pt ? 'Estratégia' : 'Strategy',
        headings[1],
        pt ? 'Revisão semanal' : 'Weekly review',
        headings[2],
        pt ? 'Operações' : 'Operations',
        headings[3],
        pt ? 'Visão geral' : 'Overview',
        pt ? 'Painel vazio' : 'Empty panel',
      ]);
      for (final heading in headings) {
        expect(
          tester.getSemantics(find.text(heading)).flagsCollection.isHeader,
          isTrue,
          reason: heading,
        );
      }
      semantics.dispose();
    });

    testWidgets('New panel shows the same groups, pt $pt', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, size: const Size(1280, 900), pt: pt);
      await _tap(tester, find.text(pt ? 'Novo painel' : 'New panel'));
      _expectInOrder(tester, [
        headings[0],
        pt ? 'Estratégia' : 'Strategy',
        headings[1],
        pt ? 'Revisão semanal' : 'Weekly review',
        headings[2],
        pt ? 'Operações' : 'Operations',
        headings[3],
      ], _inDialog);
      for (final heading in headings) {
        expect(
          tester
              .getSemantics(_inDialog(find.text(heading)))
              .flagsCollection
              .isHeader,
          isTrue,
          reason: heading,
        );
      }
      semantics.dispose();
    });
  }

  testWidgets('New panel starts with Overview chosen', (tester) async {
    final app = await _open(tester, size: const Size(1280, 900));
    await _tap(tester, find.text('New panel'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Create panel'));
    expect(app.panels.items.single.name, 'Overview');
  });

  testWidgets('each template shows its purpose, period and indicators', (
    tester,
  ) async {
    await _open(tester, size: const Size(1280, 900));
    final shown = {
      'Strategy': [
        'By quarter',
        'Whether your goals and the quarter’s work are heading where you '
            'meant them to.',
        '•  Each goal and its progress',
        '•  Goals reached',
        '•  Completion rate over the quarter',
        '•  Tracked time by type',
        '•  Completed tasks over the year',
      ],
      'Weekly review': [
        'By week',
        'How the week went and what is still waiting.',
        '•  Completion rate over the week',
        '•  Completed tasks',
        '•  Tracked time over the week',
        '•  Completed tasks by type',
        '•  Overdue tasks by type',
        '•  Each goal and its progress',
      ],
      'Operations': [
        'By day',
        'What there is to do today and how far it has come.',
        '•  Open tasks',
        '•  Overdue tasks',
        '•  Completion rate',
        '•  Completed tasks',
        '•  Tracked time',
        '•  Completion rate · This week',
      ],
    };
    for (final MapEntry(key: name, value: texts) in shown.entries) {
      for (final text in texts) {
        expect(
          find.descendant(of: _cardOf(name), matching: find.text(text)),
          findsOneWidget,
          reason: '$name: $text',
        );
      }
    }
    for (final name in _names) {
      expect(find.text(name), findsOneWidget);
    }
  });

  for (final (name, key) in [
    ('Strategy', 'strategy'),
    ('Weekly review', 'weeklyReview'),
    ('Operations', 'operations'),
  ]) {
    testWidgets('using $name saves its panel', (tester) async {
      final app = await _open(tester, size: const Size(1280, 900));
      await _tap(
        tester,
        find.descendant(
          of: _cardOf(name),
          matching: find.text('Use this panel'),
        ),
      );
      final template = panelTemplate(key);
      final panel = app.panels.items.single;
      expect(panel.name, name);
      expect(panel.period, template.period);
      expect(
        panel.indicators.map((i) => (i.measure, i.view, i.period, i.wide)),
        template
            .buildIndicators(() => 'id')
            .map((i) => (i.measure, i.view, i.period, i.wide)),
      );
      expect(find.byType(ErrorWidget), findsNothing);
    });
  }
}
