import 'package:sqlite3/sqlite3.dart';

import 'package:app/domain/models/focus_session.dart';

/// The values of the focus session row, as sent to a database worker.
Map<String, Object?> encodeFocusSession(FocusSession session) => {
  'taskId': session.taskId,
  'occurrenceId': session.occurrenceId,
  'logId': session.logId,
  'phase': session.phase.name,
  'interval': session.interval,
  'remaining': session.pausedRemaining.inMilliseconds,
  'endsAt': session.endsAt?.millisecondsSinceEpoch,
  'runningSince': session.runningSince?.millisecondsSinceEpoch,
  'revision': session.revision,
};

/// Stores [row], made by [encodeFocusSession], in the caller's transaction.
void writeFocusSession(Database db, Map<String, Object?> row) {
  // One row holds the session.
  db.execute(
    'INSERT OR REPLACE INTO focus_session(singleton,task_id,occurrence_id,log_id,phase,interval_number,remaining_ms,ends_at_ms,running_since_ms,revision) '
    'VALUES (1,?,?,?,?,?,?,?,?,?)',
    [
      row['taskId'],
      row['occurrenceId'],
      row['logId'],
      row['phase'],
      row['interval'],
      row['remaining'],
      row['endsAt'],
      row['runningSince'],
      row['revision'],
    ],
  );
}

/// Whether the stored session is still the one named by [logId] and
/// [revision], so that a write based on it does not overwrite a newer one.
bool holdsFocusSession(Database db, Object? logId, Object? revision) =>
    db.select('SELECT 1 FROM focus_session WHERE log_id=? AND revision=?', [
      logId,
      revision,
    ]).isNotEmpty;
