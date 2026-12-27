import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_request.dart';

class IndicatorDatabase {
  const IndicatorDatabase(
    this.path, {
    this.lockTimeout = const Duration(seconds: 5),
  });

  final String path;
  final Duration lockTimeout;

  Future<Map<String, Object?>> request(Map<String, Object?> request) =>
      compute(_worker, {...request, 'path': path, 'lockTimeout': lockTimeout});
}

Map<String, Object?> _worker(Map<String, Object?> request) =>
    runDatabaseRequest(request, (db) {
      switch (request['operation']) {
        case 'load':
          return {'panels': _load(db)};
        case 'save':
          _save(db, request);
        case 'move':
          final id = request['id'] as String;
          final expected = request['expected'] as int;
          _expectRevision(db, id, expected);
          final moved = _move(db, id, request['offset'] as int);
          if (!moved) return {'unchanged': true};
          db.execute('UPDATE indicator_panels SET revision=? WHERE id=?', [
            expected + 1,
            id,
          ]);
        case 'delete':
          final id = request['id'] as String;
          final panel = _expectRevision(db, id, request['expected'] as int);
          db.execute('DELETE FROM indicator_panels WHERE id=?', [id]);
          db.execute(
            'UPDATE indicator_panels SET position=position-1 WHERE position>?',
            [panel['position']],
          );
        default:
          throw const DatabaseRejection('storageUnavailable');
      }
      return const {};
    });

List<Map<String, Object?>> _load(Database db) => [
  for (final panel in db.select(
    'SELECT * FROM indicator_panels ORDER BY position,id',
  ))
    {
      ...panel,
      'indicators': [
        for (final row in db.select(
          'SELECT * FROM indicators WHERE panel_id=? ORDER BY position',
          [panel['id']],
        ))
          Map<String, Object?>.from(row),
      ],
    },
];

Row _expectRevision(Database db, String id, int expected) {
  final rows = db.select(
    'SELECT position,revision FROM indicator_panels WHERE id=?',
    [id],
  );
  if (rows.isEmpty) throw const DatabaseRejection('notFound');
  if (rows.single['revision'] != expected) {
    throw const DatabaseRejection('conflict');
  }
  return rows.single;
}

void _save(Database db, Map<String, Object?> request) {
  final panel = request['panel'] as Map<String, Object?>;
  final id = panel['id'] as String;
  final expected = request['expected'] as int?;
  if (expected == null) {
    if (db.select('SELECT id FROM indicator_panels WHERE id=?', [
      id,
    ]).isNotEmpty) {
      throw const DatabaseRejection('conflict');
    }
    final count =
        db.select('SELECT count(*) FROM indicator_panels').single.values.single
            as int;
    if (count >= 30) {
      throw const DatabaseRejection('validation', {'panels': 'tooMany'});
    }
    db.execute(
      'INSERT INTO indicator_panels(id,name,period,position,revision,created_at_utc) '
      'VALUES (?,?,?,?,0,?)',
      [id, panel['name'], panel['period'], count, request['createdAt']],
    );
  } else {
    _expectRevision(db, id, expected);
    db.execute(
      'UPDATE indicator_panels SET name=?,period=?,revision=? WHERE id=?',
      [panel['name'], panel['period'], expected + 1, id],
    );
    db.execute('DELETE FROM indicators WHERE panel_id=?', [id]);
  }
  for (final (position, row)
      in (panel['indicators'] as List).cast<Map>().indexed) {
    db.execute(
      'INSERT INTO indicators(id,panel_id,position,measure,source_kind,source_id,'
      'field_type_id,field_id,view,period,wide,name) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
      [
        row['id'],
        id,
        position,
        row['measure'],
        row['source_kind'],
        row['source_id'],
        row['field_type_id'],
        row['field_id'],
        row['view'],
        row['period'],
        row['wide'],
        row['name'],
      ],
    );
  }
}

bool _move(Database db, String id, int offset) {
  if (offset == 0) return false;
  final ids = [
    for (final row in db.select(
      'SELECT id FROM indicator_panels ORDER BY position,id',
    ))
      row['id'] as String,
  ];
  final position = ids.indexOf(id);
  if (offset < -position || offset >= ids.length - position) {
    throw const DatabaseRejection('validation', {'position': 'outOfRange'});
  }
  ids.removeAt(position);
  ids.insert(position + offset, id);
  for (final (index, panelId) in ids.indexed) {
    db.execute(
      'UPDATE indicator_panels SET position=? WHERE id=? AND position<>?',
      [index, panelId, index],
    );
  }
  return true;
}
