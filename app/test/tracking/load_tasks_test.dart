import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';

void main() {
  test('lists every task by title with its current setup', () async {
    final dir = await Directory('../.scratches').createTemp('load-tasks-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/test.db';
    final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');
    final db = sqlite3.open(path);
    migrateDatabase(db);
    for (final (id, title, setup) in [
      ('b', 'Walking', TrackingSetup()),
      ('a', 'English', TrackingSetup(type: study)),
    ]) {
      db.execute(
        "INSERT INTO tasks(id,title,start_date,tracking_setup) VALUES (?,?,'2027-01-01',?)",
        [id, title, jsonEncode(encodeTrackingSetup(setup))],
      );
    }
    db.close();
    final repository = TrackingRepository(TrackingDatabase(path));
    addTearDown(repository.dispose);
    final changes = <String>[];
    repository.changes.listen(changes.add);

    final tasks = await repository.loadTasks();
    await Future<void>.delayed(Duration.zero);

    expect(
      [for (final t in tasks) (t.id, t.title, t.setup.type.name)],
      [('a', 'English', 'Study'), ('b', 'Walking', 'General')],
    );
    // Reading is not a change.
    expect(changes, isEmpty);
  });
}
