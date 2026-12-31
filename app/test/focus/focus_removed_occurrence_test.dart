import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/focus_database.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

/// The focus session of a future occurrence that is physically deleted
/// (REQ-GOL-012, REQ-GOL-046, REQ-GOL-049).
void main() {
  final start = DateTime.utc(2026, 12, 3, 12);
  final today = LocalDate(2026, 12, 3);
  final future = LocalDate(2026, 12, 5);
  final taskId = TaskId('task');
  final todayId = OccurrenceId('today');

  late String path;
  late DateTime now;
  late LocalTaskRepository tasks;
  late TrackingRepository tracking;
  late FocusRepository focus;
  late FocusViewModel model;

  void at(int minutes) => now = start.add(Duration(minutes: minutes));
  TimeSegment segment(int from, int to) => TimeSegment(
    start.add(Duration(minutes: from)),
    start.add(Duration(minutes: to)),
  );

  void execute(String sql) {
    final db = sqlite3.open(path);
    try {
      db.execute('PRAGMA foreign_keys=ON');
      db.execute(sql);
    } finally {
      db.close();
    }
  }

  FocusViewModel viewModel() => FocusViewModel(
    store: () async => focus,
    newLogId: const Uuid().v7,
    logs: () async => tracking,
    loadTask: tasks.loadTask,
    loadTaskInfo: (id) => loadFocusTaskInfo(tracking, id),
    setSubtask: (_, _, _) async => null,
    clock: () => now,
  );

  setUp(() async {
    final dir = await Directory('../.scratches').createTemp('focus-removed-');
    addTearDown(() => dir.delete(recursive: true));
    path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    db.close();
    now = start;
    tasks = LocalTaskRepository(TaskDatabase(path: path));
    addTearDown(tasks.dispose);
    tracking = TrackingRepository(TrackingDatabase(path), clock: () => now);
    addTearDown(tracking.dispose);
    focus = FocusRepository(FocusDatabase(path: path));
    final saved =
        await SaveTask(tasks, newId: const Uuid().v7, clock: () => now).execute(
          TaskDraft(
            taskId: taskId,
            occurrenceId: todayId,
            date: today,
            title: 'Reading',
            cadence: TaskCadence.daily,
            recurrenceEnabled: true,
            tracking: TrackingSetup(
              type: builtinTaskTypes().firstWhere(
                (t) =>
                    t.sessionDurationField != null &&
                    validateTrackingHistory(
                      TrackingSetup(type: t),
                      const [],
                    ).isEmpty,
              ),
            ),
          ),
          requestedRange: LocalDateRange(today, future),
        );
    expect(saved.isSuccess, isTrue);
    model = viewModel();
    addTearDown(() => model.dispose());
  });

  /// Starts a running session on the occurrence two days from today.
  Future<void> running() async {
    final db = sqlite3.open(path);
    final id =
        db.select('SELECT id FROM task_occurrences WHERE scheduled_date=?', [
              future.toString(),
            ]).single['id']
            as String;
    db.close();
    final aggregate = (await tasks.loadTask(taskId, OccurrenceId(id))).value!;
    expect(await model.begin(aggregate), isTrue);
    await model.toggle();
    expect(model.failure, isNull);
    expect(model.session!.isRunning, isTrue);
  }

  Future<bool> editSeries() async {
    final current = (await tasks.loadTask(taskId, todayId)).value!;
    final saved =
        await SaveTask(tasks, newId: const Uuid().v7, clock: () => now).execute(
          TaskDraft.fromAggregate(current).copyWith(recurrenceEnabled: false),
        );
    return saved.isSuccess;
  }

  Future<bool> finishTask() async {
    final revision = (await tracking.loadDetail(taskId.value)).revision;
    try {
      await tracking.lifecycle(taskId.value, revision, true, today.toString());
      return true;
    } on TrackingFailure {
      return false;
    }
  }

  Future<List<TimeSegment>> recorded() async => [
    for (final log in await tracking.loadLogs({taskId.value})) ...log.segments,
  ];

  Future<void> expectEnded(List<TimeSegment> segments) async {
    expect(model.failure, isNull);
    expect(model.session, isNull);
    expect(await focus.load(), isNull);
    expect(await recorded(), segments);
    final logs = await tracking.loadLogs({taskId.value});
    expect(
      logs.fold<num>(0, (sum, l) => sum + (l.values['duration'] as num)),
      segments.fold<int>(0, (sum, s) => sum + s.duration.inSeconds),
    );
  }

  for (final (way, remove) in <(String, Future<bool> Function())>[
    ('editing the series', editSeries),
    ('finishing the task', finishTask),
  ]) {
    test('$way ends the session and keeps its time', () async {
      await running();
      at(10);
      final logId = model.session!.logId;
      expect(await remove(), isTrue);
      expect(await focus.load(), isNull, reason: 'the row is gone');

      model.dispose();
      model = viewModel();
      at(15);
      await model.load();
      await expectEnded([segment(0, 10)]);

      await model.load();
      expect(await recorded(), [segment(0, 10)]);
      expect((await tracking.loadLogs({taskId.value})).single.id, logId);
    });

    test('$way rolls back when the focus segment fails to save', () async {
      await running();
      at(10);
      final before = (await focus.load())!;
      final revision = (await tracking.loadDetail(taskId.value)).revision;
      execute(
        'CREATE TRIGGER fail_log BEFORE INSERT ON task_activity_logs '
        "BEGIN SELECT RAISE(ABORT, 'forced'); END",
      );

      expect(await remove(), isFalse);
      expect((await focus.load())?.runningSince, before.runningSince);
      expect(await recorded(), isEmpty);
      expect((await tracking.loadDetail(taskId.value)).revision, revision);
      expect(
        (await tasks.loadTask(
          taskId,
          OccurrenceId(before.occurrenceId!),
        )).isSuccess,
        isTrue,
      );

      execute('DROP TRIGGER fail_log');
      expect(await remove(), isTrue);
      await model.load();
      await expectEnded([segment(0, 10)]);
    });
  }

  for (final (name, command)
      in <(String, Future<void> Function(FocusViewModel))>[
        ('pause', (m) => m.toggle()),
        ('end', (m) => m.end()),
        ('leave', (m) => m.leave()),
      ]) {
    test('$name before the reload loses nothing', () async {
      await running();
      at(10);
      expect(await finishTask(), isTrue);

      at(15);
      await command(model);
      await expectEnded([segment(0, 10)]);

      await model.load();
      await expectEnded([segment(0, 10)]);
    });
  }

  test('a stop that failed before the deletion is recorded too', () async {
    await running();
    at(5);
    execute(
      'CREATE TRIGGER fail_session BEFORE INSERT ON focus_session '
      "BEGIN SELECT RAISE(ABORT, 'forced'); END",
    );
    await model.leave();
    expect(model.failure, isNotNull);
    execute('DROP TRIGGER fail_session');
    at(8);
    expect(await finishTask(), isTrue);

    await model.load();
    await expectEnded([segment(0, 8)]);
    expect(await tracking.loadLogs({taskId.value}), hasLength(1));
  });

  test(
    'a running checkpoint keeps its log and ends at the interval limit',
    () async {
      await running();
      at(5);
      await model.leave();
      final logId = (await tracking.loadLogs({taskId.value})).single.id;
      at(30);
      expect(await editSeries(), isTrue);

      model.dispose();
      model = viewModel();
      await model.load();
      await expectEnded([segment(0, 25)]);
      expect((await tracking.loadLogs({taskId.value})).single.id, logId);
    },
  );

  test('a paused session clears without adding time', () async {
    await running();
    at(5);
    await model.toggle();
    at(10);
    expect(await finishTask(), isTrue);

    await model.load();
    await expectEnded([segment(0, 5)]);
  });

  test('a deleted focus log is replaced by a new one', () async {
    await running();
    at(5);
    await model.leave();
    final first = (await tracking.loadLogs({taskId.value})).single;
    await tracking.deleteLog(
      first,
      (await tracking.loadDetail(taskId.value)).revision,
    );
    at(10);
    expect(await finishTask(), isTrue);

    await model.load();
    await expectEnded([segment(5, 10)]);
    expect(
      (await tracking.loadLogs({taskId.value})).single.id,
      isNot(first.id),
    );
  });

  test('a session goes on after its log is deleted', () async {
    await running();
    at(5);
    await model.leave();
    final first = (await tracking.loadLogs({taskId.value})).single;
    await tracking.deleteLog(
      first,
      (await tracking.loadDetail(taskId.value)).revision,
    );
    at(10);
    await model.toggle();

    expect(model.failure, isNull);
    expect(model.session!.isRunning, isFalse);
    final log = (await tracking.loadLogs({taskId.value})).single;
    expect(log.id, isNot(first.id));
    expect(log.id, model.session!.logId);
  });

  test('a deleted task just clears the session', () async {
    await running();
    at(10);
    execute("DELETE FROM tasks WHERE id='task'");

    await model.load();
    expect(model.failure, isNull);
    expect(model.session, isNull);
  });
}
