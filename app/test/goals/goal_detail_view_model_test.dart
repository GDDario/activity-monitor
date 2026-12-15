import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/goal_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/goal_database.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/load_goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';

import '../helpers/fake_goal_sources.dart';

final _id = GoalId('goal');

void main() {
  late GoalRepository goals;
  late FakeLogs logs;
  late FakeCompletions tasks;
  late DateTime now;
  late GoalDetailViewModel model;

  setUp(() async {
    final directory = await Directory('../.scratches').createTemp('detail-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
    final db = sqlite3.open(path);
    for (final id in ['study', 'reading']) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES (?,?,'2027-01-01')",
        [id, id],
      );
    }
    db.close();
    var ids = 0;
    now = DateTime.utc(2027, 1, 20, 18);
    goals = GoalRepository(
      GoalDatabase(path),
      newId: () => 'break-${++ids}',
      clock: () => now,
    );
    addTearDown(goals.dispose);
    logs = FakeLogs();
    logs.setups['study'] = TrackingSetup(type: studyType());
    logs.titles['study'] = 'Study';
    tasks = FakeCompletions();
    model = GoalDetailViewModel(
      LoadGoalProgress(
        goals,
        logs,
        tasks,
        clock: () => now,
        startOfDay: utcStartOfDay,
        calculate: calculateInline,
      ),
      _id,
    );
    addTearDown(model.dispose);
  });

  Future<void> store({GoalState state = GoalState.active}) async {
    await goals.saveGoal(testGoal('goal', target: 9000, tasks: ['study']));
    if (state != GoalState.active) {
      await goals.setState(_id, state, LocalDate(2027, 1, 5), 0);
    }
  }

  test('loads the standing and the titles of linked tasks', () async {
    await store();
    logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));

    expect(model.standing, isNull);
    final loading = model.load();
    expect(model.loading, isTrue);
    await loading;

    expect(model.loading, isFalse);
    expect(model.standing!.progress.current!.actual, 3600);
    expect(model.titleOf(TaskId('study')), 'Study');
    expect(model.titleOf(TaskId('reading')), isNull);
  });

  test('reports a goal that no longer exists', () async {
    await model.load();

    expect(model.gone, isTrue);
    expect(model.unavailable, isFalse);
  });

  test('reports unavailable storage and keeps what was shown', () async {
    await store();
    await model.load();
    logs.failure = const TrackingFailure('storageUnavailable');

    await model.load();

    expect(model.unavailable, isTrue);
    expect(model.standing, isNotNull);
  });

  test('reloads when a log changes', () async {
    await store();
    await model.load();

    logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));
    final reloaded = Completer<void>();
    model.addListener(() {
      if (model.standing!.progress.current!.actual == 3600 &&
          !reloaded.isCompleted) {
        reloaded.complete();
      }
    });
    logs.changed.add('study');
    await reloaded.future.timeout(const Duration(seconds: 5));

    expect(model.standing!.progress.current!.actual, 3600);
  });

  test('pausing and resuming change the state and show the break', () async {
    await store();
    await model.load();

    now = DateTime.utc(2027, 1, 20, 18);
    await model.pause();
    expect(model.standing!.goal.state, GoalState.paused);
    expect(model.standing!.goal.breaks.single.until, isNull);

    now = DateTime.utc(2027, 2, 3, 18);
    await model.resume();

    final goal = model.standing!.goal;
    expect(goal.state, GoalState.active);
    expect(goal.breaks.single.until, LocalDate(2027, 2, 2));
    expect(model.failure, isNull);
    expect(
      model.standing!.progress.history
          .where((p) => p.start == LocalDate(2027, 1, 24))
          .single
          .result,
      GoalResult.onBreak,
    );
  });

  test(
    'archiving and restoring cover the archived days with a break',
    () async {
      await store();
      await model.load();

      now = DateTime.utc(2027, 1, 20, 18);
      await model.archive();
      expect(model.standing!.goal.state, GoalState.archived);
      expect(model.standing!.goal.archivedOn, LocalDate(2027, 1, 20));

      now = DateTime.utc(2027, 2, 3, 18);
      await model.restore();

      final goal = model.standing!.goal;
      expect(goal.state, GoalState.active);
      expect(goal.archivedOn, isNull);
      expect(goal.breaks.single.from, LocalDate(2027, 1, 20));
      expect(goal.breaks.single.until, LocalDate(2027, 2, 2));
    },
  );

  test('deleting removes the goal and keeps the recorded activity', () async {
    await store();
    logs.logs.add(studyLog('a', LocalDate(2027, 1, 18)));
    await model.load();

    await model.delete();

    expect(model.deleted, isTrue);
    await expectLater(goals.loadGoal(_id), throwsA(isA<GoalFailure>()));
    expect(logs.logs, hasLength(1));
  });

  test('a stale action reloads and reports the conflict', () async {
    await store();
    await model.load();
    final stored = await goals.loadGoal(_id);
    await goals.setState(_id, GoalState.paused, LocalDate(2027, 1, 19), 0);
    expect(stored.revision, 0);

    await model.archive();

    expect(model.failure, 'conflict');
    expect(model.standing!.goal.state, GoalState.paused);
    model.dismissFailure();
    expect(model.failure, isNull);
  });

  test('read-only goals refuse pausing', () async {
    await store(state: GoalState.archived);
    await model.load();

    await model.pause();

    expect(model.standing!.goal.state, GoalState.archived);
    expect(model.failure, 'archived');
  });

  test('a failed action keeps the state and is reported', () async {
    await store();
    await model.load();
    await goals.deleteGoal(_id, 0);

    await model.pause();

    expect(model.failure, 'notFound');
  });
}
