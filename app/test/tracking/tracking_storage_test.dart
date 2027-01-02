import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/migrations/migration_0001_initial_schema.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/time_segment.dart';

void main() {
  test(
    'later catalog additions are announced once and retain stored tasks',
    () async {
      final dir = await Directory('../.scratches')
          .createTemp('tracking-catalog-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/test.db';
      final db = sqlite3.open(path);
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES ('task','Walk','2026-11-18')",
      );
      final ids = db
          .select('SELECT id,title FROM tasks')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      migrateDatabase(db);
      expect(db.select('PRAGMA user_version').single.values.single, 1);
      expect(
        db
            .select('SELECT id,title FROM tasks')
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
        ids,
      );
      expect(
        db
            .select('SELECT notice FROM task_types')
            .every((r) => r['notice'] == 0),
        true,
      );
      final added = TaskType(
        id: '01900000-0000-7000-8000-000000000098',
        name: 'Swimming',
        icon: 'fitness',
        builtin: true,
      );
      installBuiltinTaskTypes(db, [added]);
      expect(
        db
            .select('SELECT id,title FROM tasks')
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
        ids,
      );
      db.close();
      final repo = TrackingRepository(TrackingDatabase(path));
      addTearDown(repo.dispose);
      final noticed = (await repo.loadTypes()).singleWhere(
        (t) => t.id == added.id,
      );
      expect(noticed.notice, true);
      await repo.dismissNotice(noticed.id, noticed.revision);
      final reopened = sqlite3.open(path);
      installBuiltinTaskTypes(reopened, [added]);
      reopened.close();
      expect(
        (await repo.loadTypes()).singleWhere((t) => t.id == added.id).notice,
        false,
      );
    },
  );
  test(
    'catalog survives restart, defaults are immutable and visibility persists',
    () async {
      final dir = await Directory('../.scratches').createTemp('tracking-test-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/test.db';
      final db = sqlite3.open(path);
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks(id,title,start_date) VALUES ('task','Walk','2026-11-18')",
      );
      final before = db.select('SELECT COUNT(*) AS n FROM tasks').single['n'];
      migrateDatabase(db);
      expect(db.select('SELECT COUNT(*) AS n FROM tasks').single['n'], before);
      db.close();
      final repo = TrackingRepository(TrackingDatabase(path));
      final types = await repo.loadTypes();
      expect(types, hasLength(9));
      final book = types.firstWhere((t) => t.icon == 'book');
      await expectLater(
        repo.saveType(book.copyWith(name: 'Changed'), expected: book.revision),
        throwsA(isA<TrackingFailure>()),
      );
      await repo.setVisibility(book.id, true, book.revision);
      final restarted = TrackingRepository(TrackingDatabase(path));
      expect(
        (await restarted.loadTypes()).firstWhere((t) => t.id == book.id).hidden,
        isTrue,
      );
      await expectLater(
        repo.setVisibility(generalTaskType().id, true, 0),
        throwsA(isA<TrackingFailure>()),
      );
    },
  );
  test('custom schema rejects reused units and stale revisions', () async {
    final dir = await Directory('../.scratches').createTemp('tracking-test-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    db.close();
    final repo = TrackingRepository(TrackingDatabase(path));
    final type = TaskType(
      id: '01900000-0000-7000-8000-000000000099',
      name: 'Lifting',
      icon: 'fitness',
      fields: [
        TrackingField(
          id: 'weight',
          label: 'Weight',
          kind: FieldKind.number,
          scope: FieldScope.log,
          unit: 'kg',
        ),
      ],
    );
    await repo.saveType(type);
    await expectLater(
      repo.saveType(
        type.copyWith(
          fields: [
            TrackingField(
              id: 'weight',
              label: 'Weight',
              kind: FieldKind.number,
              scope: FieldScope.log,
              unit: 'lb',
            ),
          ],
        ),
        expected: 0,
      ),
      throwsA(isA<TrackingFailure>()),
    );
    await repo.saveType(type.copyWith(name: 'Strength'), expected: 0);
    await expectLater(
      repo.saveType(type.copyWith(name: 'Outdated'), expected: 0),
      throwsA(isA<TrackingFailure>()),
    );
    expect((await repo.loadTypes()).last.name, 'Strength');
  });
  group('time segments', () {
    final now = DateTime.utc(2026, 11, 20, 18);
    final first = TimeSegment(
      DateTime.utc(2026, 11, 20, 9),
      DateTime.utc(2026, 11, 20, 10),
    );
    final second = TimeSegment(
      DateTime.utc(2026, 11, 20, 10, 30),
      DateTime.utc(2026, 11, 20, 11, 30),
    );
    final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');

    Future<String> createTask(TaskType type) async {
      final dir = await Directory('../.scratches').createTemp('tracking-test-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/test.db';
      final db = sqlite3.open(path);
      migrateDatabase(db);
      if (!type.builtin) {
        db.execute(
          'INSERT INTO task_types(id,normalized_name,builtin,definition) VALUES (?,?,0,?)',
          [type.id, type.name.toLowerCase(), jsonEncode(encodeTaskType(type))],
        );
      }
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES ('task','Study','2026-11-18',?)",
        [jsonEncode(encodeTrackingSetup(TrackingSetup(type: type)))],
      );
      db.close();
      return path;
    }

    TrackingRepository open(String path) {
      final repo = TrackingRepository(TrackingDatabase(path));
      addTearDown(repo.dispose);
      return repo;
    }

    List<List<Object?>> storedSegments(String path) {
      final db = sqlite3.open(path);
      try {
        return [
          for (final row in db.select(
            'SELECT log_id,position,started_at_utc,ended_at_utc FROM task_activity_segments ORDER BY log_id,position',
          ))
            [...row.values],
        ];
      } finally {
        db.close();
      }
    }

    ActivityLog log(
      List<TimeSegment> segments, {
      TaskType? type,
      Map<String, Object?> values = const {'duration': 7200},
      int revision = 0,
    }) => ActivityLog(
      id: 'log',
      taskId: 'task',
      recordedAt: first.start,
      type: type ?? study,
      values: values,
      segments: segments,
      revision: revision,
    );

    Future<void> save(
      TrackingRepository repo,
      ActivityLog log, {
      int? expected,
    }) => repo.saveLog(log, taskRevision: 0, expected: expected, now: now);

    Matcher rejects(Map<String, String> fields) => throwsA(
      isA<TrackingFailure>()
          .having((e) => e.code, 'code', 'validation')
          .having((e) => e.fields, 'fields', fields),
    );

    test('a log with two segments survives restart unchanged', () async {
      final path = await createTask(study);
      await save(open(path), log([first, second]));

      final loaded = (await open(path).loadDetail('task')).logs.single;

      expect(loaded.segments, [first, second]);
      expect(loaded.recordedAt, first.start);
      expect(loaded.values, {'duration': 7200});
      expect(storedSegments(path), [
        ['log', 0, '2026-11-20T09:00:00.000Z', '2026-11-20T10:00:00.000Z'],
        ['log', 1, '2026-11-20T10:30:00.000Z', '2026-11-20T11:30:00.000Z'],
      ]);
    });

    test('saving a log again replaces its segments', () async {
      final path = await createTask(study);
      final repo = open(path);
      await save(repo, log([first, second]));

      await save(repo, log([second], values: {'duration': 3600}), expected: 0);

      final loaded = (await repo.loadDetail('task')).logs.single;
      expect(loaded.segments, [second]);
      expect(loaded.revision, 1);
      expect(storedSegments(path), hasLength(1));
    });

    test('deleting a log removes its segments', () async {
      final path = await createTask(study);
      final repo = open(path);
      await save(repo, log([first, second]));
      expect(storedSegments(path), hasLength(2));

      await repo.deleteLog(log([first, second]), 0);

      expect(storedSegments(path), isEmpty);
    });

    test('a segment ending in the future stores nothing', () async {
      final path = await createTask(study);
      final repo = open(path);
      final future = TimeSegment(
        now.subtract(const Duration(minutes: 1)),
        now.add(const Duration(minutes: 1)),
      );

      await expectLater(
        save(repo, log([first, future], values: {'duration': 60})),
        rejects({'segments': 'futureTime'}),
      );
      await expectLater(
        save(
          repo,
          log(
            [
              TimeSegment(
                now.add(const Duration(hours: 1)),
                now.add(const Duration(hours: 2)),
              ),
            ],
            values: {'duration': 60},
          ),
        ),
        rejects({'segments': 'futureTime'}),
      );

      expect((await repo.loadDetail('task')).logs, isEmpty);
      expect(storedSegments(path), isEmpty);
    });

    // An ActivityLog cannot hold these, so they are sent to the service.
    for (final (name, segments, code) in [
      (
        'overlapping',
        [
          first,
          TimeSegment(
            DateTime.utc(2026, 11, 20, 9, 30),
            DateTime.utc(2026, 11, 20, 11),
          ),
        ],
        'overlappingSegments',
      ),
      ('unordered', [second, first], 'unorderedSegments'),
    ]) {
      test('$name segments leave the stored log unchanged', () async {
        final path = await createTask(study);
        final repo = open(path);
        await save(repo, log([first, second]));
        final before = storedSegments(path);

        final result = await TrackingDatabase(path).request({
          'operation': 'saveLog',
          'log': {
            ...encodeActivityLog(log([first])),
            'segments': [
              for (final s in segments)
                {
                  'start': s.start.toIso8601String(),
                  'end': s.end.toIso8601String(),
                },
            ],
          },
          'taskRevision': 0,
          'expected': 0,
          'now': now.toIso8601String(),
        });

        expect(result, {
          'failure': 'validation',
          'fields': {'segments': code},
        });
        expect((await repo.loadDetail('task')).logs.single.revision, 0);
        expect(storedSegments(path), before);
      });
    }

    test(
      'only the first Duration field is limited to the segment span',
      () async {
        TrackingField duration(String id, String label) => TrackingField(
          id: id,
          label: label,
          kind: FieldKind.duration,
          scope: FieldScope.log,
          unit: 'seconds',
        );
        final type = TaskType(
          id: '01900000-0000-7000-8000-000000000097',
          name: 'Practice',
          icon: 'music',
          fields: [duration('played', 'Played'), duration('rested', 'Rested')],
        );
        final path = await createTask(type);
        final repo = open(path);
        ActivityLog practice(num played, num rested) => log(
          [first, second],
          type: type,
          values: {'played': played, 'rested': rested},
        );

        await expectLater(
          save(repo, practice(7201, 60)),
          rejects({'played': 'durationExceedsSpan'}),
        );
        expect((await repo.loadDetail('task')).logs, isEmpty);
        expect(storedSegments(path), isEmpty);

        await save(repo, practice(7200, 90000));
        expect((await repo.loadDetail('task')).logs.single.values, {
          'played': 7200,
          'rested': 90000,
        });
      },
    );
  });
}
