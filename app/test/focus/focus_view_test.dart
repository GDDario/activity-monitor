import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/focus/views/focus_view.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/home_fixture.dart';

void main() {
  for (final (locale, width, scale, start) in [
    (const Locale('en', 'US'), 390.0, 1.0, 'Begin focus'),
    (const Locale('pt', 'BR'), 320.0, 2.0, 'Começar foco'),
  ]) {
    testWidgets('focus screen fits and runs in $locale', (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var now = DateTime.utc(2026, 12, 3, 12);
      final harness = FocusHarness(FakeFocusStore(), () => now)
        ..add(homeTask('walk', title: 'Evening walk'));
      final model = harness.model();
      await model.begin(harness.task('walk'));
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ActivityTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: FocusView(model: model, onRecord: () {}),
        ),
      );
      expect(find.text('Evening walk'), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      await tester.ensureVisible(find.text(start));
      await tester.tap(find.text(start));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('24:59'), findsOneWidget);
      expect(tester.takeException(), isNull);
      model.dispose();
    });
  }

  for (final (locale, width, scale, advice) in [
    (
      const Locale('en', 'US'),
      390.0,
      1.0,
      'Focus time on this task will not count toward goals: its task type has no Duration field.',
    ),
    (
      const Locale('pt', 'BR'),
      320.0,
      2.0,
      'O tempo de foco desta tarefa não contará para as metas: o tipo da tarefa não tem campo de duração.',
    ),
  ]) {
    for (final records in [true, false]) {
      testWidgets(
        'advice for a task ${records ? 'with' : 'without'} Duration in $locale',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final harness = FocusHarness(
            FakeFocusStore(),
            () => DateTime.utc(2026, 12, 3, 12),
          )..add(homeTask('walk'));
          if (!records) harness.logs.withoutDuration.add('walk');
          final model = harness.model();
          addTearDown(model.dispose);
          await model.begin(harness.task('walk'));
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: ActivityTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: FocusView(model: model, onRecord: () {}),
            ),
          );

          expect(find.text(advice), records ? findsNothing : findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Record progress asks to edit the session log', (tester) async {
    var recorded = 0;
    final harness = FocusHarness(
      FakeFocusStore(),
      () => DateTime.utc(2026, 12, 3, 12),
    )..add(homeTask('walk'));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await tester.pumpWidget(
      MaterialApp(
        theme: ActivityTheme.light(),
        home: FocusView(model: model, onRecord: () => recorded++),
      ),
    );

    await tester.ensureVisible(find.text('Record progress'));
    await tester.tap(find.text('Record progress'));

    expect(recorded, 1);
    expect(model.session!.logId, 'log-1');
  });
}
