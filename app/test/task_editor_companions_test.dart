import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/people_repository_dependencies.dart';

import 'helpers/fake_people_repository.dart';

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
    final repo = FakePeopleRepository(
      PeopleSnapshot(
        people: [Person(id: 'p', name: 'Ana')],
      ),
    );
    addTearDown(repo.dispose);
    final model = TaskEditorViewModel(
      draft: TaskDraft.newTask(
        date: LocalDate(2026, 12, 3),
        newId: () => 'test',
      ).copyWith(title: 'Walk'),
      newId: () => 'test',
      validate: validateTaskDraft,
      save: (_) async =>
          TaskError(TaskFailure(TaskFailureCode.storageUnavailable)),
      loadPeople: () async => PeopleResult.success(repo.snapshot),
    );
    addTearDown(model.dispose);
    await model.refreshPeople();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [peopleRepositoryProvider.overrideWith((ref) async => repo)],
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
    await tester.tap(find.text('Companions'));
    await tester.pumpAndSettle();
    final create = find.text('Create Person');
    expect(create, findsOneWidget);
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(repo.snapshot.people, hasLength(1));
    await tester.tap(create);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('person-name')), 'Ana');
    await tester.ensureVisible(find.text('Save person'));
    await tester.tap(find.text('Save person'));
    await tester.pumpAndSettle();
    expect(model.state.draft.title, 'Walk');
    expect(repo.snapshot.people, hasLength(2));
    expect(model.state.draft.participants!.map((p) => p.id), [
      'p',
      repo.snapshot.people.last.id,
    ]);
    expect(find.widgetWithText(FilterChip, 'Ana'), findsNWidgets(2));
  });
}
