import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/migrations/migration_0001_baseline.dart';
import 'package:app/data/services/focus_database.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/record_focus_time.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

void main() {
  late String path, taskId, occurrenceId;
  final now = DateTime.utc(2026, 12, 3, 12);

  setUp(() async {
    final dir = await Directory('../.scratches').createTemp('focus-storage-');
    addTearDown(() => dir.delete(recursive: true));
    path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    taskId = 'task';
    occurrenceId = 'occurrence';
    db.execute(
      'INSERT INTO tasks(id,title,cadence,start_date) '
      "VALUES (?,'Reading','one-time','2026-12-03')",
      [taskId],
    );
    db.execute(
      'INSERT INTO task_occurrences(id,task_id,scheduled_date,effective_date) '
      "VALUES (?,?,'2026-12-03','2026-12-03')",
      [occurrenceId, taskId],
    );
    final type = builtinTaskTypes().firstWhere(
      (t) => t.fields.any(
        (f) => f.kind == FieldKind.duration && f.scope == FieldScope.log,
      ),
    );
    db.execute('UPDATE tasks SET tracking_setup=? WHERE id=?', [
      jsonEncode(encodeTrackingSetup(TrackingSetup(type: type))),
      taskId,
    ]);
    db.close();
  });

  FocusRepository focus() => FocusRepository(FocusDatabase(path: path));
  FocusSession session() =>
      FocusSession(taskId: taskId, occurrenceId: occurrenceId, logId: 'log');

  LocalTaskRepository taskRepository() {
    final tasks = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(tasks.dispose);
    return tasks;
  }

  TrackingRepository trackingRepository() {
    final repository = TrackingRepository(TrackingDatabase(path));
    addTearDown(repository.dispose);
    return repository;
  }

  FocusViewModel viewModel(LocalTaskRepository tasks) {
    final model = FocusViewModel(
      store: () async => focus(),
      newLogId: const Uuid().v7,
      logs: () async => trackingRepository(),
      loadTask: tasks.loadTask,
      loadTaskInfo: (id) => loadFocusTaskInfo(trackingRepository(), id),
      setSubtask: (_, _, _) async => null,
      clock: () => now,
    );
    addTearDown(model.dispose);
    return model;
  }

  test('stale session writes and clears are rejected', () async {
    final repo = focus();
    await repo.save(session(), now);
    final old = (await repo.load())!;
    final running = old.start(now);
    await repo.save(running, now, expected: old);
    await expectLater(
      repo.save(old.restart(now).session, now, expected: old),
      throwsA(
        isA<FocusFailure>().having((e) => e.code, 'code', 'staleRevision'),
      ),
    );
    await expectLater(
      repo.clear(expected: old),
      throwsA(
        isA<FocusFailure>().having((e) => e.code, 'code', 'staleRevision'),
      ),
    );
    expect((await repo.load())!.actionToken, running.actionToken);
    await repo.clear(expected: running);
  });

  test('revision distinguishes a return to the same paused state', () async {
    final initial = session();
    final repeated = initial
        .select(FocusPhase.shortBreak, now)
        .session
        .select(FocusPhase.focus, now)
        .session;
    expect(repeated.actionToken, isNot(initial.actionToken));
    await focus().save(repeated, now);
    expect((await focus().load())!.actionToken, repeated.actionToken);
  });

  test('upgrade preserves a session and initializes its revision', () async {
    final oldPath = '${File(path).parent.path}/old.db';
    final db = sqlite3.open(oldPath);
    addTearDown(db.close);
    migrateDatabase(db, migrations: const [Migration0001Baseline()]);
    db.execute(
      "INSERT INTO tasks(id,title,cadence,start_date) VALUES ('task','Reading','one-time','2026-12-03')",
    );
    db.execute(
      "INSERT INTO focus_session(singleton,task_id,log_id,phase,interval_number,remaining_ms,ends_at_ms,running_since_ms) VALUES (1,'task','log','focus',1,1500000,2000000,500000)",
    );
    migrateDatabase(db);
    expect(
      db.select('SELECT log_id, revision FROM focus_session').single['log_id'],
      'log',
    );
    expect(
      db.select('SELECT revision FROM focus_session').single['revision'],
      0,
    );
    final restored = (await FocusRepository(FocusDatabase(path: oldPath))
        .load())!;
    expect(restored.isRunning, isTrue);
    expect(restored.endsAt!.millisecondsSinceEpoch, 2000000);
    expect(restored.runningSince!.millisecondsSinceEpoch, 500000);
  });

  test('a saved session survives reopening and can be cleared', () async {
    await focus().save(session().start(now), now);
    final restored = await focus().load();
    expect(restored!.occurrenceId, occurrenceId);
    expect(restored.remainingAt(now), const Duration(minutes: 25));
    expect(restored.isRunning, isTrue);
    await focus().clear();
    expect(await focus().load(), isNull);
  });

  test(
    'a session keeps the UUIDv7 log id assigned when it was created',
    () async {
      Object? logId() {
        final db = sqlite3.open(path);
        try {
          return db.select('SELECT log_id FROM focus_session').single['log_id'];
        } finally {
          db.close();
        }
      }

      final tasks = taskRepository();
      final aggregate = (await tasks.loadTask(
        TaskId(taskId),
        OccurrenceId(occurrenceId),
      )).value!;
      final model = viewModel(tasks);

      await model.begin(aggregate);
      final created = logId() as String;
      expect(Uuid.isValidUUID(fromString: created), isTrue);
      expect(created[14], '7');

      await model.toggle();
      expect(logId(), created);

      await model.end();
      await model.begin(aggregate);
      expect(logId(), isNot(created));
    },
  );

  test('a session replacing another occurrence gets its own log id', () async {
    final db = sqlite3.open(path);
    addTearDown(db.close);
    db.execute(
      'INSERT INTO task_occurrences(id,task_id,scheduled_date,effective_date) '
      "VALUES ('next',?,'2026-12-04','2026-12-04')",
      [taskId],
    );
    Object? logId() =>
        db.select('SELECT log_id FROM focus_session').single['log_id'];
    final tasks = taskRepository();
    Future<TaskAggregate> load(String id) async =>
        (await tasks.loadTask(TaskId(taskId), OccurrenceId(id))).value!;
    final model = viewModel(tasks);

    await model.begin(await load(occurrenceId));
    final first = logId();
    await model.begin(await load('next'), replace: true);

    expect(logId(), isNot(first));
  });

  test('the log id and running-since instant survive reopening', () async {
    final running = session().start(
      now.add(const Duration(microseconds: 1500)),
    );
    await focus().save(running, now);

    final restored = (await focus().load())!;
    expect(restored.logId, 'log');
    expect(restored.runningSince, running.runningSince);
    expect(restored.endsAt, running.endsAt);

    await focus().save(restored.pause(now).session, now);
    final paused = (await focus().load())!;
    expect(paused.logId, 'log');
    expect(paused.runningSince, isNull);
  });

  test(
    'a session reloaded after its interval elapsed emits that interval',
    () async {
      await focus().save(session().start(now), now);

      final stop = (await focus().load())!.complete(
        now.add(const Duration(hours: 3)),
      );

      expect(
        stop.stopped,
        TimeSegment(now, now.add(const Duration(minutes: 25))),
      );
    },
  );

  test('the focus view model starts a countdown', () async {
    final tasks = taskRepository();
    final aggregate = (await tasks.loadTask(
      TaskId(taskId),
      OccurrenceId(occurrenceId),
    )).value!;
    final model = viewModel(tasks);

    expect(await model.begin(aggregate), isTrue);
    await model.toggle();

    expect(model.failure, isNull);
    expect(model.session!.isRunning, isTrue);
    expect((await focus().load())!.isRunning, isTrue);
  });

  test('Record progress edits the log of the session (AC-GOL-009)', () async {
    var clock = now;
    final tasks = taskRepository();
    final aggregate = (await tasks.loadTask(
      TaskId(taskId),
      OccurrenceId(occurrenceId),
    )).value!;
    final model = FocusViewModel(
      store: () async => focus(),
      newLogId: const Uuid().v7,
      logs: () async => trackingRepository(),
      loadTask: tasks.loadTask,
      loadTaskInfo: (id) => loadFocusTaskInfo(trackingRepository(), id),
      setSubtask: (_, _, _) async => null,
      clock: () => clock,
    );
    addTearDown(model.dispose);
    await model.begin(aggregate);
    await model.toggle();
    clock = now.add(const Duration(minutes: 20));
    await model.toggle();
    final logId = model.session!.logId;
    final repository = trackingRepository();
    final owner = TrackingViewModel(
      repository,
      newId: const Uuid().v7,
      clock: () => clock,
    );
    addTearDown(owner.dispose);
    await owner.load(taskId);
    final focused = owner.detail!.logs.single;
    expect(focused.id, logId);
    expect(focused.values['currentPage'], isNull);

    final editor = LogEditorModel(owner, original: focused, id: logId)
      ..set('currentPage', 40);
    addTearDown(editor.dispose);
    expect(await editor.save(), isTrue);

    await owner.load(taskId);
    final log = owner.detail!.logs.single;
    expect(log.id, logId);
    expect(log.values['currentPage'], 40);
    expect(log.segments, [
      TimeSegment(now, now.add(const Duration(minutes: 20))),
    ]);
  });

  test(
    'Record progress before any focus creates the log with the session id',
    () async {
      var clock = now;
      final tasks = taskRepository();
      final aggregate = (await tasks.loadTask(
        TaskId(taskId),
        OccurrenceId(occurrenceId),
      )).value!;
      final model = FocusViewModel(
        store: () async => focus(),
        newLogId: const Uuid().v7,
        logs: () async => trackingRepository(),
        loadTask: tasks.loadTask,
        loadTaskInfo: (id) => loadFocusTaskInfo(trackingRepository(), id),
        setSubtask: (_, _, _) async => null,
        clock: () => clock,
      );
      addTearDown(model.dispose);
      await model.begin(aggregate);
      final logId = model.session!.logId;
      final owner = TrackingViewModel(
        trackingRepository(),
        newId: const Uuid().v7,
        clock: () => clock,
      );
      addTearDown(owner.dispose);
      await owner.load(taskId);

      final editor = LogEditorModel(owner, id: logId)
        ..set('currentPage', 10)
        ..set('duration', 600);
      addTearDown(editor.dispose);
      clock = now.add(const Duration(minutes: 30));
      expect(await editor.save(), isTrue);
      await owner.load(taskId);
      expect(owner.detail!.logs.single.id, logId);
    },
  );

  group('recording focus time is one transaction (REQ-GOL-046)', () {
    DateTime at(int minutes) => now.add(Duration(minutes: minutes));

    void execute(String sql) {
      final db = sqlite3.open(path);
      try {
        db.execute(sql);
      } finally {
        db.close();
      }
    }

    void failSessionWrites() => execute(
      'CREATE TRIGGER fail_session BEFORE INSERT ON focus_session '
      "BEGIN SELECT RAISE(ABORT, 'forced'); END",
    );
    void allowSessionWrites() => execute('DROP TRIGGER fail_session');

    RecordFocusTime recorder(TrackingRepository logs) => RecordFocusTime(
      sessions: focus(),
      logs: logs,
      newLogId: () => 'next-log',
      clock: () => now,
    );

    test('a failed session write keeps no segment, so reopening records '
        'the whole time', () async {
      await focus().save(session().start(now), now);
      final tracking = trackingRepository();
      failSessionWrites();

      await expectLater(
        recorder(tracking)
            .execute(FocusRecording((await focus().load())!.pause(at(10)))),
        throwsA(isA<TrackingFailure>()),
      );
      expect(await tracking.loadLogs({taskId}), isEmpty);
      expect((await focus().load())!.runningSince, now);

      // The application is opened again: nothing is kept from the failure.
      allowSessionWrites();
      await recorder(trackingRepository())
          .execute(FocusRecording((await focus().load())!.checkpoint(at(20))));

      final log = (await tracking.loadLogs({taskId})).single;
      expect(log.segments, [TimeSegment(now, at(20))]);
      expect(log.values['duration'], 20 * 60);
      expect((await focus().load())!.runningSince, at(20));
    });

    test('a retry after a failed write stores the time once', () async {
      await focus().save(session().start(now), now);
      final tracking = trackingRepository();
      var changes = 0;
      final subscription = tracking.changes.listen((_) => changes++);
      addTearDown(subscription.cancel);
      final record = recorder(tracking);
      final recording = FocusRecording(session().start(now).pause(at(10)));
      failSessionWrites();
      await expectLater(
        record.execute(recording),
        throwsA(isA<TrackingFailure>()),
      );
      await pumpEventQueue();
      expect(changes, 0);

      allowSessionWrites();
      await record.execute(recording);
      await pumpEventQueue();

      expect(changes, 1);
      final log = (await tracking.loadLogs({taskId})).single;
      expect(log.segments, [TimeSegment(now, at(10))]);
      expect(log.values['duration'], 10 * 60);
      expect((await focus().load())!.isRunning, isFalse);
    });

    test('time that no longer fits the log stores the new log id with the '
        'session', () async {
      final tracking = trackingRepository();
      final record = recorder(tracking);
      await record.execute(FocusRecording(session().start(now).pause(at(10))));

      await record.execute(
        FocusRecording(session().start(at(5)).pause(at(15))),
      );

      expect((await focus().load())!.logId, 'next-log');
      expect((await tracking.loadLogs({taskId})).map((l) => l.id), [
        'log',
        'next-log',
      ]);
    });

    test('a task without a Duration field still saves its session', () async {
      execute(
        "UPDATE tasks SET tracking_setup='"
        '${jsonEncode(encodeTrackingSetup(TrackingSetup(type: generalTaskType())))}'
        "'",
      );
      final tracking = trackingRepository();

      await recorder(tracking)
          .execute(FocusRecording(session().start(now).pause(at(10))));

      expect(await tracking.loadLogs({taskId}), isEmpty);
      expect((await focus().load())!.pausedRemaining.inMinutes, 15);
    });
  });

  test('leaving and then pausing records one segment, whose finish can '
      'still be edited (AC-GOL-007)', () async {
    var clock = now;
    final tasks = taskRepository();
    final model = FocusViewModel(
      store: () async => focus(),
      newLogId: const Uuid().v7,
      logs: () async => trackingRepository(),
      loadTask: tasks.loadTask,
      loadTaskInfo: (id) => loadFocusTaskInfo(trackingRepository(), id),
      setSubtask: (_, _, _) async => null,
      clock: () => clock,
    );
    addTearDown(model.dispose);
    await model.beginTask(taskId, 'Reading');
    await model.toggle();
    clock = now.add(const Duration(minutes: 5));
    await model.leave();
    clock = now.add(const Duration(minutes: 8));
    await model.toggle();

    final owner = TrackingViewModel(
      trackingRepository(),
      newId: const Uuid().v7,
      clock: () => clock,
    );
    addTearDown(owner.dispose);
    await owner.load(taskId);
    final log = owner.detail!.logs.single;
    expect(log.segments, [
      TimeSegment(now, now.add(const Duration(minutes: 8))),
    ]);
    expect(log.values['duration'], 8 * 60);
    final editor = LogEditorModel(owner, original: log);
    addTearDown(editor.dispose);
    expect(editor.offersFinish, isTrue);
  });

  group('a session without an occurrence (REQ-GOL-049)', () {
    FocusSession taskOnly() => FocusSession(taskId: taskId, logId: 'log');

    test('round-trips a null occurrence', () async {
      await focus().save(taskOnly().start(now), now);
      final restored = (await focus().load())!;
      expect(restored.occurrenceId, isNull);
      expect(restored.taskId, taskId);
      expect(restored.isRunning, isTrue);
    });

    test('survives its task occurrences being completed or deleted', () async {
      await focus().save(taskOnly(), now);
      final db = sqlite3.open(path);
      addTearDown(db.close);
      db.execute('PRAGMA foreign_keys=ON');
      db.execute('DELETE FROM task_occurrences WHERE id=?', [occurrenceId]);
      expect((await focus().load())!.occurrenceId, isNull);
    });

    test('focus of 25 minutes then ending leaves one 25 minute log '
        '(AC-GOL-005)', () async {
      var clock = now;
      final tasks = taskRepository();
      final model = FocusViewModel(
        store: () async => focus(),
        newLogId: const Uuid().v7,
        logs: () async => trackingRepository(),
        loadTask: tasks.loadTask,
        loadTaskInfo: (id) => loadFocusTaskInfo(trackingRepository(), id),
        setSubtask: (_, _, _) async => null,
        clock: () => clock,
      );
      addTearDown(model.dispose);

      expect(await model.beginTask(taskId, 'Reading'), isTrue);
      await model.toggle();
      clock = now.add(const Duration(minutes: 25));
      await model.end();

      final logs = await trackingRepository().loadLogs({taskId});
      expect(logs, hasLength(1));
      expect(logs.single.values['duration'], 25 * 60);
      expect(logs.single.segments, [
        TimeSegment(now, now.add(const Duration(minutes: 25))),
      ]);
      expect(await focus().load(), isNull);
    });

    test('is removed with its task', () async {
      await focus().save(taskOnly(), now);
      final db = sqlite3.open(path);
      addTearDown(db.close);
      db.execute('PRAGMA foreign_keys=ON');
      db.execute('DELETE FROM tasks WHERE id=?', [taskId]);
      expect(await focus().load(), isNull);
    });

    test(
      'the view model starts it and ends it when the task is finished',
      () async {
        final tasks = taskRepository();
        final model = viewModel(tasks);
        expect(await model.beginTask(taskId, 'Reading'), isTrue);
        expect(model.title, 'Reading');
        expect(model.aggregate, isNull);
        await model.toggle();
        expect((await focus().load())!.occurrenceId, isNull);

        final tracking = trackingRepository();
        final setup = (await tracking.loadDetail(taskId)).setup;
        final db = sqlite3.open(path);
        addTearDown(db.close);
        db.execute('UPDATE tasks SET tracking_setup=? WHERE id=?', [
          jsonEncode(encodeTrackingSetup(setup.finish(LocalDate(2026, 12, 3)))),
          taskId,
        ]);
        await model.load();
        expect(model.session, isNull);
        expect(await focus().load(), isNull);
      },
    );
  });
}
