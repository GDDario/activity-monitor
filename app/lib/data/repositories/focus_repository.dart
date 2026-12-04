import 'package:app/data/services/focus_database.dart';
import 'package:app/domain/models/focus_session.dart';

class FocusFailure implements Exception {
  const FocusFailure(this.code);
  final String code;
}

abstract class FocusStore {
  Future<FocusSession?> load();
  Future<void> save(FocusSession session, DateTime now);
  Future<void> clear();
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
    final end = row['ends_at_ms'] as int?;
    return FocusSession(
      taskId: row['task_id'] as String,
      occurrenceId: row['occurrence_id'] as String,
      phase: FocusPhase.values.byName(row['phase'] as String),
      interval: row['interval_number'] as int,
      remaining: Duration(milliseconds: row['remaining_ms'] as int),
      endsAt: end == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(end, isUtc: true),
    );
  }

  @override
  Future<void> save(FocusSession session, DateTime now) async {
    await _request({
      'operation': 'save',
      'taskId': session.taskId,
      'occurrenceId': session.occurrenceId,
      'phase': session.phase.name,
      'interval': session.interval,
      'remaining': session.pausedRemaining.inMilliseconds,
      'endsAt': session.endsAt?.millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> clear() async {
    await _request({'operation': 'clear'});
  }
}
