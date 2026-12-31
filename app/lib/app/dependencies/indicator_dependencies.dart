import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/services/indicator_database.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';

final indicatorRepositoryProvider = FutureProvider<IndicatorRepository>(
  retry: neverRetry,
  (ref) async {
    final path = await ref.watch(databaseInitializationProvider.future);
    final repository = IndicatorRepository(
      IndicatorDatabase(path),
      clock: DateTime.now,
    );
    ref.onDispose(() => unawaited(repository.dispose()));
    return repository;
  },
);

final indicatorCalculatorProvider = Provider<IndicatorCalculator>(
  (ref) => calculateIndicatorsInWorker,
);

final loadIndicatorsProvider = FutureProvider<LoadIndicators>(
  retry: neverRetry,
  (ref) async {
    final tracking = ref.watch(trackingRepositoryProvider.future);
    final tasks = ref.watch(taskRepositoryProvider.future);
    final goals = ref.watch(loadGoalProgressProvider.future);
    final clock = ref.read(taskClockProvider);
    final calculate = ref.watch(indicatorCalculatorProvider);
    return LoadIndicators(
      await tracking,
      await tasks,
      await goals,
      clock: clock,
      calculate: calculate,
    );
  },
);

final indicatorsViewModelProvider = FutureProvider<IndicatorsViewModel>(
  retry: neverRetry,
  (ref) async {
    final model = IndicatorsViewModel(
      await ref.watch(indicatorRepositoryProvider.future),
      await ref.watch(loadIndicatorsProvider.future),
      newId: ref.read(uuidProvider).v7,
    );
    // A window without focus is inactive on desktop but still on screen.
    bool shown(AppLifecycleState state) =>
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    final lifecycle = AppLifecycleListener(
      onStateChange: (state) => model.setResumed(shown(state)),
    );
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState != null && !shown(lifecycleState)) {
      model.setResumed(false);
    }
    ref.onDispose(() {
      lifecycle.dispose();
      model.dispose();
    });
    unawaited(model.load());
    return model;
  },
);
