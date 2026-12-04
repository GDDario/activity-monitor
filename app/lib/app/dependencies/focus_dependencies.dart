import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/services/focus_database.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

final focusStoreProvider = FutureProvider<FocusStore>((ref) async {
  final path = await ref.watch(databaseInitializationProvider.future);
  return FocusRepository(FocusDatabase(path: path));
});

final focusViewModelProvider = Provider<FocusViewModel>((ref) {
  final clock = ref.read(taskClockProvider);
  final model = FocusViewModel(
    store: () => ref.read(focusStoreProvider.future),
    clock: clock,
    loadTask: (taskId, occurrenceId) async =>
        (await ref.read(taskRepositoryProvider.future))
            .loadTask(taskId, occurrenceId),
    setSubtask: (aggregate, id, completed) async {
      final draft = TaskDraft.fromAggregate(aggregate);
      final result =
          await SaveTask(
            await ref.read(taskRepositoryProvider.future),
            newId: ref.read(taskIdGeneratorProvider),
            clock: clock,
          ).execute(
            draft.copyWith(
              subtasks: [
                for (final s in draft.subtasks)
                  s.id == id ? s.copyWith(completed: completed) : s,
              ],
            ),
          );
      return result.failure;
    },
  );
  ref.listen(taskChangesProvider, (_, value) {
    value.whenData((_) => unawaited(model.load()));
  });
  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(model.load()),
  );
  ref.onDispose(() {
    lifecycle.dispose();
    model.dispose();
  });
  unawaited(model.load());
  return model;
});
