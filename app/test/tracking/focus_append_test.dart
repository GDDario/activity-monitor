import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/time_segment.dart';

void main() {
  final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');
  final nine = DateTime.utc(2026, 11, 20, 9);
  final now = DateTime.utc(2026, 11, 20, 18);

  /// A segment starting [from] after 09:00 and lasting [length].
  TimeSegment segment(
    Duration from, [
    Duration length = const Duration(hours: 1),
  ]) => TimeSegment(nine.add(from), nine.add(from + length));
  final first = segment(Duration.zero);
  final second = segment(const Duration(minutes: 90));

  Future<String> createDatabase(TaskType type) async {
    final dir = await Directory('../.scratches').createTemp('focus-append-');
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
    for (final id in ['task', 'other']) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES (?,'Study','2026-11-18',?)",
        [id, jsonEncode(encodeTrackingSetup(TrackingSetup(type: type)))],
      );
    }
    db.close();
    return path;
  }

  TrackingRepository open(String path) {
    final repo = TrackingRepository(TrackingDatabase(path));
    addTearDown(repo.dispose);
    return repo;
  }

  Future<void> append(
    TrackingRepository repo,
    TimeSegment segment, {
    String taskId = 'task',
  }) => repo.appendFocusSegment(taskId: taskId, logId: 'log', segment: segment);

  Future<ActivityLog> storedLog(TrackingRepository repo) async =>
      (await repo.loadDetail('task')).logs.single;

  /// Every stored log and segment row.
  List<List<Object?>> storedRows(String path) {
    final db = sqlite3.open(path);
    try {
      return [
        for (final table in ['task_activity_logs', 'task_activity_segments'])
          for (final row in db.select('SELECT * FROM $table ORDER BY 1,2'))
            [...row.values],
      ];
    } finally {
      db.close();
    }
  }

  Matcher fails(String code) =>
      throwsA(isA<TrackingFailure>().having((e) => e.code, 'code', code));

  test('two appended hours make one log of two hours', () async {
    final path = await createDatabase(study);
    final repo = open(path);

    await append(repo, first);
    await append(repo, second);

    final log = await storedLog(open(path));
    expect(log.id, 'log');
    expect(log.type.id, study.id);
    expect(log.values, {'duration': 7200});
    expect(log.segments, [first, second]);
    expect(log.recordedAt, first.start);
    expect(log.occurrenceId, isNull);
    expect(log.revision, 1);
  });

  test('repeating a segment start changes nothing', () async {
    final path = await createDatabase(study);
    final repo = open(path);
    await append(repo, first);
    await append(repo, second);
    final before = storedRows(path);

    await append(repo, first);
    await append(repo, second);
    await append(
      repo,
      segment(const Duration(minutes: 90), const Duration(hours: 2)),
    );

    expect(storedRows(path), before);
  });

  test('a task without a Duration field stores nothing', () async {
    final path = await createDatabase(generalTaskType());

    await expectLater(append(open(path), first), fails('noDurationField'));

    expect(storedRows(path), isEmpty);
  });

  test('an unknown task stores nothing', () async {
    final path = await createDatabase(study);

    await expectLater(
      append(open(path), first, taskId: 'missing'),
      fails('notFound'),
    );

    expect(storedRows(path), isEmpty);
  });

  test('a log of another task is not appended to', () async {
    final path = await createDatabase(study);
    final repo = open(path);
    await append(repo, first);
    final before = storedRows(path);

    await expectLater(append(repo, second, taskId: 'other'), fails('conflict'));

    expect(storedRows(path), before);
  });

  test('a segment overlapping the stored time is not appended', () async {
    final path = await createDatabase(study);
    final repo = open(path);
    await append(repo, first);
    final before = storedRows(path);

    await expectLater(
      append(repo, segment(const Duration(minutes: 30))),
      fails('conflict'),
    );

    expect(storedRows(path), before);
  });

  test('an earlier segment is stored in order of start', () async {
    final repo = open(await createDatabase(study));
    await append(repo, second);

    await append(repo, first);

    final log = await storedLog(repo);
    expect(log.segments, [first, second]);
    expect(log.recordedAt, first.start);
    expect(log.values, {'duration': 7200});
  });

  test('appending keeps other values and a lowered duration', () async {
    final repo = open(await createDatabase(study));
    await append(repo, first);
    final focused = await storedLog(repo);
    await repo.saveLog(
      ActivityLog(
        id: focused.id,
        taskId: focused.taskId,
        recordedAt: focused.recordedAt,
        type: focused.type,
        values: const {'duration': 2700, 'sessionNotes': 'Chapter 2'},
        segments: focused.segments,
        revision: focused.revision,
      ),
      taskRevision: 0,
      expected: focused.revision,
      now: now,
    );

    await append(repo, second);

    final log = await storedLog(repo);
    expect(log.values, {'duration': 6300, 'sessionNotes': 'Chapter 2'});
    expect(log.revision, 2);
  });

  test('only the first Duration field receives focus time', () async {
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
    final repo = open(await createDatabase(type));

    await append(repo, first);

    expect((await storedLog(repo)).values, {'played': 3600});
  });

  test('sub-second segments never exceed the span they add up to', () async {
    final repo = open(await createDatabase(study));
    var from = Duration.zero;
    // 0.1 + 0.2 is already greater than 0.3 in floating point.
    for (final milliseconds in [100, 200, 700, 1, 333, 999, 3, 457]) {
      await append(repo, segment(from, Duration(milliseconds: milliseconds)));
      from += const Duration(seconds: 2);
      final log = await storedLog(repo);

      // Saving checks the duration against the span exactly.
      await repo.saveLog(
        log,
        taskRevision: 0,
        expected: log.revision,
        now: now,
      );
    }
    expect((await storedLog(repo)).values, {'duration': 2.793});
  });

  group('adjoining time of one focus run (AC-GOL-007)', () {
    TimeSegment minutes(int from, int to) =>
        segment(Duration(minutes: from), Duration(minutes: to - from));

    test('extends the stored segment and adds only the new time', () async {
      final path = await createDatabase(study);
      final repo = open(path);
      await append(repo, minutes(0, 5));

      await append(repo, minutes(5, 8));

      final log = await storedLog(open(path));
      expect(log.segments, [minutes(0, 8)]);
      expect(log.values, {'duration': 480});
      expect(log.recordedAt, nine);
      expect(log.revision, 1);
    });

    test('extends it again and again', () async {
      final repo = open(await createDatabase(study));

      await append(repo, minutes(0, 5));
      await append(repo, minutes(5, 8));
      await append(repo, minutes(8, 12));

      final log = await storedLog(repo);
      expect(log.segments, [minutes(0, 12)]);
      expect(log.values, {'duration': 720});
    });

    test('a retry after the extension changes nothing', () async {
      final path = await createDatabase(study);
      final repo = open(path);
      await append(repo, minutes(0, 5));
      await append(repo, minutes(5, 8));
      final before = storedRows(path);

      await append(repo, minutes(5, 8));
      await append(repo, minutes(0, 5));

      expect(storedRows(path), before);
    });

    test('time inside a segment with another end is a conflict', () async {
      final path = await createDatabase(study);
      final repo = open(path);
      await append(repo, minutes(0, 8));
      final before = storedRows(path);

      await expectLater(append(repo, minutes(5, 7)), fails('conflict'));
      await expectLater(append(repo, minutes(5, 9)), fails('conflict'));

      expect(storedRows(path), before);
    });

    test('an extension into the following segment is a conflict', () async {
      final path = await createDatabase(study);
      final repo = open(path);
      await append(repo, minutes(0, 5));
      await append(repo, minutes(7, 9));
      final before = storedRows(path);

      await expectLater(append(repo, minutes(5, 8)), fails('conflict'));

      expect(storedRows(path), before);
    });

    test('a real pause keeps the segments apart', () async {
      final repo = open(await createDatabase(study));

      await append(repo, minutes(0, 5));
      await append(repo, minutes(6, 8));

      expect((await storedLog(repo)).segments, [minutes(0, 5), minutes(6, 8)]);
    });

    /// Saves the log as the user would, with [time] and [duration] seconds.
    Future<void> edit(
      TrackingRepository repo,
      TimeSegment time,
      num duration,
    ) async {
      final log = await storedLog(repo);
      await repo.saveLog(
        ActivityLog(
          id: log.id,
          taskId: log.taskId,
          recordedAt: time.start,
          type: log.type,
          values: {'duration': duration},
          segments: [time],
          revision: log.revision,
        ),
        taskRevision: 0,
        expected: log.revision,
        now: now,
      );
    }

    for (final (name, time, duration, expected, total)
        in <(String, TimeSegment, num, List<TimeSegment>, num)>[
          (
            'a lowered duration is extended',
            minutes(0, 5),
            120,
            [minutes(0, 8)],
            300,
          ),
          (
            'a moved start is extended',
            minutes(2, 5),
            180,
            [minutes(2, 8)],
            360,
          ),
          (
            'an earlier finish leaves a gap',
            minutes(0, 4),
            240,
            [minutes(0, 4), minutes(5, 8)],
            420,
          ),
        ]) {
      test('after the user edited the log, $name', () async {
        final repo = open(await createDatabase(study));
        await append(repo, minutes(0, 5));
        await edit(repo, time, duration);

        await append(repo, minutes(5, 8));

        final log = await storedLog(repo);
        expect(log.segments, expected);
        expect(log.values, {'duration': total});
      });
    }
  });

  group('a type with required log fields', () {
    final book = builtinTaskTypes().singleWhere((t) => t.name == 'Book');

    test('the focus log is created with the required fields empty', () async {
      final repo = open(await createDatabase(book));

      await append(repo, first);
      await append(repo, second);

      final log = await storedLog(repo);
      expect(log.values, {'duration': 7200});
      expect(log.segments, [first, second]);
      expect(log.type.id, book.id);
    });

    test('a later user save requires them', () async {
      final repo = open(await createDatabase(book));
      await append(repo, first);
      final focused = await storedLog(repo);
      ActivityLog edited(Map<String, Object?> values) => ActivityLog(
        id: focused.id,
        taskId: focused.taskId,
        recordedAt: focused.recordedAt,
        type: focused.type,
        values: values,
        segments: focused.segments,
        revision: focused.revision,
      );
      Future<void> save(ActivityLog log) => repo.saveLog(
        log,
        taskRevision: 0,
        expected: focused.revision,
        now: now,
      );

      await expectLater(
        save(edited({'duration': 3600, 'rereadPages': 2})),
        throwsA(
          isA<TrackingFailure>()
              .having((e) => e.code, 'code', 'validation')
              .having((e) => e.fields, 'fields', {'currentPage': 'required'}),
        ),
      );

      await save(edited({'duration': 3600, 'currentPage': 20}));
      expect((await storedLog(repo)).values['currentPage'], 20);
    });

    test('metrics ignore the missing value', () async {
      final repo = open(await createDatabase(book));
      await append(repo, first);
      final detail = await repo.loadDetail('task');

      final metrics = trackingMetrics(detail.setup, detail.logs);

      expect(
        metrics
            .singleWhere((m) => m.id == 'currentPage')
            .summarize(MetricSummary.latest),
        isNull,
      );
      expect(
        metrics
            .singleWhere((m) => m.id == 'duration')
            .summarize(MetricSummary.total),
        3600,
      );
    });
  });
}
