import 'package:app/data/services/focus_database.dart';
import 'package:app/domain/models/focus_session.dart';

class FocusFailure implements Exception {
  const FocusFailure(this.code);
  final String code;
}

abstract class FocusStore {
  Future<FocusSession?> load();
  Future<void> save(
    FocusSession session,
    DateTime now, {
    FocusSession? expected,
    bool requireEmpty = false,
  });
  Future<void> clear({FocusSession? expected});
}

class FocusRepository implements FocusStore {
  const FocusRepository(this.database);
  final FocusDatabase database;

  Future<Map<String, Object?>> _request(Map<String, Object?> data) async {
    final result = await database.request(data);
    if (result['failure'] case final String code) throw FocusFailure(code);
    return result;
  }

  @override
  Future<FocusSession?> load() async {
    final row = (await _request({'operation': 'load'}))['session'] as Map?;
    if (row == null) return null;
    DateTime? instant(String column) => switch (row[column] as int?) {
      null => null,
      final ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    };
    return FocusSession(
      taskId: row['task_id'] as String,
      occurrenceId: row['occurrence_id'] as String?,
      logId: row['log_id'] as String,
      phase: FocusPhase.values.byName(row['phase'] as String),
      interval: row['interval_number'] as int,
      revision: row['revision'] as int,
      remaining: Duration(milliseconds: row['remaining_ms'] as int),
      endsAt: instant('ends_at_ms'),
      runningSince: instant('running_since_ms'),
    );
  }

  @override
  Future<void> save(
    FocusSession session,
    DateTime now, {
    FocusSession? expected,
    bool requireEmpty = false,
  }) async {
    await _request({
      'operation': 'save',
      'taskId': session.taskId,
      'occurrenceId': session.occurrenceId,
      'logId': session.logId,
      'phase': session.phase.name,
      'interval': session.interval,
      'remaining': session.pausedRemaining.inMilliseconds,
      'endsAt': session.endsAt?.millisecondsSinceEpoch,
      'runningSince': session.runningSince?.millisecondsSinceEpoch,
      'revision': session.revision,
      'expectedLogId': expected?.logId,
      'expectedRevision': expected?.revision,
      'requireEmpty': requireEmpty,
    });
  }

  @override
  Future<void> clear({FocusSession? expected}) async {
    await _request({
      'operation': 'clear',
      'expectedLogId': expected?.logId,
      'expectedRevision': expected?.revision,
    });
  }
}
