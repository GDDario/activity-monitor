import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/focus_database.dart';
import 'package:app/data/services/task_database.dart';
import 'package:app/data/repositories/local_task_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/domain/use_cases/ensure_task_occurrences.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/reminder_preference.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/time_window.dart';
import 'package:app/domain/value_objects/weekly_days.dart';

/// Runs [afterFutureRead] between the edit's read and its commit.
class _RacingRepository extends LocalTaskRepository {
  _RacingRepository(super.database);
  Future<void> Function()? afterFutureRead;
  Future<void> Function()? afterTaskRead;

  @override
  Future<TaskResult<TaskAggregate>> loadTask(
    TaskId taskId,
    OccurrenceId occurrenceId,
  ) async {
    final result = await super.loadTask(taskId, occurrenceId);
    final hook = afterTaskRead;
    afterTaskRead = null;
    await hook?.call();
    return result;
  }

  @override
  Future<TaskResult<List<TaskOccurrence>>> loadFutureOccurrences(
    TaskId taskId,
    LocalDate after,
  ) async {
    final result = await super.loadFutureOccurrences(taskId, after);
    final hook = afterFutureRead;
    afterFutureRead = null;
    await hook?.call();
    return result;
  }
}

void main() {
  late Directory directory;
  late _RacingRepository repo;
  late LocalTaskRepository generator;
  var next = 0;
  String newId() => 'race-${next++}';

  // 2026-01-30 is a Friday; 2026-02-02 is a Monday.
  final today = LocalDate(2026, 1, 30);
  final monday = LocalDate(2026, 2, 2);
  final tuesday = LocalDate(2026, 2, 3);
  final wednesday = LocalDate(2026, 2, 4);
  final thursday = LocalDate(2026, 2, 5);

  final now = DateTime.utc(2026, 1, 30, 12);
  SaveTask save() => SaveTask(repo, newId: newId, clock: () => now);

  setUp(() {
    directory = Directory(
      '../.scratches/task-edit-race-${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);
    final path = '${directory.path}/tasks.sqlite';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    db.close();
    repo = _RacingRepository(TaskDatabase(path: path));
    generator = LocalTaskRepository(TaskDatabase(path: path));
  });
  tearDown(() async {
    await repo.dispose();
    await generator.dispose();
    directory.deleteSync(recursive: true);
  });

  Future<TaskAggregate> create(TaskDraft Function(TaskDraft) change) async =>
      (await save().execute(
        change(
          TaskDraft.newTask(
            date: today,
            newId: newId,
          ).copyWith(title: 'Task', cadence: TaskCadence.daily),
        ),
      )).value!.aggregate;

  Future<List<TaskAggregate>> ensure(LocalDate from, LocalDate through) async =>
      (await EnsureTaskOccurrences(
        generator,
        newId: newId,
      ).execute(LocalDateRange(from, through))).value!;

  Future<List<TaskOccurrence>> future(TaskAggregate a) async =>
      (await generator.loadFutureOccurrences(a.task.id, today)).value!;

  Future<void> change(
    TaskAggregate a,
    TaskOccurrence Function(TaskOccurrence) edit,
  ) async {
    final result = await generator.applyOccurrenceChange(
      PreparedOccurrenceChange(
        before: a.occurrence,
        after: edit(a.occurrence).copyWith(revision: a.occurrence.revision + 1),
        expected: a.expected,
      ),
    );
    expect(result.isSuccess, true);
  }

  test(
    'daily to one-time removes a concurrent slot and reports its date',
    () async {
      final a = await create((d) => d);
      repo.afterFutureRead = () async => ensure(monday, monday);

      final result = await save().execute(
        TaskDraft.fromAggregate(a).copyWith(cadence: TaskCadence.oneTime),
      );

      expect(result.isSuccess, true);
      expect(await future(a), isEmpty);
      expect(result.value!.receipt.affectedDates, contains(monday));
    },
  );

  test('a removed weekday leaves no concurrent slot behind', () async {
    final a = await create(
      (d) => d.copyWith(
        cadence: TaskCadence.weekly,
        weeklyDays: WeeklyDays(1 | 16),
      ),
    );
    repo.afterFutureRead = () async => ensure(monday, thursday);

    final result = await save().execute(
      TaskDraft.fromAggregate(a).copyWith(weeklyDays: WeeklyDays(8)),
    );

    expect(result.isSuccess, true);
    expect(result.value!.receipt.affectedDates, contains(monday));
    await ensure(monday, thursday);
    expect((await future(a)).map((o) => o.scheduledDate), [thursday]);
  });

  for (final requested in [false, true]) {
    test(
      'concurrent slots keep their identity and receive the new window and '
      'reminder ${requested ? 'in the requested range' : 'outside the requested range'}',
      () async {
        final a = await create(
          (d) => d.copyWith(
            timeWindow: TimeWindow(600, 630),
            reminder: ReminderPreference(5),
          ),
        );
        final focus = FocusRepository(
          FocusDatabase(path: '${directory.path}/tasks.sqlite'),
        );
        late Map<LocalDate, TaskOccurrence> before;
        late FocusSession session;
        repo.afterFutureRead = () async {
          before = {
            for (final slot in await ensure(monday, tuesday))
              slot.occurrence.scheduledDate: slot.occurrence,
          };
          session = FocusSession(
            taskId: a.task.id.value,
            occurrenceId: before[monday]!.id.value,
            logId: newId(),
          ).start(now);
          await focus.save(session, now);
        };

        final result = await save().execute(
          TaskDraft.fromAggregate(a).copyWith(
            timeWindow: TimeWindow(700, 730),
            reminder: ReminderPreference(15),
          ),
          requestedRange: requested ? LocalDateRange(monday, tuesday) : null,
        );

        expect(result.isSuccess, true);
        final slots = await future(a);
        expect(slots.map((o) => o.scheduledDate).toSet(), {monday, tuesday});
        for (final slot in slots) {
          expect(slot.timeWindow, TimeWindow(700, 730));
          expect(slot.reminder, ReminderPreference(15));
          final previous = before[slot.scheduledDate]!;
          expect(slot.id, previous.id);
          expect(slot.revision, previous.revision + 1);
        }
        final running = await focus.load();
        expect(running?.occurrenceId, session.occurrenceId);
        expect(running?.logId, session.logId);
        expect(running?.runningSince, session.runningSince);
        expect(running?.endsAt, session.endsAt);
      },
    );
  }

  test('completed, moved and deleted concurrent slots are kept', () async {
    final a = await create((d) => d);
    repo.afterFutureRead = () async {
      final slots = {
        for (final s in await ensure(monday, thursday))
          s.occurrence.scheduledDate: s,
      };
      final now = DateTime.utc(2026, 1, 30, 12);
      await change(
        slots[monday]!,
        (o) => o.copyWith(completed: true, completedAtUtc: now),
      );
      await change(
        slots[tuesday]!,
        (o) => o.copyWith(
          effectiveDate: LocalDate(2026, 2, 10),
          isScheduleException: true,
        ),
      );
      await change(
        slots[wednesday]!,
        (o) => o.copyWith(deletedAtUtc: now, isScheduleException: true),
      );
    };

    final result = await save().execute(
      TaskDraft.fromAggregate(a).copyWith(cadence: TaskCadence.oneTime),
    );

    expect(result.isSuccess, true);
    final kept = (await future(a)).map((o) => o.scheduledDate).toSet();
    expect(kept, containsAll([monday, tuesday]));
    expect(kept, isNot(contains(thursday)));
    final db = sqlite3.open('${directory.path}/tasks.sqlite');
    expect(
      db.select(
        'SELECT id FROM task_occurrences WHERE scheduled_date=? AND deleted_at_utc IS NOT NULL',
        [wednesday.toString()],
      ),
      hasLength(1),
    );
    db.close();
  });

  test('a title edit keeps the concurrent slot', () async {
    final a = await create((d) => d);
    late String inserted;
    // A title edit reads no future slots, so race right after its first read.
    repo.afterTaskRead = () async =>
        inserted = (await ensure(monday, monday)).single.occurrence.id.value;

    final result = await save().execute(
      TaskDraft.fromAggregate(a).copyWith(title: 'Renamed'),
    );

    expect(result.isSuccess, true);
    expect((await future(a)).single.id.value, inserted);
  });
}
