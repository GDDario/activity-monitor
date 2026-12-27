import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/theme/wide_theme.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';

var _id = 0;
String _newId() => '${_id++}';

Future<TaskEditorViewModel> _open(
  WidgetTester tester,
  TaskDraft draft, {
  required bool pt,
  required double width,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final model = TaskEditorViewModel(
    draft: draft,
    newId: _newId,
    validate: (_) => {},
    save: (_) async => throw StateError('unused'),
  );
  addTearDown(model.dispose);
  await tester.pumpWidget(
    MaterialApp(
      locale: pt ? const Locale('pt', 'BR') : const Locale('en', 'US'),
      supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ActivityTheme.light(),
      builder: (_, child) => WideTheme(child: child!),
      home: Scaffold(body: TaskEditorSheet(model: model)),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  return model;
}

void main() {
  for (final width in [390.0, 1200.0]) {
    for (final (pt, scheduled, starts, daily, weekly, occurrence, repeats) in [
      (
        false,
        'Scheduled date',
        'Starts on',
        'Repeats every day from this date.',
        'Repeats on the chosen weekdays from this date.',
        'Date of this occurrence only',
        'Repetition starts on',
      ),
      (
        true,
        'Data agendada',
        'Começa em',
        'Repete todos os dias a partir desta data.',
        'Repete nos dias da semana escolhidos a partir desta data.',
        'Data somente desta ocorrência',
        'A repetição começa em',
      ),
    ]) {
      testWidgets(
        'a new task names its date by cadence, Portuguese=$pt $width',
        (tester) async {
          final model = await _open(
            tester,
            TaskDraft.newTask(date: LocalDate(2024, 1, 1), newId: _newId),
            pt: pt,
            width: width,
          );
          expect(find.text(scheduled), findsOneWidget);
          expect(find.text(starts), findsNothing);

          model.setCadence(TaskCadence.daily);
          await tester.pumpAndSettle();
          expect(find.text(scheduled), findsNothing);
          expect(find.text(starts), findsOneWidget);
          expect(find.text(daily), findsOneWidget);

          model.setCadence(TaskCadence.weekly);
          await tester.pumpAndSettle();
          expect(find.text(starts), findsOneWidget);
          expect(find.text(daily), findsNothing);
          expect(find.text(weekly), findsOneWidget);
        },
      );

      testWidgets('editing a repeating task tells its two dates apart, '
          'Portuguese=$pt $width', (tester) async {
        final taskId = TaskId('task');
        await _open(
          tester,
          TaskDraft(
            taskId: taskId,
            occurrenceId: OccurrenceId('occ'),
            date: LocalDate(2024, 1, 5),
            startDate: LocalDate(2024, 1, 1),
            cadence: TaskCadence.daily,
            recurrenceEnabled: true,
            expected: ExpectedRevisions(
              taskId: taskId,
              taskRevision: 0,
              occurrenceRevision: 0,
            ),
          ),
          pt: pt,
          width: width,
        );
        expect(find.text(scheduled), findsNothing);
        expect(find.text(starts), findsNothing);
        expect(find.text(occurrence), findsOneWidget);
        expect(find.text(repeats), findsOneWidget);
      });
    }
  }
}
