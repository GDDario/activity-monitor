import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/focus_database.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_tracking.dart';

void main() {
  late String path, taskId, occurrenceId, fieldId;
  final now = DateTime.utc(2026, 12, 3, 12);

  setUp(() async {
    final dir = await Directory('../.scratches').createTemp('focus-storage-');
    addTearDown(() => dir.delete(recursive: true));
    path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    final row = db
        .select('SELECT id,task_id FROM task_occurrences LIMIT 1')
        .single;
    taskId = row['task_id'] as String;
    occurrenceId = row['id'] as String;
    final type = builtinTaskTypes().firstWhere(
      (t) => t.fields.any(
        (f) => f.kind == FieldKind.duration && f.scope == FieldScope.log,
      ),
    );
    fieldId = type.fields
        .firstWhere(
          (f) => f.kind == FieldKind.duration && f.scope == FieldScope.log,
        )
        .id;
    db.execute('UPDATE tasks SET tracking_setup=? WHERE id=?', [
      jsonEncode(encodeTrackingSetup(TrackingSetup(type: type))),
      taskId,
    ]);
    db.close();
  });

  FocusRepository focus() => FocusRepository(FocusDatabase(path: path));
  FocusSession session() =>
      FocusSession(taskId: taskId, occurrenceId: occurrenceId);

  test('a saved session survives reopening and can be cleared', () async {
    await focus().save(session().start(now), now);
    final restored = await focus().load();
    expect(restored!.occurrenceId, occurrenceId);
    expect(restored.remainingAt(now), const Duration(minutes: 25));
    expect(restored.isRunning, isTrue);
    await focus().clear();
    expect(await focus().load(), isNull);
  });

  test('a running duration timer refuses a running focus countdown', () async {
    final tracking = TrackingRepository(TrackingDatabase(path));
    addTearDown(tracking.dispose);
    await tracking.saveTimer(
      TrackingTimer(taskId: taskId, fieldId: fieldId, startedAt: now),
    );
    await expectLater(
      focus().save(session().start(now), now),
      throwsA(
        isA<FocusFailure>().having((f) => f.code, 'code', 'timerRunning'),
      ),
    );
    expect(await focus().load(), isNull);
    await focus().save(session(), now);
    expect(await focus().load(), isNotNull);
  });

  test('a running focus countdown refuses a duration timer', () async {
    await focus().save(session().start(now), now);
    final tracking = TrackingRepository(TrackingDatabase(path));
    addTearDown(tracking.dispose);
    await expectLater(
      tracking.saveTimer(
        TrackingTimer(taskId: taskId, fieldId: fieldId, startedAt: now),
      ),
      throwsA(
        isA<TrackingFailure>().having((f) => f.code, 'code', 'focusRunning'),
      ),
    );
    // Once the countdown has elapsed it no longer blocks.
    await tracking.saveTimer(
      TrackingTimer(
        taskId: taskId,
        fieldId: fieldId,
        startedAt: now.add(const Duration(hours: 1)),
      ),
    );
  });
}
