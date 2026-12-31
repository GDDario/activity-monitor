import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';

void main() {
  testWidgets('a slow task editor shows inline status until it opens', (
    tester,
  ) async {
    final ready = Completer<void>();
    var id = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskEditorFactoryProvider.overrideWithValue((request) async {
            await ready.future;
            return TaskEditorViewModel(
              draft: TaskDraft.newTask(
                date: request.date,
                newId: () => 'id-${id++}',
              ),
              newId: () => 'id-${id++}',
              validate: validateTaskDraft,
              save: (_) async =>
                  TaskError(TaskFailure(TaskFailureCode.storageUnavailable)),
            );
          }),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(
                onPressed: () => openTaskEditor(
                  context,
                  ref,
                  TaskEditorRequest(date: LocalDate(2024, 2, 29)),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump(const Duration(milliseconds: 299));
    expect(find.byType(LoadingStatus), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(LoadingStatus), findsOneWidget);
    expect(find.bySemanticsLabel('Opening task…'), findsOneWidget);
    ready.complete();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(LoadingStatus), findsNothing);
    expect(find.text('Task title'), findsOneWidget);
  });
}
