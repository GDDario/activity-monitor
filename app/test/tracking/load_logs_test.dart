import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/time_segment.dart';

/// A calendar three hours behind UTC: its days begin at 03:00 UTC.
DateTime _startOfDay(LocalDate date) =>
    DateTime.utc(date.year, date.month, date.day, 3);

void main() {
  final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');
  // 10 to 16 January 2027.
  final week = LocalDateRange(LocalDate(2027, 1, 10), LocalDate(2027, 1, 16));
  final begins = DateTime.utc(2027, 1, 10, 3);
  final ends = DateTime.utc(2027, 1, 17, 3);
  const hour = Duration(hours: 1);
  const tick = Duration(microseconds: 500);

  Future<String> createDatabase() async {
    final dir = await Directory('../.scratches').createTemp('load-logs-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    for (final id in ['study', 'reading', 'other']) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES (?,'Task','2027-01-01',?)",
        [id, jsonEncode(encodeTrackingSetup(TrackingSetup(type: study)))],
      );
    }
    db.close();
    return path;
  }

  TrackingRepository open(String path) {
    final repository = TrackingRepository(TrackingDatabase(path));
    addTearDown(repository.dispose);
    return repository;
  }

  Future<void> save(
    TrackingRepository repository,
    String id, {
    String taskId = 'study',
    DateTime? at,
    List<(DateTime, DateTime)> segments = const [],
  }) => repository.saveLog(
    ActivityLog(
      id: id,
      taskId: taskId,
      recordedAt: at ?? segments.first.$1,
      type: study,
      values: const {'duration': 1},
      segments: [for (final (start, end) in segments) TimeSegment(start, end)],
    ),
    taskRevision: 0,
    now: DateTime.utc(2027, 3),
  );

  Future<List<String>> ids(
    TrackingRepository repository, {
    Set<String> tasks = const {'study', 'reading'},
    LocalDateRange? range,
  }) async => [
    for (final log in await repository.loadLogs(
      tasks,
      range: range,
      startOfDay: _startOfDay,
    ))
      log.id,
  ];

  group('loadLogs', () {
    test('returns every log of the given tasks, oldest first', () async {
      final repository = open(await createDatabase());
      await save(repository, 'late', at: DateTime.utc(2027, 2, 1));
      await save(
        repository,
        'early',
        taskId: 'reading',
        segments: [(DateTime.utc(2026, 5, 1, 8), DateTime.utc(2026, 5, 1, 9))],
      );
      await save(repository, 'unasked', taskId: 'other', at: begins);

      final logs = await repository.loadLogs({'study', 'reading'});

      expect(logs.map((l) => (l.id, l.taskId)), [
        ('early', 'reading'),
        ('late', 'study'),
      ]);
      expect(logs.first.segments, [
        TimeSegment(DateTime.utc(2026, 5, 1, 8), DateTime.utc(2026, 5, 1, 9)),
      ]);
      expect(logs.last.segments, isEmpty);
    });

    test(
      'keeps session instants inside the local dates of the range',
      () async {
        final repository = open(await createDatabase());
        await save(repository, 'before', at: begins.subtract(tick));
        await save(repository, 'first', at: begins);
        await save(repository, 'justAfterFirst', at: begins.add(tick));
        await save(repository, 'last', at: ends.subtract(tick));
        await save(repository, 'next', at: ends);
        await save(repository, 'justAfterNext', at: ends.add(tick));
        await save(repository, 'unasked', taskId: 'other', at: begins);

        expect(await ids(repository, range: week), [
          'first',
          'justAfterFirst',
          'last',
        ]);
      },
    );

    test('keeps logs with any segment overlapping the range, whole', () async {
      final repository = open(await createDatabase());
      await save(
        repository,
        'endsAtStart',
        segments: [(begins.subtract(hour), begins)],
      );
      await save(
        repository,
        'crossesStart',
        taskId: 'reading',
        segments: [(begins.subtract(hour), begins.add(tick))],
      );
      await save(
        repository,
        'laterSegment',
        segments: [
          (DateTime.utc(2027, 1, 2, 8), DateTime.utc(2027, 1, 2, 9)),
          (DateTime.utc(2027, 1, 12, 8), DateTime.utc(2027, 1, 12, 9)),
        ],
      );
      await save(repository, 'startsAtEnd', segments: [(ends, ends.add(hour))]);

      final logs = await repository.loadLogs(
        {'study', 'reading'},
        range: week,
        startOfDay: _startOfDay,
      );

      expect(logs.map((l) => l.id), ['laterSegment', 'crossesStart']);
      expect(logs.first.segments, hasLength(2));
      expect(logs.last.segments, hasLength(1));
    });

    test('a range to the last representable date has no end', () async {
      final repository = open(await createDatabase());
      await save(repository, 'before', at: begins.subtract(hour));
      await save(repository, 'after', at: ends);

      expect(
        await ids(
          repository,
          range: LocalDateRange(week.start, LocalDate(9999, 12, 31)),
        ),
        ['after'],
      );
    });

    test('no tasks have no logs', () async {
      final repository = open(await createDatabase());
      await save(repository, 'log', at: begins);

      expect(await ids(repository, tasks: const {}), isEmpty);
    });

    test('unavailable storage is a failure', () async {
      final repository = open('../.scratches/missing/none.db');

      await expectLater(
        repository.loadLogs({'study'}),
        throwsA(
          isA<TrackingFailure>().having(
            (e) => e.code,
            'code',
            'storageUnavailable',
          ),
        ),
      );
    });
  });

  group('loadSetups', () {
    test(
      'returns the setup of each task at the latest type revision',
      () async {
        final path = await createDatabase();
        final custom = TaskType(
          id: 'custom',
          name: 'Custom',
          icon: 'book',
          fields: const [],
        );
        final repository = open(path);
        await repository.saveType(custom);
        final db = sqlite3.open(path);
        db.execute('UPDATE tasks SET tracking_setup=? WHERE id=?', [
          jsonEncode(encodeTrackingSetup(TrackingSetup(type: custom))),
          'reading',
        ]);
        db.close();
        await repository.saveType(
          custom.copyWith(name: 'Renamed'),
          expected: 0,
        );

        final setups = await repository.loadSetups({
          'study',
          'reading',
          'missing',
        });

        expect(setups.keys, unorderedEquals(['study', 'reading']));
        expect(setups['study']!.type.id, study.id);
        expect(setups['reading']!.type.name, 'Renamed');
        expect(setups['reading']!.type.revision, 1);
        expect(setups['reading']!.history.single.type.name, 'Custom');
      },
    );
  });

  test('loading announces no change', () async {
    final repository = open(await createDatabase());
    final changes = <String>[];
    repository.changes.listen(changes.add);

    await repository.loadLogs({'study'});
    await repository.loadSetups({'study'});
    await pumpEventQueue();

    expect(changes, isEmpty);
  });

  test('a saved 23:50 session of 50 minutes gives 10 and 40 minutes '
      '(AC-GOL-003)', () async {
    final repository = open(await createDatabase());
    // 23:50 on 10 January to 00:40 on 11 January, on the 03:00 UTC calendar.
    final from = DateTime.utc(2027, 1, 11, 2, 50);
    await repository.saveLog(
      ActivityLog(
        id: 'late',
        taskId: 'study',
        recordedAt: from,
        type: study,
        values: const {'duration': 3000},
        segments: [TimeSegment(from, from.add(const Duration(minutes: 50)))],
      ),
      taskRevision: 0,
      now: DateTime.utc(2027, 3),
    );

    final logs = await repository.loadLogs({'study'});
    final saturday = LocalDate(2027, 1, 10), sunday = LocalDate(2027, 1, 11);
    expect(allocateLogTime(logs.single, startOfDay: _startOfDay), {
      saturday: 600.0,
      sunday: 2400.0,
    });

    final goal = Goal(
      id: GoalId('goal'),
      title: 'Study',
      measure: const GoalMeasure(GoalMeasureKind.time),
      cadence: GoalCadence.week,
      startDate: saturday,
      tasks: [GoalTaskLink(TaskId('study'))],
      targets: [GoalTarget(saturday, 3600)],
    );
    final activity = GoalActivity(logs: logs);
    double measured(LocalDate day) => measureGoal(
      goal,
      activity,
      LocalDateRange(day, day),
      startOfDay: _startOfDay,
    )!;
    expect(measured(saturday), 600);
    expect(measured(sunday), 2400);
  });
}
