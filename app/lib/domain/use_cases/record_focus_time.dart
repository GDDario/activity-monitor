import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/value_objects/time_segment.dart';

/// One stop of focus time to record, kept until it is fully recorded.
///
/// Recording is retried with the same instance, so the choices made while
/// recording (which log receives the time) are never made twice and the same
/// segment is always resent: storage ignores a repeated segment start, so a
/// retry with a different end would lose time.
class FocusRecording {
  FocusRecording(FocusStop stop, {this.logExisted = false, this.expected})
    : session = stop.session,
      segment = stop.stopped;

  /// The session to save once the time is stored; its log id may change.
  FocusSession session;
  final FocusSession? expected;

  /// The focus time to store; null when no focus interval was running.
  final TimeSegment? segment;

  /// Whether the session's log was known to exist before this stop. A log that
  /// is missing then was deleted by the user (REQ-GOL-015).
  bool logExisted;

  bool _stored = false;

  /// Whether the time was really written into a log; false when the task's
  /// type has no Duration field or there was no time to record.
  bool get written => _written;
  bool _written = false;
}

/// Stores the focus time a session stopped into its focus log and then saves
/// the stopped session (REQ-GOL-011, REQ-GOL-012).
class RecordFocusTime {
  RecordFocusTime({
    required this.sessions,
    required this.logs,
    required this.newLogId,
    required this.clock,
  });

  final FocusStore sessions;
  final FocusLogStore logs;
  final String Function() newLogId;
  final DateTime Function() clock;

  /// Records [recording] and returns the saved session.
  ///
  /// A task whose type has no Duration field records no time. Throws a
  /// [TrackingFailure] or [FocusFailure] when storage fails; calling again with
  /// the same [recording] continues without duplicating time.
  Future<FocusSession> execute(FocusRecording recording) async {
    final segment = recording.segment;
    if (segment != null && !recording._stored) {
      await _store(recording, segment);
      recording._stored = true;
    }
    await sessions.save(
      recording.session,
      clock(),
      expected: recording.expected,
    );
    return recording.session;
  }

  Future<void> _store(FocusRecording recording, TimeSegment segment) async {
    final session = recording.session;
    if (recording.logExisted &&
        !await logs.logExists(session.taskId, session.logId)) {
      // The user deleted the focus log: later time starts a new one.
      _startNewLog(recording);
    }
    try {
      await _append(recording, segment);
      recording._written = true;
    } on TrackingFailure catch (e) {
      switch (e.code) {
        case 'noDurationField':
          return;
        case 'conflict':
          // The user changed the log's times so that this time no longer fits.
          _startNewLog(recording);
          await _append(recording, segment);
          recording._written = true;
        default:
          rethrow;
      }
    }
  }

  Future<void> _append(FocusRecording recording, TimeSegment segment) =>
      logs.appendFocusSegment(
        taskId: recording.session.taskId,
        logId: recording.session.logId,
        segment: segment,
      );

  void _startNewLog(FocusRecording recording) {
    recording.session = recording.session.withLogId(newLogId());
    recording.logExisted = false;
  }
}
