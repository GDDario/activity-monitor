import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_request.dart';
import 'package:app/data/services/database/task_database_operations.dart';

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

Map<String, Object?> _worker(Map<String, Object?> r) =>
    runDatabaseRequest(r, (db) {
      var result = const <String, Object?>{};
      switch (r['operation']) {
        case 'load':
          result = {'goals': _load(db, r)};
        case 'save':
          _saveNewTasks(db, r['newTasks'] as List? ?? const []);
          _save(db, r);
        case 'delete':
          _expectRevision(db, r['id'] as String, r['expected'] as int);
          db.execute('DELETE FROM goals WHERE id=?', [r['id']]);
        default:
          throw const DatabaseRejection('storageUnavailable');
      }
      return result;
    });

/// Creates the tasks drafted with a goal in the goal's own transaction, so
/// that neither is stored without the other.
void _saveNewTasks(Database db, List<Object?> tasks) {
  try {
    for (final task in tasks) {
      commitTaskSave(
        db,
        Map<String, Object?>.from(task as Map),
        manageTransaction: false,
      );
    }
  } on TaskDatabaseConflict catch (e) {
    throw DatabaseRejection(e.code, e.fields);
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
  if (rows.isEmpty) throw const DatabaseRejection('notFound');
  if (rows.single['revision'] != expected) {
    throw const DatabaseRejection('conflict');
  }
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
    goal['direction'],
    goal['reading'],
    goal['source_type_id'],
    goal['source_field_id'],
  ];
  if (expected == null) {
    if (db.select('SELECT id FROM goals WHERE id=?', [id]).isNotEmpty) {
      throw const DatabaseRejection('conflict');
    }
    db.execute(
      'INSERT INTO goals(title,description,measure,unit,cadence,start_date,end_date,state,archived_on,direction,reading,source_type_id,source_field_id,revision,created_at_utc,id) '
      'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,0,?,?)',
      [...columns, r['createdAt'], id],
    );
  } else {
    _expectRevision(db, id, expected);
    db.execute(
      'UPDATE goals SET title=?,description=?,measure=?,unit=?,cadence=?,start_date=?,end_date=?,state=?,archived_on=?,direction=?,reading=?,source_type_id=?,source_field_id=?,revision=? WHERE id=?',
      [...columns, expected + 1, id],
    );
    for (final table in ['goal_tasks', 'goal_targets', 'goal_breaks']) {
      db.execute('DELETE FROM $table WHERE goal_id=?', [id]);
    }
  }
  for (final (i, task) in (goal['tasks'] as List).indexed) {
    final taskId = (task as Map)['task_id'];
    if (db.select('SELECT id FROM tasks WHERE id=?', [taskId]).isEmpty) {
      throw DatabaseRejection('validation', {'tasks.$i': 'notFound'});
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
