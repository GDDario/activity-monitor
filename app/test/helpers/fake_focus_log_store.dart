import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/value_objects/time_segment.dart';

/// Focus logs kept in memory, following the rules of
/// [TrackingRepository.appendFocusSegment].
class FakeFocusLogStore implements FocusLogStore {
  FakeFocusLogStore(this.sessions);

  /// Where the session saved together with a segment goes.
  final FocusStore sessions;

  /// Segments by log id, in the order stored.
  final Map<String, List<TimeSegment>> logs = {};

  /// Owning task by log id.
  final Map<String, String> owners = {};

  /// Tasks whose type has no Duration field.
  final Set<String> withoutDuration = {};

  /// Log id and segment start of appends that conflict, as an overlap would.
  final Set<(String, DateTime)> conflicts = {};

  /// Codes to throw from the next appends, one per call.
  final List<String> failures = [];

  /// Tasks that no longer exist: appending to them fails with notFound.
  final Set<String> missingTasks = {};

  int appends = 0;
  int existsReads = 0;

  Duration total(String logId) => (logs[logId] ?? const []).fold(
    Duration.zero,
    (sum, s) => sum + s.duration,
  );

  @override
  Future<void> appendFocusSegment({
    required String taskId,
    required String logId,
    required TimeSegment segment,
    FocusSession? session,
    FocusSession? expected,
  }) async {
    appends++;
    if (missingTasks.contains(taskId)) throw const TrackingFailure('notFound');
    if (failures.isNotEmpty) throw TrackingFailure(failures.removeAt(0));
    if (withoutDuration.contains(taskId)) {
      throw const TrackingFailure('noDurationField');
    }
    if (conflicts.contains((logId, segment.start)) ||
        owners[logId] != null && owners[logId] != taskId) {
      throw const TrackingFailure('conflict');
    }
    final held = logs[logId] ?? const <TimeSegment>[];
    final repeated = held.any(
      (s) =>
          s.start == segment.start ||
          s.end == segment.end && s.start.isBefore(segment.start),
    );
    if (!repeated &&
        held.any(
          (s) => segment.start.isBefore(s.end) && s.start.isBefore(segment.end),
        )) {
      throw const TrackingFailure('conflict');
    }
    // Saved first, so that its failure leaves no time, as one transaction would.
    if (session != null) {
      try {
        await sessions.save(session, segment.end, expected: expected);
      } on FocusFailure catch (e) {
        throw TrackingFailure(e.code);
      }
    }
    final stored = logs.putIfAbsent(logId, () => []);
    owners[logId] = taskId;
    if (repeated) return;
    final previous = stored.indexWhere((s) => s.end == segment.start);
    if (previous < 0) {
      stored.add(segment);
    } else {
      stored[previous] = TimeSegment(stored[previous].start, segment.end);
    }
  }

  /// Removes log [logId], as the user deleting it would.
  void delete(String logId) {
    logs.remove(logId);
    owners.remove(logId);
  }

  @override
  Future<bool> logExists(String taskId, String logId) async {
    existsReads++;
    return owners[logId] == taskId;
  }

  @override
  Future<bool> recordsFocusTime(String taskId) async =>
      !withoutDuration.contains(taskId);
}
