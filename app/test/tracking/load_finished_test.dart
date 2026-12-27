import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';

void main() {
  late String path;
  late Directory dir;

  setUp(() async {
    dir = await Directory('../.scratches').createTemp('load-finished-');
    path = '${dir.path}/test.db';
  });
  tearDown(() => dir.delete(recursive: true));

  void seed(void Function(Database db) rows) {
    final db = sqlite3.open(path);
    migrateDatabase(db);
    rows(db);
    db.close();
  }

  void task(Database db, String id, String title, TrackingSetup setup) =>
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES (?,?,'2027-01-01',?)",
        [id, title, jsonEncode(encodeTrackingSetup(setup))],
      );

  void log(Database db, String id, String taskId, String at) => db.execute(
    "INSERT INTO task_activity_logs(id,task_id,recorded_at,revision,payload) VALUES (?,?,?,0,'{}')",
    [id, taskId, at],
  );

  TrackingRepository repository() {
    final repository = TrackingRepository(TrackingDatabase(path));
    addTearDown(repository.dispose);
    return repository;
  }

  test('finished tasks come by title with type and last activity', () async {
    final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');
    final closed = [TrackingClosure(LocalDate(2027, 1, 1), null)];
    seed((db) {
      task(db, 'b', 'Walking', TrackingSetup(closures: closed));
      task(db, 'a', 'English', TrackingSetup(type: study, closures: closed));
      task(db, 'c', 'Cooking', TrackingSetup());
      // Stored instants of different precision do not sort as text.
      log(db, '1', 'a', '2027-01-03T10:00:00.000Z');
      log(db, '2', 'a', '2027-01-05T08:00:00.000500Z');
      log(db, '3', 'a', '2027-01-05T08:00:00.000Z');
      log(db, '4', 'a', '2027-01-02T10:00:00.000Z');
      log(db, '5', 'c', '2027-02-01T10:00:00.000Z');
    });

    final finished = await repository().loadFinished();

    expect(
      [for (final t in finished) (t.id, t.title, t.type.name, t.lastActivity)],
      [
        ('a', 'English', 'Study', DateTime.utc(2027, 1, 5, 8, 0, 0, 0, 500)),
        ('b', 'Walking', 'General', null),
      ],
    );
  });

  test('a corrupt setup makes the list unavailable', () async {
    seed((db) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES ('a','A','2027-01-01',?)",
        ['{"type":1}'],
      );
    });

    await expectLater(
      repository().loadFinished(),
      throwsA(
        isA<TrackingFailure>().having(
          (f) => f.code,
          'code',
          'storageUnavailable',
        ),
      ),
    );
  });
}
