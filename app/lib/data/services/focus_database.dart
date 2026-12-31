import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

class FocusDatabase {
  const FocusDatabase({required this.path});
  final String path;

  Future<Map<String, Object?>> request(Map<String, Object?> data) =>
      compute(_worker, {...data, 'path': path});
}

Map<String, Object?> _worker(Map<String, Object?> r) {
  Database? db;
  try {
    db = sqlite3.open(r['path'] as String, mode: OpenMode.readWrite);
    db.execute('PRAGMA busy_timeout=5000');
    db.execute('PRAGMA foreign_keys=ON');
    if (r['operation'] == 'load') {
      final rows = db.select('SELECT * FROM focus_session');
      return {
        'session': rows.isEmpty ? null : Map<String, Object?>.from(rows.single),
      };
    }
    db.execute('BEGIN IMMEDIATE');
    final expected = r['expectedLogId'];
    if (expected != null || r['requireEmpty'] == true) {
      final rows = db.select('SELECT log_id, revision FROM focus_session');
      final matches = expected == null
          ? rows.isEmpty
          : rows.isNotEmpty &&
                rows.single['log_id'] == expected &&
                rows.single['revision'] == r['expectedRevision'];
      if (!matches) {
        db.execute('ROLLBACK');
        return {'failure': 'staleRevision'};
      }
    }
    if (r['operation'] == 'clear') {
      db.execute('DELETE FROM focus_session');
    } else {
      // One row holds the session.
      db.execute(
        'INSERT OR REPLACE INTO focus_session(singleton,task_id,occurrence_id,log_id,phase,interval_number,remaining_ms,ends_at_ms,running_since_ms,revision) '
        'VALUES (1,?,?,?,?,?,?,?,?,?)',
        [
          r['taskId'],
          r['occurrenceId'],
          r['logId'],
          r['phase'],
          r['interval'],
          r['remaining'],
          r['endsAt'],
          r['runningSince'],
          r['revision'],
        ],
      );
    }
    db.execute('COMMIT');
    return {};
  } catch (_) {
    if (db != null && !db.autocommit) db.execute('ROLLBACK');
    return {'failure': 'storageUnavailable'};
  } finally {
    db?.close();
  }
}
