import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/person.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/ui/tasks/widgets/task_companion_selector.dart';

void main() {
  testWidgets('Companions is the last editor section and starts folded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final model = TaskEditorViewModel(
      draft: TaskDraft.newTask(
        date: LocalDate(2026, 12, 3),
        newId: () => 'test',
      ),
      newId: () => 'test',
      validate: validateTaskDraft,
      save: (_) async =>
          TaskError(TaskFailure(TaskFailureCode.storageUnavailable)),
      loadPeople: () async => PeopleResult.success(
        PeopleSnapshot(
          people: [Person(id: 'p', name: 'Ana')],
        ),
      ),
    );
    addTearDown(model.dispose);
    await model.refreshPeople();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: TaskEditorSheet(model: model)),
        ),
      ),
    );
    expect(find.widgetWithText(FilterChip, 'Ana'), findsNothing);
    expect(find.text('Optional · just you for now'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(TaskCompanionSelector)).dy,
      greaterThan(tester.getTopLeft(find.text('Add subtask')).dy),
    );
    await tester.ensureVisible(find.text('Companions'));
    await tester.tap(find.text('Companions'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Ana'));
    await tester.tap(find.widgetWithText(FilterChip, 'Ana'));
    await tester.pump();
    await tester.ensureVisible(find.text('Companions'));
    await tester.tap(find.text('Companions'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Ana'), findsNothing);
    expect(find.text('With Ana'), findsOneWidget);
    expect(model.state.draft.participants!.single.id, 'p');
  });
}
