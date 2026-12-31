import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/calendar_database.dart';
import 'package:app/data/services/database/wait_for_locks.dart';
import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/indicator_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/app/profile_route_policy.dart';
import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/calendar/view_models/calendar_state.dart';
import 'package:app/data/repositories/calendar_repository.dart';
import 'package:app/domain/models/calendar_data.dart';
import 'package:app/ui/dashboard/views/dashboard_view.dart';
import 'package:app/ui/calendar/views/calendar_view.dart';
import 'package:app/ui/calendar/view_models/calendar_view_model.dart';
import 'package:app/ui/indicators/views/indicators_view.dart';
import 'package:app/ui/indicators/views/open_indicator_editors.dart';
import 'package:app/ui/people/views/people_view.dart';
import 'package:app/ui/profile/views/profile_view.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/views/progress_view.dart';
import 'package:app/ui/tracking/views/finished_tasks_view.dart';
import 'package:app/ui/tracking/views/task_types_view.dart';

export 'database_dependencies.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final session = ref.read(profileSessionProvider);
  final policy = ProfileRoutePolicy();
  final router = GoRouter(
    refreshListenable: session,
    redirect: (context, state) =>
        policy.redirect(session.state, state.uri.path),
    routes: [
      GoRoute(path: '/', builder: (context, state) => const DashboardView()),
      GoRoute(path: '/people', builder: (context, state) => const PeopleView()),
      GoRoute(
        path: '/calendar',
        builder: (context, state) => const CalendarView(),
      ),
      GoRoute(
        path: '/progress',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) => ProgressView(
            onCreateGoal: () => openGoalEditor(context, ref),
            onOpenGoal: (id) => openGoalDetails(context, ref, id),
          ),
        ),
      ),
      GoRoute(
        path: '/indicators',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) {
            final model = ref.watch(indicatorsViewModelProvider).value;
            return IndicatorsView(
              onNewPanel: model == null
                  ? null
                  : () => openNewIndicatorPanel(context, model),
              onCustomize: model == null
                  ? null
                  : (panel) =>
                        openCustomizeIndicatorPanel(context, model, panel),
              onEditIndicator: model == null
                  ? null
                  : (indicator) =>
                        openTileIndicatorEditor(context, model, indicator.id),
              onOpenProgress: () => context.go('/progress'),
            );
          },
        ),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileView(),
      ),
      GoRoute(
        path: '/task-types',
        builder: (context, state) => const TaskTypesView(),
        onExit: (context, state) =>
            ref.read(taskTypesLeaveProvider).mayLeave?.call() ?? true,
      ),
      GoRoute(
        path: '/finished-tasks',
        builder: (context, state) => const FinishedTasksView(),
      ),
    ],
    errorBuilder: (context, state) => const _UnknownLocationView(),
  );
  ref.onDispose(router.dispose);
  return router;
});

final httpClientProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
});

class CalendarRangeRequest {
  LocalDateRange? value;
}

final calendarRangeRequestProvider = Provider((ref) => CalendarRangeRequest());

final calendarDataProvider = FutureProvider<CalendarData>(retry: neverRetry, (
  ref,
) async {
  final path = await ref.watch(databaseInitializationProvider.future);
  final days = CalendarState(ref.read(taskClockProvider)()).visibleDays;
  LocalDate local(DateTime d) => LocalDate(d.year, d.month, d.day);
  final range =
      ref.read(calendarRangeRequestProvider).value ??
      LocalDateRange(local(days.first), local(days.last));
  final result = await ref.read(ensureTaskRangeProvider)(range);
  if (!result.isSuccess) throw StateError('Calendar data unavailable');
  return compute(_readCalendar, (path, range));
});

final calendarViewModelProvider = Provider<CalendarViewModel>((ref) {
  late final CalendarViewModel model;
  model = CalendarViewModel(
    ref.read(taskClockProvider)(),
    () {
      final days = model.calendar.visibleDays;
      LocalDate local(DateTime d) => LocalDate(d.year, d.month, d.day);
      ref.read(calendarRangeRequestProvider).value = LocalDateRange(
        local(days.first),
        local(days.last),
      );
      ref.invalidate(calendarDataProvider);
      return ref.read(calendarDataProvider.future);
    },
    reloadOnNavigation: true,
    loadStreaks: (data) async {
      final ids = data.entries
          .map((e) => e.taskAggregate?.task)
          .nonNulls
          .where((task) => task.schedule.streakEnabled)
          .map((task) => task.id)
          .toSet();
      if (ids.isEmpty) return const {};
      final now = ref.read(taskClockProvider)().toLocal();
      final result = await ref.read(taskStreakLoaderProvider)(
        ids,
        LocalDate(now.year, now.month, now.day),
      );
      if (!result.isSuccess) {
        throw StateError('Calendar streak data unavailable');
      }
      return {for (final e in result.value!.entries) e.key.value: e.value};
    },
  );
  ref.listen(taskChangesProvider, (_, value) {
    value.whenData((_) => unawaited(model.load()));
  });
  ref.listen(peopleChangesProvider, (_, value) {
    value.whenData((_) => unawaited(model.load()));
  });
  ref.onDispose(model.dispose);
  unawaited(model.load());
  return model;
});

Future<CalendarData> _readCalendar((String, LocalDateRange) input) async {
  final database = sqlite3.open(input.$1, mode: OpenMode.readWrite);
  try {
    waitForLocks(database, const Duration(seconds: 5));
    database.execute('PRAGMA foreign_keys = ON');
    return await CalendarRepository(CalendarDatabase(() async => database))
        .load(range: input.$2);
  } finally {
    database.close();
  }
}

class _UnknownLocationView extends StatelessWidget {
  const _UnknownLocationView();

  @override
  Widget build(BuildContext context) {
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    return Scaffold(
      body: Center(
        child: Text(
          pt ? 'Esta página está indisponível.' : 'This page is unavailable.',
        ),
      ),
    );
  }
}
