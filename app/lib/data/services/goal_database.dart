import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

/// Goal rows in the application database, read and written in a worker.
///
/// A goal travels as a map of its `goals` columns plus the `tasks`, `targets`,
/// and `breaks` rows that belong to it.
class GoalDatabase {
  const GoalDatabase(
    this.path, {
    this.lockTimeout = const Duration(seconds: 5),
  });
  final String path;

  /// The limit for each wait for another connection's lock. One save can wait
  /// twice: to start its transaction and to commit it.
  final Duration lockTimeout;

  Future<Map<String, Object?>> request(Map<String, Object?> request) =>
      compute(_worker, {...request, 'path': path, 'lockTimeout': lockTimeout});
}

class _Rejected implements Exception {
  const _Rejected(this.code, [this.fields = const {}]);
  final String code;
  final Map<String, String> fields;
}

Map<String, Object?> _worker(Map<String, Object?> r) {
  Database? db;
  try {
    db = sqlite3.open(r['path'] as String, mode: OpenMode.readWrite);
    db.execute('PRAGMA foreign_keys=ON');
    _waitForLocks(db, r['lockTimeout'] as Duration);
    // One transaction keeps a goal and its parts consistent, read or written.
    db.execute(r['operation'] == 'load' ? 'BEGIN' : 'BEGIN IMMEDIATE');
    var result = const <String, Object?>{};
    switch (r['operation']) {
      case 'load':
        result = {'goals': _load(db, r)};
      case 'save':
        _save(db, r);
      case 'delete':
        _expectRevision(db, r['id'] as String, r['expected'] as int);
        db.execute('DELETE FROM goals WHERE id=?', [r['id']]);
      default:
        throw const _Rejected('storageUnavailable');
    }
    db.execute('COMMIT');
    return result;
  } on _Rejected catch (e) {
    _rollback(db);
    return {'failure': e.code, 'fields': e.fields};
  } on SqliteException catch (e) {
    _rollback(db);
    // 19 is SQLITE_CONSTRAINT. Only the codes leave the worker: the message,
    // statement, and parameters may hold paths or activity content.
    return {
      'failure': e.resultCode == 19 ? 'validation' : 'storageUnavailable',
      'cause': 'SQLite ${e.resultCode}, extended ${e.extendedResultCode}',
    };
  } catch (e) {
    _rollback(db);
    return {'failure': 'storageUnavailable', 'cause': '${e.runtimeType}'};
  } finally {
    db?.close();
  }
}

/// Used instead of `PRAGMA busy_timeout`, which counts the sleeps it asked for
/// rather than the time that passed. The Dart profiler, which `flutter run` and
/// `flutter test` turn on, interrupts those sleeps with signals on Linux, so 5
/// seconds ran out in about 60 ms.
void _waitForLocks(Database db, Duration timeout) {
  final waited = Stopwatch()..start();
  db.busyHandler = (attempts) {
    if (attempts == 0) waited.reset();
    if (waited.elapsed >= timeout) return false;
    sleep(const Duration(milliseconds: 5));
    return true;
  };
}

void _rollback(Database? db) {
  if (db == null || db.autocommit) return;
  try {
    db.execute('ROLLBACK');
  } on SqliteException {
    // Closing the database discards the transaction as well.
  }
}

/// Goals oldest first, narrowed by `id` or linked `taskId` when given.
List<Map<String, Object?>> _load(Database db, Map<String, Object?> r) {
  final conditions = <String>[];
  final values = <Object?>[];
  if (r['id'] case final String id) {
    conditions.add('id=?');
    values.add(id);
  }
  if (r['taskId'] case final String taskId) {
    conditions.add('id IN (SELECT goal_id FROM goal_tasks WHERE task_id=?)');
    values.add(taskId);
  }
  if (r['includeArchived'] != true) conditions.add("state<>'archived'");
  final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
  List<Map<String, Object?>> parts(String sql, Object? id) => [
    for (final row in db.select(sql, [id])) Map<String, Object?>.from(row),
  ];
  return [
    for (final row in db.select(
      'SELECT * FROM goals $where ORDER BY created_at_utc,id',
      values,
    ))
      {
        ...row,
        'tasks': parts(
          'SELECT task_id,metric_id FROM goal_tasks WHERE goal_id=? ORDER BY rowid',
          row['id'],
        ),
        'targets': parts(
          'SELECT effective_from,target FROM goal_targets WHERE goal_id=? ORDER BY effective_from',
          row['id'],
        ),
        'breaks': parts(
          'SELECT id,kind,from_date,until_date FROM goal_breaks WHERE goal_id=? ORDER BY from_date,rowid',
          row['id'],
        ),
      },
  ];
}

void _expectRevision(Database db, String id, int expected) {
  final rows = db.select('SELECT revision FROM goals WHERE id=?', [id]);
  if (rows.isEmpty) throw const _Rejected('notFound');
  if (rows.single['revision'] != expected) throw const _Rejected('conflict');
}

/// Creates the goal when `expected` is null; otherwise replaces the revision it
/// names, keeping the creation instant.
void _save(Database db, Map<String, Object?> r) {
  final goal = r['goal'] as Map<String, Object?>;
  final id = goal['id'] as String;
  final expected = r['expected'] as int?;
  final columns = [
    goal['title'],
    goal['description'],
    goal['measure'],
    goal['unit'],
    goal['cadence'],
    goal['start_date'],
    goal['end_date'],
    goal['state'],
    goal['archived_on'],
  ];
  if (expected == null) {
    if (db.select('SELECT id FROM goals WHERE id=?', [id]).isNotEmpty) {
      throw const _Rejected('conflict');
    }
    db.execute(
      'INSERT INTO goals(title,description,measure,unit,cadence,start_date,end_date,state,archived_on,revision,created_at_utc,id) '
      'VALUES (?,?,?,?,?,?,?,?,?,0,?,?)',
      [...columns, r['createdAt'], id],
    );
  } else {
    _expectRevision(db, id, expected);
    db.execute(
      'UPDATE goals SET title=?,description=?,measure=?,unit=?,cadence=?,start_date=?,end_date=?,state=?,archived_on=?,revision=? WHERE id=?',
      [...columns, expected + 1, id],
    );
    for (final table in ['goal_tasks', 'goal_targets', 'goal_breaks']) {
      db.execute('DELETE FROM $table WHERE goal_id=?', [id]);
    }
  }
  for (final (i, task) in (goal['tasks'] as List).indexed) {
    final taskId = (task as Map)['task_id'];
    if (db.select('SELECT id FROM tasks WHERE id=?', [taskId]).isEmpty) {
      throw _Rejected('validation', {'tasks.$i': 'notFound'});
    }
    db.execute(
      'INSERT INTO goal_tasks(goal_id,task_id,metric_id) VALUES (?,?,?)',
      [id, taskId, task['metric_id']],
    );
  }
  for (final target in (goal['targets'] as List).cast<Map>()) {
    db.execute(
      'INSERT INTO goal_targets(goal_id,effective_from,target) VALUES (?,?,?)',
      [id, target['effective_from'], target['target']],
    );
  }
  for (final span in (goal['breaks'] as List).cast<Map>()) {
    db.execute(
      'INSERT INTO goal_breaks(id,goal_id,kind,from_date,until_date) VALUES (?,?,?,?,?)',
      [span['id'], id, span['kind'], span['from_date'], span['until_date']],
    );
  }
}
