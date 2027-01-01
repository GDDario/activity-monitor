import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/data/services/database/wait_for_locks.dart';

import 'package:app/data/services/database/focus_session_row.dart';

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
    waitForLocks(db, const Duration(seconds: 5));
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
      final empty = db.select('SELECT 1 FROM focus_session').isEmpty;
      // Clearing a session that is already gone has nothing to overwrite.
      final matches = empty
          ? expected == null || r['operation'] == 'clear'
          : expected != null &&
                holdsFocusSession(db, expected, r['expectedRevision']);
      if (!matches) {
        db.execute('ROLLBACK');
        return {'failure': 'staleRevision'};
      }
    }
    if (r['operation'] == 'clear') {
      db.execute('DELETE FROM focus_session');
    } else {
      writeFocusSession(db, r);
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
