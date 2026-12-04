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
    if (r['operation'] == 'clear') {
      db.execute('DELETE FROM focus_session');
    } else {
      // REQ-FOC-004: checked in the same transaction as the write.
      if (r['endsAt'] != null &&
          db
              .select(
                r"SELECT 1 FROM task_tracking_timer WHERE COALESCE(json_extract(payload,'$.cleared'),0)=0 AND json_extract(payload,'$.stoppedSeconds') IS NULL",
              )
              .isNotEmpty) {
        db.execute('ROLLBACK');
        return {'failure': 'timerRunning'};
      }
      db.execute(
        'INSERT OR REPLACE INTO focus_session(singleton,task_id,occurrence_id,phase,interval_number,remaining_ms,ends_at_ms) VALUES (1,?,?,?,?,?,?)',
        [
          r['taskId'],
          r['occurrenceId'],
          r['phase'],
          r['interval'],
          r['remaining'],
          r['endsAt'],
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
