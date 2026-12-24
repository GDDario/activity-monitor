import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/database/wait_for_locks.dart';

/// Creates or migrates the database at [path].
///
/// [lockTimeout] limits each wait for another connection's lock.
void initializeDatabaseAtPath(
  String path, {
  Duration lockTimeout = const Duration(seconds: 5),
}) {
  final db = sqlite3.open(path);
  try {
    waitForLocks(db, lockTimeout);
    migrateDatabase(db);
  } finally {
    db.close();
  }
}
