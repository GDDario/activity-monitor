import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/services/goal_database.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/use_cases/load_task_contributions.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/view_models/goal_editor_view_model.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/view_models/task_goals_view_model.dart';
import 'package:app/ui/progress/view_models/week_goals_card_view_model.dart';

final goalRepositoryProvider = FutureProvider<GoalRepository>((ref) async {
  final path = await ref.watch(databaseInitializationProvider.future);
  final repository = GoalRepository(
    GoalDatabase(path),
    onTasksCreated: ref.watch(linkedTaskChangesProvider).add,
    newId: ref.read(uuidProvider).v7,
    clock: DateTime.now,
  );
  ref.onDispose(() => unawaited(repository.dispose()));
  return repository;
});

/// Where goal calculations run: a worker isolate. Widget tests, whose clock is
/// faked, replace it with an inline calculation.
final goalCalculatorProvider = Provider<GoalCalculator>(
  (ref) => calculateInWorker,
);

final loadGoalProgressProvider = FutureProvider<LoadGoalProgress>(
  (ref) async => LoadGoalProgress(
    await ref.watch(goalRepositoryProvider.future),
    await ref.watch(trackingRepositoryProvider.future),
    await ref.watch(taskRepositoryProvider.future),
    clock: ref.read(taskClockProvider),
    calculate: ref.read(goalCalculatorProvider),
  ),
);

final loadTaskContributionsProvider = FutureProvider<LoadTaskContributions>(
  (ref) async => LoadTaskContributions(
    await ref.watch(goalRepositoryProvider.future),
    await ref.watch(trackingRepositoryProvider.future),
    await ref.watch(taskRepositoryProvider.future),
    clock: ref.read(taskClockProvider),
    calculate: ref.read(goalCalculatorProvider),
  ),
);

/// Makes the editor of a new goal, or of the goal given. The caller disposes it.
final goalEditorFactoryProvider =
    FutureProvider<GoalEditorViewModel Function(GoalId?)>((ref) async {
      final goals = await ref.watch(goalRepositoryProvider.future);
      final tracking = await ref.watch(trackingRepositoryProvider.future);
      return (id) => GoalEditorViewModel(
        goals,
        tracking,
        goalId: id,
        newId: ref.read(uuidProvider).v7,
        clock: ref.read(taskClockProvider),
      );
    });

/// Makes the details of a goal. The caller disposes it.
final goalDetailFactoryProvider =
    FutureProvider<GoalDetailViewModel Function(GoalId)>((ref) async {
      final progress = await ref.watch(loadGoalProgressProvider.future);
      return (id) => GoalDetailViewModel(progress, id);
    });

final progressViewModelProvider = FutureProvider<ProgressViewModel>((
  ref,
) async {
  final model = ProgressViewModel(
    await ref.watch(loadGoalProgressProvider.future),
  );
  final lifecycle = AppLifecycleListener(
    onStateChange: (state) =>
        model.setResumed(state == AppLifecycleState.resumed),
  );
  ref.onDispose(() {
    lifecycle.dispose();
    model.dispose();
  });
  unawaited(model.load());
  return model;
});

final weekGoalsCardViewModelProvider = FutureProvider<WeekGoalsCardViewModel>((
  ref,
) async {
  final model = WeekGoalsCardViewModel(
    await ref.watch(progressViewModelProvider.future),
  );
  ref.onDispose(model.dispose);
  return model;
});

/// The goals of one task, while its details are shown.
final taskGoalsViewModelProvider = FutureProvider.autoDispose
    .family<TaskGoalsViewModel, TaskId>((ref, taskId) async {
      final model = TaskGoalsViewModel(
        await ref.watch(loadTaskContributionsProvider.future),
        taskId,
      );
      ref.onDispose(model.dispose);
      unawaited(model.load());
      return model;
    });
