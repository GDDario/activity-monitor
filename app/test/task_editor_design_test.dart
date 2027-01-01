import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/theme/activity_colors.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/weekly_days.dart';

import 'helpers/task_action_fixture.dart';

void main() {
  for (final size in const [Size(1280, 720), Size(400, 900)]) {
    testWidgets('headings are apart from their controls at ${size.width}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var id = 0;
      final fresh = TaskDraft.newTask(
        date: LocalDate(2026, 11, 17),
        newId: () => 'gap-${id++}',
      );
      final weekly = TaskEditorViewModel(
        draft: fresh.copyWith(
          cadence: TaskCadence.weekly,
          recurrenceEnabled: true,
          weeklyDays: WeeklyDays(1),
          subtasks: [DraftSubtask(id: SubtaskId('a'), title: 'First')],
        ),
        newId: () => 'gap-${id++}',
        validate: (_) => {},
        save: (_) async => throw StateError('unused'),
      );
      addTearDown(weekly.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TaskEditorSheet(model: weekly)),
        ),
      );
      final l = TaskLocalizations(const Locale('en'));
      void expectApart(String heading, Finder control) => expect(
        tester.getRect(control).top - tester.getRect(find.text(heading)).bottom,
        greaterThanOrEqualTo(12),
        reason: heading,
      );
      final wide = size.width >= 840;
      expectApart(
        l.text('cadence'),
        wide
            ? find.byKey(const ValueKey('cadence-toggle'))
            : find.byType(ChoiceChip).first,
      );
      expectApart(l.text('repeatOn'), find.byType(FilterChip).first);
      expectApart(
        l.text('priority'),
        wide
            ? find.byKey(const ValueKey('priority-toggle'))
            : find.byType(SegmentedButton<TaskPriority>),
      );
      expectApart(
        l.text('tags'),
        find.widgetWithText(TextField, l.text('addTagName')),
      );
      expectApart(l.text('subtasks'), find.text(l.subtasks(0, 1)));
      expectApart(
        l.subtasks(0, 1),
        find.widgetWithText(TextFormField, 'First'),
      );

      // Only a saved repeating task has the occurrence's own window.
      final saved = TaskEditorViewModel(
        draft: editDraft().copyWith(
          cadence: TaskCadence.daily,
          recurrenceEnabled: true,
        ),
        newId: () => 'gap-${id++}',
        validate: (_) => {},
        save: (_) async => throw StateError('unused'),
      );
      addTearDown(saved.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskEditorSheet(key: UniqueKey(), model: saved),
          ),
        ),
      );
      expectApart(
        l.text('occurrenceWindow'),
        find.widgetWithText(SwitchListTile, l.text('occurrenceScope')),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final locale in const [Locale('en', 'US'), Locale('pt', 'BR')]) {
    for (final largeText in [false, true]) {
      testWidgets(
        'create editor follows Stitch structure in $locale, large text $largeText',
        (tester) async {
          tester.view.physicalSize = largeText
              ? const Size(320, 800)
              : const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var nextId = 0;
          final model = TaskEditorViewModel(
            draft: TaskDraft.newTask(
              date: LocalDate(2026, 11, 17),
              newId: () => 'design-${nextId++}',
            ),
            newId: () => 'design-${nextId++}',
            validate: validateTaskDraft,
            save: (_) async =>
                throw StateError('Opening the editor must not save'),
          );
          addTearDown(model.dispose);
          final l = TaskLocalizations(locale);
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
              localizationsDelegates: const [
                TaskLocalizationsDelegate(),
                ...GlobalMaterialLocalizations.delegates,
              ],
              theme: ActivityTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(largeText ? 2 : 1)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => TaskEditorSheet.show(context, model),
                    child: const Text('Open editor'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open editor'));
          await tester.pumpAndSettle();
          expect(
            find.text(l.text('personalTask').toUpperCase()),
            findsOneWidget,
          );
          expect(find.text(l.text('createTask')), findsNWidgets(2));
          final tags = tester.getRect(find.text(l.text('tags')));
          final input = tester.getRect(
            find.widgetWithText(TextField, l.text('addTagName')),
          );
          expect(input.top - tags.bottom, greaterThanOrEqualTo(12));
          final title = find.widgetWithText(TextField, l.text('title'));
          expect(
            Theme.of(tester.element(title))
                .inputDecorationTheme
                .floatingLabelBehavior,
            FloatingLabelBehavior.always,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, l.text('createTask')),
                )
                .onPressed,
            isNull,
          );
          final priority = largeText
              ? find.byType(ChoiceChip)
              : find.byType(SegmentedButton<TaskPriority>);
          await Scrollable.ensureVisible(
            tester.element(
              find.descendant(
                of: priority,
                matching: find.text(l.text('high')),
              ),
            ),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          if (largeText) {
            final selected = tester.widget<ChoiceChip>(
              find.byKey(const ValueKey('priority-low')),
            );
            expect(selected.selected, true);
            expect(selected.selectedColor, ActivityColors.surface);
          } else {
            final control = tester.widget<SegmentedButton<TaskPriority>>(
              priority,
            );
            expect(control.selected, {TaskPriority.low});
            expect(control.showSelectedIcon, false);
            expect(
              control.style?.backgroundColor?.resolve({WidgetState.selected}),
              Colors.transparent,
            );
            final selectedPill = tester.widget<Container>(
              find.byKey(const ValueKey('priority-low')),
            );
            final decoration = selectedPill.decoration! as BoxDecoration;
            expect(decoration.color, ActivityColors.surface);
            expect(decoration.borderRadius, BorderRadius.circular(24));
          }
          expect(
            find.descendant(of: priority, matching: find.byIcon(Icons.circle)),
            findsNWidgets(3),
          );
          await tester.tap(
            find.descendant(of: priority, matching: find.text(l.text('high'))),
          );
          await tester.pumpAndSettle();
          expect(model.state.draft.priority, TaskPriority.high);
          expect(model.state.draft.date, LocalDate(2026, 11, 17));
          model.addTag('Focus');
          await tester.pumpAndSettle();
          final chip = tester.widget<InputChip>(
            find.widgetWithText(InputChip, '#Focus'),
          );
          expect(chip.backgroundColor, ActivityColors.primaryContainer);
          expect(chip.labelStyle?.color, Colors.white);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}

TaskDraft editDraft() {
  final fixture = TaskActionFixture();
  addTearDown(fixture.repository.dispose);
  return TaskDraft.fromAggregate(
    fixture.repository.aggregate(fixture.occurrence),
  );
}
