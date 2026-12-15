import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

void main() {
  final now = DateTime(2026, 11, 20, 18, 0, 30);
  DateTime at(int hour, [int minute = 0]) =>
      DateTime(2026, 11, 20, hour, minute);
  TimeSegment segment(DateTime start, DateTime end) => TimeSegment(start, end);
  final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');

  Future<TrackingViewModel> open([TaskType? type]) async {
    type ??= study;
    final dir = await Directory('../.scratches').createTemp('log-editor-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    db.execute(
      "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES ('task','Study','2026-11-18',?)",
      [jsonEncode(encodeTrackingSetup(TrackingSetup(type: type)))],
    );
    db.close();
    final repository = TrackingRepository(TrackingDatabase(path));
    addTearDown(repository.dispose);
    var ids = 0;
    final owner = TrackingViewModel(
      repository,
      newId: () => 'log${ids++}',
      clock: () => now,
    );
    addTearDown(owner.dispose);
    await owner.load('task');
    return owner;
  }

  LogEditorModel editor(TrackingViewModel owner, [ActivityLog? original]) {
    final model = LogEditorModel(owner, original: original);
    addTearDown(model.dispose);
    return model;
  }

  Future<List<ActivityLog>> stored(TrackingViewModel owner) async =>
      (await owner.repository.loadDetail('task')).logs;

  /// Stores a log directly and returns an editor over its reloaded copy.
  Future<LogEditorModel> editing(
    TrackingViewModel owner,
    List<TimeSegment> segments, {
    required num duration,
  }) async {
    await owner.repository.saveLog(
      ActivityLog(
        id: 'seed',
        taskId: 'task',
        recordedAt: segments.first.start,
        type: study,
        values: {'duration': duration},
        segments: segments,
      ),
      taskRevision: 0,
      now: now,
    );
    await owner.load('task');
    return editor(owner, owner.detail!.logs.single);
  }

  group('new session', () {
    test('starts now, to the minute, without finish or duration', () async {
      final model = editor(await open());

      expect(model.recordedAt, at(18));
      expect(model.finish, isNull);
      expect(model.offersFinish, isTrue);
      expect(model.values['duration'], isNull);
    });

    test(
      'with only a duration the start is now minus it and saving works',
      () async {
        final owner = await open();
        final model = editor(owner)..set('duration', 3600.0);

        expect(model.recordedAt, at(17));
        expect(model.errors, isEmpty);
        expect(await model.save(), isTrue);

        final log = (await stored(owner)).single;
        expect(log.segments, [segment(at(17), at(18))]);

        final again = editor(owner)..set('duration', 600.0);
        again.set('duration', 1800.0);
        expect(again.recordedAt, at(17, 30));
        again.set('duration', null);
        expect(again.recordedAt, at(18));
      },
    );

    test('a picked start is respected when the duration changes', () async {
      final model = editor(await open())
        ..changeDate(at(14))
        ..set('duration', 3600.0);

      expect(model.recordedAt, at(14));
    });

    test(
      'duration defaults to the span and follows start and finish',
      () async {
        final model = editor(await open())..changeDate(at(14));

        model.changeFinish(at(15));
        expect(model.values['duration'], 3600);

        model.changeFinish(at(15, 30));
        expect(model.values['duration'], 5400);

        model.changeDate(at(14, 30));
        expect(model.values['duration'], 3600);
      },
    );

    test('a lowered duration saves with the whole span as segment', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(14))
        ..changeFinish(at(15))
        ..set('duration', 2700.0);

      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.values['duration'], 2700);
      expect(log.segments, [segment(at(14), at(15))]);
    });

    test('a duration above the span is rejected and nothing saved', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(14))
        ..changeFinish(at(15))
        ..set('duration', 4200.0);

      expect(await model.save(), isFalse);

      expect(model.errors, {'duration': 'durationExceedsSpan'});
      expect(await stored(owner), isEmpty);
    });

    test('a typed duration is kept when the finish moves', () async {
      final model = editor(await open())
        ..changeDate(at(14))
        ..set('duration', 2700.0)
        ..changeFinish(at(15));

      model.changeFinish(at(16));

      expect(model.values['duration'], 2700);
    });

    test('a cleared duration is the span again', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(14))
        ..changeFinish(at(15))
        ..set('duration', 2700.0)
        ..set('duration', null);

      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.values['duration'], 3600);
      expect(log.segments, [segment(at(14), at(15))]);
    });

    for (final (name, finish) in [('before', at(13)), ('equal to', at(14))]) {
      test('a finish $name the start is rejected', () async {
        final owner = await open();
        final model = editor(owner)
          ..changeDate(at(14))
          ..changeFinish(finish);

        expect(await model.save(), isFalse);

        expect(model.errors, {'finish': 'finishBeforeStart'});
        expect(await stored(owner), isEmpty);
      });
    }

    test('without a finish, start plus duration form one segment', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(14))
        ..set('duration', 2700.0);

      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, [segment(at(14), at(14, 45))]);
      expect(log.values['duration'], 2700);
    });

    test('a removed finish leaves start plus duration', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(14))
        ..changeFinish(at(15))
        ..changeFinish(null);

      expect(await model.save(), isTrue);

      expect((await stored(owner)).single.segments, [segment(at(14), at(15))]);
    });

    for (final (name, duration) in [('no', null), ('a zero', 0.0)]) {
      test(
        'with $name duration and no finish only the start is kept',
        () async {
          final owner = await open();
          final model = editor(owner)
            ..changeDate(at(14))
            ..set('duration', duration);

          expect(await model.save(), isTrue);

          final log = (await stored(owner)).single;
          expect(log.segments, isEmpty);
          expect(log.recordedAt, at(14).toUtc());
        },
      );
    }

    for (final duration in [3600.0, 1e300]) {
      test(
        'a duration of $duration ending in the future is rejected',
        () async {
          final owner = await open();
          final model = editor(owner)
            ..changeDate(at(17, 30))
            ..set('duration', duration);

          expect(await model.save(), isFalse);

          expect(model.errors, {'segments': 'futureTime'});
          expect(await stored(owner), isEmpty);
        },
      );
    }

    test('a finish in the future is rejected', () async {
      final owner = await open();
      final model = editor(owner)
        ..changeDate(at(17))
        ..changeFinish(at(19));

      expect(await model.save(), isFalse);

      expect(model.errors, {'segments': 'futureTime'});
      expect(await stored(owner), isEmpty);
    });

    test('a start in the future is rejected', () async {
      final model = editor(await open())..changeDate(at(19));

      expect(await model.save(), isFalse);

      expect(model.errors, {'recordedAt': 'futureTime'});
    });

    test('a type without Duration records only the start', () async {
      final general = generalTaskType();
      final owner = await open(general);
      final model = editor(owner)
        ..changeDate(at(14))
        ..changeFinish(at(15));

      expect(model.offersFinish, isFalse);
      expect(model.finish, isNull);
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, isEmpty);
      expect(log.recordedAt, at(14).toUtc());
    });
  });

  group('editing a session with one segment', () {
    final whole = [segment(at(14), at(15))];

    test('shows its finish and keeps the segment unchanged', () async {
      final owner = await open();
      final model = await editing(owner, whole, duration: 3600);

      expect(model.finish, at(15));
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, whole);
      expect(log.values['duration'], 3600);
    });

    test('keeps the segment when only the duration changes', () async {
      final owner = await open();
      final model = await editing(owner, whole, duration: 3600);

      model.set('duration', 1800.0);
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, whole);
      expect(log.values['duration'], 1800);
    });

    test('rejects a duration raised above the segment', () async {
      final owner = await open();
      final model = await editing(owner, whole, duration: 1800);

      model.set('duration', 4200.0);
      expect(await model.save(), isFalse);

      expect(model.errors, {'duration': 'durationExceedsSpan'});
      expect((await stored(owner)).single.values['duration'], 1800);
    });

    test('moves the finish with the start', () async {
      final owner = await open();
      final model = await editing(owner, whole, duration: 1800);

      model.changeDate(at(12));

      expect(model.finish, at(13));
      expect(model.values['duration'], 1800);
      expect(await model.save(), isTrue);
      expect((await stored(owner)).single.segments, [segment(at(12), at(13))]);
    });

    test('an unlowered duration follows a new finish', () async {
      final model = await editing(await open(), whole, duration: 3600);

      model.changeFinish(at(16));

      expect(model.values['duration'], 7200);
    });

    test('a lowered duration is kept with a new finish', () async {
      final model = await editing(await open(), whole, duration: 1800);

      model.changeFinish(at(16));

      expect(model.values['duration'], 1800);
    });
  });

  group('editing a session with several segments', () {
    final parts = [segment(at(9), at(10)), segment(at(10, 30), at(11, 30))];

    test('keeps the segments when only the duration changes', () async {
      final owner = await open();
      final model = await editing(owner, parts, duration: 7200);

      expect(model.offersFinish, isFalse);
      model.changeFinish(at(17));
      model.set('duration', 5400.0);
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, parts);
      expect(log.values['duration'], 5400);
    });

    test('shifts every segment with the start, preserving gaps', () async {
      final owner = await open();
      final model = await editing(owner, parts, duration: 5400);

      model.changeDate(DateTime(2026, 11, 19, 8, 15));
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.segments, [
        segment(DateTime(2026, 11, 19, 8, 15), DateTime(2026, 11, 19, 9, 15)),
        segment(DateTime(2026, 11, 19, 9, 45), DateTime(2026, 11, 19, 10, 45)),
      ]);
      expect(log.recordedAt, DateTime(2026, 11, 19, 8, 15).toUtc());
      expect(log.values['duration'], 5400);
    });

    test('rejects a duration above the sum of the segments', () async {
      final owner = await open();
      final model = await editing(owner, parts, duration: 7200);

      model.set('duration', 7260.0);

      expect(await model.save(), isFalse);
      expect(model.errors, {'duration': 'durationExceedsSpan'});
    });

    test('a cleared duration is the sum of the segments', () async {
      final owner = await open();
      final model = await editing(owner, parts, duration: 5400);

      model.set('duration', null);
      expect(await model.save(), isTrue);

      final log = (await stored(owner)).single;
      expect(log.values['duration'], 7200);
      expect(log.segments, parts);
    });

    test('rejects a shift that ends in the future', () async {
      final owner = await open();
      final model = await editing(owner, parts, duration: 7200);

      model.changeDate(at(16));

      expect(await model.save(), isFalse);
      expect(model.errors, {'segments': 'futureTime'});
      expect((await stored(owner)).single.segments, parts);
    });
  });
}
