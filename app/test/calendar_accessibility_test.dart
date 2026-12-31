import 'package:app/ui/core/widgets/loaders.dart';
import 'package:flutter/material.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/task.dart' as task;
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/task_id.dart';

import 'helpers/home_fixture.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/calendar/views/calendar_view.dart';

void main() {
  testWidgets(
    'populated calendar only requests enabled streaks once per task',
    (tester) async {
      final base = homeTask('habit');
      final habit = task.TaskAggregate(
        task: task.Task(
          id: base.task.id,
          title: base.task.title,
          schedule: task.TaskSchedule(
            cadence: task.TaskCadence.daily,
            startDate: homeDay,
            recurrenceEnabled: true,
            streakEnabled: true,
          ),
        ),
        occurrence: base.occurrence,
      );
      final requested = <Set<TaskId>>[];
      final entries = [
        for (final a in [homeTask('ordinary'), habit, habit])
          CalendarEntry(
            id: a.task.id.value,
            title: a.task.title.value,
            date: DateTime(2026, 11, 17),
            cadence: CalendarCadence.daily,
            participantIds: [],
            taskAggregate: a,
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            calendarDataProvider.overrideWith(
              (_) async => CalendarData(entries, []),
            ),
            taskStreakLoaderProvider.overrideWithValue((ids, day) async {
              requested.add(ids);
              return const TaskSuccess({});
            }),
          ],
          child: const MaterialApp(home: CalendarView()),
        ),
      );
      await tester.pumpAndSettle();
      expect(requested.single, {habit.task.id});
    },
  );
  for (final locale in [const Locale('en', 'US'), const Locale('pt', 'BR')]) {
    for (final width in [320.0, 360.0]) {
      testWidgets(
        'calendar controls have accessible labels and targets in $locale at $width',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await tester.binding.setSurfaceSize(Size(width, 800));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                calendarDataProvider.overrideWith(
                  (ref) async => const CalendarData([], []),
                ),
              ],
              child: MaterialApp(
                locale: locale,
                supportedLocales: const [
                  Locale('en', 'US'),
                  Locale('pt', 'BR'),
                ],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: const CalendarView(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(
            tester,
            meetsGuideline(
              width < 336 ? iOSTapTargetGuideline : androidTapTargetGuideline,
            ),
          );
          semantics.dispose();
        },
      );
    }
  }

  testWidgets('narrow grid reveals selected dates at both edges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final model = CalendarViewModel(
      DateTime(2024, 1, 6),
      () async => const CalendarData([], []),
    );
    addTearDown(model.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [calendarViewModelProvider.overrideWith((ref) => model)],
        child: const MaterialApp(home: CalendarView()),
      ),
    );
    expect(find.byType(QuietThread), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    final visibleProgress = find
        .byType(QuietThread)
        .hitTestable()
        .evaluate()
        .length;
    await model.load();
    await tester.pumpAndSettle();
    expect(find.byType(QuietThread), findsNothing);
    Finder selected() => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          widget.properties.selected == true &&
          (widget.properties.label?.contains('2024') ?? false),
    );
    void expectSelectedInsideCard() {
      final cells = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.button == true &&
            (widget.properties.label?.contains('2024') ?? false),
      );
      final columns = cells
          .evaluate()
          .map((element) => tester.getCenter(find.byWidget(element.widget)).dx)
          .toSet();
      expect(columns, hasLength(7));
      for (final x in columns) {
        expect(x, inInclusiveRange(22, 298));
      }
      final selectedRect = tester.getRect(selected());
      final cardRect = tester.getRect(find.byType(Card).first);
      expect(selectedRect.width, greaterThanOrEqualTo(44));
      expect(selectedRect.left, greaterThanOrEqualTo(cardRect.left));
      expect(selectedRect.right, lessThanOrEqualTo(cardRect.right));
    }

    expectSelectedInsideCard();
    model.selectDate(DateTime(2024, 1, 7));
    await tester.pumpAndSettle();
    expectSelectedInsideCard();
    expect(visibleProgress, 1);
  });
}
