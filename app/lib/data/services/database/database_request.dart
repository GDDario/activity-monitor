import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/wait_for_locks.dart';

class DatabaseRejection implements Exception {
  const DatabaseRejection(this.code, [this.fields = const {}]);
  final String code;
  final Map<String, String> fields;
}

Map<String, Object?> runDatabaseRequest(
  Map<String, Object?> request,
  Map<String, Object?> Function(Database db) run,
) {
  Database? db;
  try {
    db = sqlite3.open(request['path'] as String, mode: OpenMode.readWrite);
    db.execute('PRAGMA foreign_keys=ON');
    waitForLocks(db, request['lockTimeout'] as Duration);
    // A read sees one snapshot; a write reserves the lock before checking revisions.
    db.execute(request['operation'] == 'load' ? 'BEGIN' : 'BEGIN IMMEDIATE');
    final result = run(db);
    db.execute('COMMIT');
    return result;
  } on DatabaseRejection catch (e) {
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

void _rollback(Database? db) {
  if (db == null || db.autocommit) return;
  try {
    db.execute('ROLLBACK');
  } on SqliteException {
    // Closing the database discards the transaction as well.
  }
}
