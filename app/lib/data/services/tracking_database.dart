import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'package:app/data/services/database/focus_session_row.dart';
import 'package:app/data/services/database/wait_for_locks.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/domain/models/session_time.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/time_segment.dart';

class TrackingDatabase {
  const TrackingDatabase(this.path);
  final String path;
  Future<Map<String, Object?>> request(Map<String, Object?> request) =>
      compute(_worker, {'path': path, ...request});
}

class TrackingStorageConflict implements Exception {
  const TrackingStorageConflict(this.code, [this.fields = const {}]);
  final String code;
  final Map<String, String> fields;
}

TaskType readTrackingType(Database db, String id) {
  final rows = db.select('SELECT * FROM task_types WHERE id=?', [id]);
  if (rows.isEmpty) throw const TrackingStorageConflict('notFound');
  final r = rows.single;
  return decodeTaskType(jsonDecode(r['definition'] as String)).copyWith(
    revision: r['revision'] as int,
    hidden: r['hidden'] == 1,
    notice: r['notice'] == 1,
  );
}

void validateTrackingSetupForSave(
  Database db,
  TrackingSetup setup, {
  String? taskId,
}) {
  final type = readTrackingType(db, setup.type.id);
  if (type.revision != setup.type.revision) {
    throw const TrackingStorageConflict('staleRevision');
  }
  if (jsonEncode(encodeTaskType(type.copyWith(hidden: false, notice: false))) !=
      jsonEncode(
        encodeTaskType(setup.type.copyWith(hidden: false, notice: false)),
      )) {
    throw const TrackingStorageConflict('validation');
  }
  final errors = validateTrackingHistory(setup, _readLogs(db, taskId));
  // Task saves run this validation inside the same write transaction.
  if (errors.isNotEmpty) throw TrackingStorageConflict('validation', errors);
}

List<ActivityLog> _readLogs(Database db, String? taskId) =>
    taskId == null ? [] : _selectLogs(db, 'task_id=?', [taskId]);

/// The logs matching [filter], a condition on `task_activity_logs`, with their
/// segments, oldest first.
List<ActivityLog> _selectLogs(Database db, String filter, List<Object?> args) {
  final segments = <Object?, List<Map<String, Object?>>>{};
  for (final r in db.select(
    'SELECT log_id,started_at_utc,ended_at_utc FROM task_activity_segments WHERE log_id IN (SELECT id FROM task_activity_logs WHERE $filter) ORDER BY log_id,position',
    args,
  )) {
    (segments[r['log_id']] ??= []).add({
      'start': r['started_at_utc'],
      'end': r['ended_at_utc'],
    });
  }
  return [
    for (final r in db.select(
      'SELECT id,payload FROM task_activity_logs WHERE $filter ORDER BY recorded_at,id',
      args,
    ))
      decodeActivityLog({
        ...trackingMap(jsonDecode(r['payload'] as String)),
        'segments': segments[r['id']],
      }),
  ];
}

/// The logs of [taskIds] with a session instant or segment time from [from] up
/// to, but not including, [before]. Both are UTC instants in whole
/// milliseconds; either may be absent.
List<ActivityLog> _readLogsInRange(
  Database db,
  List<String> taskIds, {
  String? from,
  String? before,
}) {
  // Without its zone letter, a bound sorts before every stored text of the
  // same instant or a later one, including those with microseconds.
  String bound(String instant) => instant.substring(0, instant.length - 1);
  final instant = <String>[];
  final segment = <String>[];
  final bounds = <String>[];
  final segmentBounds = <String>[];
  if (from != null) {
    instant.add('recorded_at>=?');
    bounds.add(bound(from));
    // A segment ending exactly at the first instant has no time in the range.
    segment.add('ended_at_utc>=? AND ended_at_utc<>?');
    segmentBounds.addAll([bound(from), from]);
  }
  if (before != null) {
    instant.add('recorded_at<?');
    bounds.add(bound(before));
    segment.add('started_at_utc<?');
    segmentBounds.add(bound(before));
  }
  final tasks = 'task_id IN (${List.filled(taskIds.length, '?').join(',')})';
  if (instant.isEmpty) return _selectLogs(db, tasks, taskIds);
  return _selectLogs(
    db,
    '$tasks AND ((${instant.join(' AND ')}) OR id IN (SELECT log_id FROM task_activity_segments WHERE ${segment.join(' AND ')}))',
    [...taskIds, ...bounds, ...segmentBounds],
  );
}

ActivityLog _decodeLogToSave(Object? value) {
  try {
    final log = decodeActivityLog(value);
    // Only focus time may store a log with required fields empty.
    if (log.missingRequiredValues case final missing when missing.isNotEmpty) {
      throw TrackingStorageConflict('validation', missing);
    }
    return log;
  } on SessionTimeException catch (e) {
    throw TrackingStorageConflict('validation', {'segments': e.error.name});
  }
}

/// A log without segments has only its session instant to check.
void _validateLogTime(ActivityLog log, DateTime now) {
  if (log.segments.isEmpty) {
    if (log.recordedAt.isAfter(now)) {
      throw const TrackingStorageConflict('validation', {
        'recordedAt': 'invalid',
      });
    }
    return;
  }
  final duration = log.type.sessionDurationField?.id;
  try {
    SessionTime(log.segments)
        .validate(now: now, durationSeconds: log.values[duration] as num?);
  } on SessionTimeException catch (e) {
    final field = e.error == SessionTimeError.durationExceedsSpan
        ? duration!
        : 'segments';
    throw TrackingStorageConflict('validation', {field: e.error.name});
  }
}

/// Replaces the stored segments of a log; they are not part of its payload.
void _writeSegments(Database db, ActivityLog log) {
  db.execute('DELETE FROM task_activity_segments WHERE log_id=?', [log.id]);
  for (final (position, segment) in log.segments.indexed) {
    db.execute(
      'INSERT INTO task_activity_segments(log_id,position,started_at_utc,ended_at_utc) VALUES (?,?,?,?)',
      [
        log.id,
        position,
        segment.start.toIso8601String(),
        segment.end.toIso8601String(),
      ],
    );
  }
}

void _writeLog(Database db, ActivityLog log) {
  db.execute(
    'INSERT INTO task_activity_logs(id,task_id,occurrence_id,recorded_at,revision,payload) VALUES (?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET recorded_at=excluded.recorded_at,revision=excluded.revision,payload=excluded.payload',
    [
      log.id,
      log.taskId,
      log.occurrenceId,
      log.recordedAt.toIso8601String(),
      log.revision,
      jsonEncode(encodeActivityLog(log)..remove('segments')),
    ],
  );
  _writeSegments(db, log);
}

/// Adds one period of focus time to a log, creating the log with the first one.
/// Time starting where a stored segment ends extends it, so that one focus run
/// stays one segment (AC-GOL-007). Time already stored is ignored, so a write
/// can be retried (REQ-GOL-011, REQ-GOL-012).
void _appendFocusSegment(
  Database db, {
  required String taskId,
  required String logId,
  required TimeSegment segment,
}) {
  final task = _task(db, taskId, null);
  final owner = db.select('SELECT task_id FROM task_activity_logs WHERE id=?', [
    logId,
  ]);
  if (owner.isNotEmpty && owner.single['task_id'] != taskId) {
    throw const TrackingStorageConflict('conflict');
  }
  final stored = _readLogs(db, taskId).where((l) => l.id == logId).firstOrNull;
  final segments = stored?.segments ?? const <TimeSegment>[];
  // The same start, or the end of a segment that an extension has taken in.
  if (segments.any(
    (s) =>
        s.start == segment.start ||
        s.end == segment.end && s.start.isBefore(segment.start),
  )) {
    return;
  }
  final previous = segments.where((s) => s.end == segment.start).firstOrNull;
  // A stored log keeps the type it was recorded with.
  final type =
      stored?.type ??
      readTrackingType(db, decodeTrackingSetup(task['tracking_setup']).type.id);
  final field = type.sessionDurationField?.id;
  if (field == null) throw const TrackingStorageConflict('noDurationField');
  // Added in whole microseconds: adding fractions of a second as floating point
  // could leave the duration longer than the span of the segments.
  final recorded = stored?.values[field] as num? ?? 0;
  final duration = Duration(
    microseconds:
        (recorded * Duration.microsecondsPerSecond).round() +
        segment.duration.inMicroseconds,
  );
  try {
    _writeLog(
      db,
      ActivityLog(
        id: logId,
        taskId: taskId,
        recordedAt: segment.start,
        type: type,
        values: {...?stored?.values, field: secondsOf(duration)},
        segments: [
          for (final s in segments)
            if (s != previous) s,
          previous == null ? segment : TimeSegment(previous.start, segment.end),
        ]..sort((a, b) => a.start.compareTo(b.start)),
        occurrenceId: stored?.occurrenceId,
        revision: stored == null ? 0 : stored.revision + 1,
      ),
    );
  } on SessionTimeException {
    // The new time overlaps time the log already holds.
    throw const TrackingStorageConflict('conflict');
  }
}

/// Removes occurrences and records the focus time of any linked session
/// before the foreign key cascade deletes it, in the caller's transaction.
void deleteOccurrencesWithFocus(
  Database db,
  String filter,
  List<Object?> args, {
  required int? stoppedAt,
}) {
  final occurrences = 'SELECT id FROM task_occurrences WHERE $filter';
  // Older task storage schemas do not have a focus session table.
  if (stoppedAt != null &&
      db
          .select(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name='focus_session'",
          )
          .isNotEmpty) {
    final session = db
        .select(
          'SELECT task_id, log_id, running_since_ms, ends_at_ms FROM focus_session '
          "WHERE phase='focus' AND running_since_ms IS NOT NULL "
          'AND occurrence_id IN ($occurrences)',
          args,
        )
        .firstOrNull;
    if (session != null) _recordRemovedFocus(db, session, stoppedAt);
  }
  db.execute('DELETE FROM task_occurrences WHERE $filter', args);
}

void _recordRemovedFocus(Database db, Row session, int stoppedAt) {
  final startedAt = session['running_since_ms'] as int;
  final endsAt = session['ends_at_ms'] as int;
  final stopped = stoppedAt < endsAt ? stoppedAt : endsAt;
  if (stopped <= startedAt) return;
  final segment = TimeSegment(
    DateTime.fromMillisecondsSinceEpoch(startedAt, isUtc: true),
    DateTime.fromMillisecondsSinceEpoch(stopped, isUtc: true),
  );
  final taskId = session['task_id'] as String;
  try {
    _appendFocusSegment(
      db,
      taskId: taskId,
      logId: session['log_id'] as String,
      segment: segment,
    );
  } on TrackingStorageConflict catch (failure) {
    if (failure.code == 'noDurationField') return;
    if (failure.code != 'conflict') rethrow;
    // Edited log times may overlap the running interval. Keep both logs.
    _appendFocusSegment(
      db,
      taskId: taskId,
      logId: const Uuid().v7(),
      segment: segment,
    );
  }
}

/// When the latest log of a task was recorded, or `null` without logs.
String? _lastActivity(Database db, String taskId) {
  // Stored instants of different precision do not sort as text.
  final instants = [
    for (final row in db.select(
      'SELECT recorded_at FROM task_activity_logs WHERE task_id=?',
      [taskId],
    ))
      DateTime.parse(row['recorded_at'] as String),
  ]..sort();
  return instants.lastOrNull?.toIso8601String();
}

Map<String, Object?> _task(Database db, String id, int? expected) {
  final rows = db.select(
    'SELECT id,title,revision,tracking_setup FROM tasks WHERE id=?',
    [id],
  );
  if (rows.isEmpty) throw const TrackingStorageConflict('notFound');
  final row = Map<String, Object?>.from(rows.single);
  if (expected != null && row['revision'] != expected) {
    throw const TrackingStorageConflict('staleRevision');
  }
  return row;
}

/// A stored task setup with its type brought to the latest revision.
TrackingSetup _currentSetup(Database db, Object? stored) {
  final setup = decodeTrackingSetup(stored);
  final latest = readTrackingType(db, setup.type.id);
  return latest.revision == setup.type.revision
      ? setup
      : setup.refreshType(latest);
}

Map<String, Object?> _readTags(Database db) => {
  'tags': [
    for (final row in db.select(
      'SELECT id,name FROM tags ORDER BY normalized_name',
    ))
      {'id': row['id'], 'name': row['name']},
  ],
  'taskTags': [
    for (final row in db.select('SELECT task_id,tag_id FROM task_tags'))
      {'taskId': row['task_id'], 'tagId': row['tag_id']},
  ],
};

Map<String, Object?> _worker(Map<String, Object?> request) {
  Database? db;
  try {
    db = sqlite3.open(request['path'] as String, mode: OpenMode.readWrite);
    db.execute('PRAGMA foreign_keys=ON');
    waitForLocks(db, const Duration(seconds: 5));
    db.execute('BEGIN IMMEDIATE');
    final result = trackingOperation(db, request);
    db.execute('COMMIT');
    return result;
  } on TrackingStorageConflict catch (e) {
    if (db != null) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    }
    return {'failure': e.code, 'fields': e.fields};
  } on ArgumentError {
    if (db != null) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    }
    return {'failure': 'validation'};
  } on SqliteException catch (e) {
    if (db != null) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    }
    return {
      'failure': e.resultCode == 19 ? 'validation' : 'storageUnavailable',
    };
  } catch (_) {
    if (db != null) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    }
    return {'failure': 'storageUnavailable'};
  } finally {
    db?.close();
  }
}

Map<String, Object?> trackingOperation(Database db, Map<String, Object?> r) {
  final op = r['operation'];
  if (op == 'types') {
    return {
      'types': [
        for (final row in db.select(
          'SELECT id FROM task_types ORDER BY builtin DESC,normalized_name',
        ))
          encodeTaskType(readTrackingType(db, row['id'] as String)),
      ],
    };
  }
  if (op == 'saveType') {
    var type = decodeTaskType(r['type']);
    if (type.builtin) throw const TrackingStorageConflict('validation');
    final oldRows = db.select('SELECT id FROM task_types WHERE id=?', [
      type.id,
    ]);
    if (oldRows.isEmpty) {
      if (r['expected'] != null) {
        throw const TrackingStorageConflict('notFound');
      }
      type = type.copyWith(revision: 0);
      db.execute(
        'INSERT INTO task_types(id,normalized_name,builtin,definition) VALUES (?,?,0,?)',
        [type.id, type.name.toLowerCase(), jsonEncode(encodeTaskType(type))],
      );
    } else {
      final old = readTrackingType(db, type.id);
      if (old.builtin) throw const TrackingStorageConflict('validation');
      if (r['expected'] != old.revision) {
        throw const TrackingStorageConflict('staleRevision');
      }
      for (final field in type.fields) {
        final prior = old.fields.where((f) => f.id == field.id).firstOrNull;
        if (prior != null &&
            (prior.kind != field.kind ||
                prior.unit != field.unit ||
                prior.scope != field.scope)) {
          throw const TrackingStorageConflict('validation');
        }
      }
      type = type.copyWith(revision: old.revision + 1);
      db.execute(
        'UPDATE task_types SET normalized_name=?,definition=?,revision=? WHERE id=?',
        [
          type.name.toLowerCase(),
          jsonEncode(encodeTaskType(type)),
          type.revision,
          type.id,
        ],
      );
    }
    return {};
  }
  if (op == 'visibility' || op == 'notice') {
    final type = readTrackingType(db, r['id'] as String);
    if (type.revision != r['expected']) {
      throw const TrackingStorageConflict('staleRevision');
    }
    if (op == 'visibility' &&
        type.id == generalTaskType().id &&
        r['hidden'] == true) {
      throw const TrackingStorageConflict('validation');
    }
    db.execute(
      op == 'visibility'
          ? 'UPDATE task_types SET hidden=?,revision=revision+1 WHERE id=?'
          : 'UPDATE task_types SET notice=?,revision=revision+1 WHERE id=?',
      [
        op == 'notice'
            ? 0
            : r['hidden'] == true
            ? 1
            : 0,
        type.id,
      ],
    );
    return {};
  }
  if (op == 'detail') {
    final t = _task(db, r['taskId'] as String, null);
    final setup = _currentSetup(db, t['tracking_setup']);
    return {
      'title': t['title'],
      'revision': t['revision'],
      'setup': encodeTrackingSetup(setup),
      'logs': _readLogs(db, t['id'] as String).map(encodeActivityLog).toList(),
    };
  }
  if (op == 'logs') {
    return {
      'logs': _readLogsInRange(
        db,
        (r['taskIds'] as List).cast<String>(),
        from: r['from'] as String?,
        before: r['before'] as String?,
      ).map(encodeActivityLog).toList(),
    };
  }
  if (op == 'setups') {
    final ids = (r['taskIds'] as List).cast<String>();
    return {
      'setups': {
        for (final row in db.select(
          'SELECT id,tracking_setup FROM tasks WHERE id IN (${List.filled(ids.length, '?').join(',')})',
          ids,
        ))
          row['id'] as String: encodeTrackingSetup(
            _currentSetup(db, row['tracking_setup']),
          ),
      },
    };
  }
  if (op == 'tasks') {
    return {
      'tasks': [
        for (final row in db.select(
          'SELECT id,title,tracking_setup FROM tasks ORDER BY title,id',
        ))
          {
            'id': row['id'],
            'title': row['title'],
            'setup': encodeTrackingSetup(
              _currentSetup(db, row['tracking_setup']),
            ),
          },
      ],
      if (r['tags'] == true) ..._readTags(db),
    };
  }
  if (op == 'finished') {
    return {
      'tasks': [
        for (final row in db.select(
          'SELECT id,title,tracking_setup FROM tasks ORDER BY title,id',
        ))
          if (decodeTrackingSetup(row['tracking_setup']).finished)
            {
              'id': row['id'],
              'title': row['title'],
              'setup': encodeTrackingSetup(
                _currentSetup(db, row['tracking_setup']),
              ),
              'lastActivity': _lastActivity(db, row['id'] as String),
            },
      ],
    };
  }
  if (op == 'saveLog' || op == 'deleteLog') {
    final log = op == 'saveLog' ? _decodeLogToSave(r['log']) : null;
    final taskId = log?.taskId ?? r['taskId'] as String;
    final t = _task(db, taskId, r['taskRevision'] as int);
    final setup = decodeTrackingSetup(t['tracking_setup']);
    final id = log?.id ?? r['id'] as String;
    final rows = db.select(
      'SELECT task_id,revision,payload FROM task_activity_logs WHERE id=?',
      [id],
    );
    if (rows.isEmpty && r['expected'] != null ||
        rows.isNotEmpty &&
            (rows.single['task_id'] != taskId ||
                rows.single['revision'] != r['expected'])) {
      throw const TrackingStorageConflict('staleRevision');
    }
    final all = _readLogs(db, taskId).where((l) => l.id != id).toList();
    if (log != null) {
      _validateLogTime(log, DateTime.parse(r['now'] as String));
      final type = rows.isEmpty
          ? readTrackingType(db, setup.type.id)
          : decodeActivityLog(jsonDecode(rows.single['payload'] as String))
                .type;
      if (jsonEncode(
            encodeTaskType(type.copyWith(hidden: false, notice: false)),
          ) !=
          jsonEncode(
            encodeTaskType(log.type.copyWith(hidden: false, notice: false)),
          )) {
        throw const TrackingStorageConflict('staleRevision');
      }
      if (log.occurrenceId != null &&
          db.select(
            'SELECT id FROM task_occurrences WHERE id=? AND task_id=?',
            [log.occurrenceId, taskId],
          ).isEmpty) {
        throw const TrackingStorageConflict('validation');
      }
      all.add(log);
    }
    final errors = validateTrackingHistory(setup, all);
    // New schema requirements apply on setup save; they do not prevent log corrections.
    errors.removeWhere(
      (key, _) => setup.type.fields.any(
        (f) =>
            f.scope == FieldScope.setup &&
            f.id == key &&
            !setup.values.containsKey(key),
      ),
    );
    if (errors.isNotEmpty) throw TrackingStorageConflict('validation', errors);
    if (log != null) {
      final saved = ActivityLog(
        id: log.id,
        taskId: taskId,
        recordedAt: log.recordedAt,
        type: log.type,
        values: log.values,
        occurrenceId: log.occurrenceId,
        segments: log.segments,
        revision: rows.isEmpty ? 0 : (rows.single['revision'] as int) + 1,
      );
      _writeLog(db, saved);
    } else {
      if (rows.isEmpty) throw const TrackingStorageConflict('notFound');
      db.execute('DELETE FROM task_activity_logs WHERE id=?', [id]);
      // The next recording must not recreate the deleted log with its old ID.
      db.execute(
        'UPDATE focus_session SET log_id=? WHERE task_id=? AND log_id=?',
        [const Uuid().v7(), taskId, id],
      );
    }
    return {};
  }
  if (op == 'appendFocusSegment') {
    if (r['expectedLogId'] case final String expected
        when !holdsFocusSession(db, expected, r['expectedRevision'])) {
      throw const TrackingStorageConflict('staleRevision');
    }
    _appendFocusSegment(
      db,
      taskId: r['taskId'] as String,
      logId: r['logId'] as String,
      segment: decodeTimeSegment(r['segment']),
    );
    // In the same transaction, so that the session never says less or more
    // time was recorded than the log holds (REQ-GOL-046).
    if (r['session'] case final Map session) {
      writeFocusSession(db, session.cast<String, Object?>());
    }
    return {};
  }
  if (op == 'lifecycle') {
    final t = _task(db, r['taskId'] as String, r['expected'] as int);
    final setup = decodeTrackingSetup(t['tracking_setup']);
    final today = LocalDate.parse(r['today'] as String);
    final next = r['finish'] == true
        ? setup.finish(today)
        : setup.reopen(today);
    db.execute(
      'UPDATE tasks SET tracking_setup=?,revision=revision+1 WHERE id=?',
      [jsonEncode(encodeTrackingSetup(next)), t['id']],
    );
    if (r['finish'] == true) {
      deleteOccurrencesWithFocus(
        db,
        'task_id=? AND scheduled_date>? AND completed=0 AND deleted_at_utc IS NULL AND is_schedule_exception=0',
        [t['id'], today.toString()],
        stoppedAt: r['now'] as int,
      );
    }
    return {};
  }
  throw const TrackingStorageConflict('storageUnavailable');
}
