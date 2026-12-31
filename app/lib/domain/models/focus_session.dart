import 'package:app/domain/value_objects/time_segment.dart';

enum FocusPhase {
  focus(Duration(minutes: 25)),
  shortBreak(Duration(minutes: 5)),
  longBreak(Duration(minutes: 15));

  const FocusPhase(this.length);
  final Duration length;
}

/// A session after a command, with the focus time that command stopped.
/// [stopped] is null when no focus interval was running, so breaks and paused
/// time are never reported (REQ-GOL-011).
typedef FocusStop = ({FocusSession session, TimeSegment? stopped});

/// The single pomodoro-style session for one task (REQ-FOC), linked to one of
/// its occurrences or, when started from task details elsewhere, to the task
/// only (REQ-GOL-049).
///
/// A countdown is stored as its end instant so time away is included. Instants
/// are kept to the millisecond, as stored, so a reloaded session reports exactly
/// the same segment.
class FocusSession {
  FocusSession({
    required this.taskId,
    this.occurrenceId,
    required this.logId,
    this.phase = FocusPhase.focus,
    this.interval = 1,
    this.revision = 0,
    Duration? remaining,
    DateTime? endsAt,
    DateTime? runningSince,
  }) : pausedRemaining = remaining ?? phase.length,
       endsAt = _toMilliseconds(endsAt),
       runningSince = _toMilliseconds(runningSince) {
    if (taskId.isEmpty ||
        occurrenceId?.isEmpty == true ||
        logId.isEmpty ||
        runningSince != null && (endsAt == null || phase != FocusPhase.focus) ||
        interval < 1 ||
        interval > intervals ||
        revision < 0 ||
        pausedRemaining.isNegative ||
        pausedRemaining > phase.length) {
      throw ArgumentError('Invalid focus session');
    }
  }

  static const intervals = 4;

  final String taskId;

  /// The occurrence the session ends with; null for a task-only session.
  final String? occurrenceId;

  /// Identifies this session's focus log, which is created only once focus time
  /// has run.
  final String logId;
  final FocusPhase phase;
  final int interval;
  final int revision;
  final Duration pausedRemaining;
  final DateTime? endsAt;

  /// When the running focus interval began; null when paused or in a break.
  final DateTime? runningSince;

  /// Identifies the exact state that a notification action was issued for.
  String get actionToken => [
    logId,
    revision,
    interval,
    phase.name,
    endsAt?.millisecondsSinceEpoch,
    pausedRemaining.inMilliseconds,
  ].join(':');
  bool get isRunning => endsAt != null;

  Duration remainingAt(DateTime now) {
    final end = endsAt;
    if (end == null) return pausedRemaining;
    final left = end.difference(now.toUtc());
    if (left.isNegative) return Duration.zero;
    return left > phase.length ? phase.length : left;
  }

  FocusSession start(DateTime now) => isRunning
      ? this
      : _with(
          endsAt: now.add(pausedRemaining),
          runningSince: phase == FocusPhase.focus ? now : null,
        );

  FocusStop pause(DateTime now) => isRunning
      ? _stop(_with(remaining: remainingAt(now)), now)
      : (session: this, stopped: null);

  /// Records elapsed focus while keeping the original countdown running.
  FocusStop checkpoint(DateTime now) {
    final since = runningSince, end = endsAt;
    if (since == null || end == null) return (session: this, stopped: null);
    final until = _toMilliseconds(now.isBefore(end) ? now : end)!;
    if (!until.isAfter(since)) return (session: this, stopped: null);
    return _stop(
      _with(remaining: pausedRemaining, endsAt: end, runningSince: until),
      until,
    );
  }

  /// Stops the countdown for the last time.
  FocusStop end(DateTime now) => pause(now);

  /// Resets the interval to its full length, paused. A running focus interval
  /// is stopped, and its time so far is reported (REQ-GOL-012).
  FocusStop restart(DateTime now) => _stop(_with(), now);

  /// Switches to [next], paused. A running focus interval is stopped, and its
  /// time so far is reported (REQ-GOL-012).
  FocusStop select(FocusPhase next, DateTime now) =>
      _stop(_with(phase: next), now);

  /// The same session with another focus log, used when the log it pointed to
  /// no longer holds its time (REQ-GOL-015).
  FocusSession withLogId(String id) => FocusSession(
    taskId: taskId,
    occurrenceId: occurrenceId,
    logId: id,
    phase: phase,
    interval: interval,
    revision: revision,
    remaining: pausedRemaining,
    endsAt: endsAt,
    runningSince: runningSince,
  );

  /// Moves to the following interval, paused. Skipping a break starts the next
  /// focus interval running, so a session can go on past four intervals
  /// (REQ-GOL-049).
  FocusStop skip(DateTime now) {
    final stop = _advance(now);
    return phase == FocusPhase.focus
        ? stop
        : (session: stop.session.start(now), stopped: stop.stopped);
  }

  FocusStop _advance(DateTime now) => _stop(switch (phase) {
    FocusPhase.focus => _with(
      phase: interval == intervals
          ? FocusPhase.longBreak
          : FocusPhase.shortBreak,
    ),
    FocusPhase.shortBreak => _with(
      phase: FocusPhase.focus,
      interval: interval % intervals + 1,
    ),
    FocusPhase.longBreak => _with(phase: FocusPhase.focus, interval: 1),
  }, now);

  /// Moves an elapsed countdown to the following interval, paused. Otherwise
  /// returns this session unchanged.
  FocusStop complete(DateTime now) =>
      isRunning && remainingAt(now) == Duration.zero
      ? _advance(now)
      : (session: this, stopped: null);

  /// Pairs [next] with the focus time this session ran until [now], which never
  /// passes the end of the interval.
  FocusStop _stop(FocusSession next, DateTime now) {
    final since = runningSince, end = endsAt;
    if (since == null || end == null) return (session: next, stopped: null);
    final until = now.isBefore(end) ? now : end;
    return (
      session: next,
      // The device clock may have moved back past the start.
      stopped: until.isAfter(since) ? TimeSegment(since, until) : null,
    );
  }

  FocusSession _with({
    FocusPhase? phase,
    int? interval,
    Duration? remaining,
    DateTime? endsAt,
    DateTime? runningSince,
  }) => FocusSession(
    taskId: taskId,
    occurrenceId: occurrenceId,
    logId: logId,
    phase: phase ?? this.phase,
    interval: interval ?? this.interval,
    revision: revision + 1,
    remaining: remaining,
    endsAt: endsAt,
    runningSince: runningSince,
  );

  static DateTime? _toMilliseconds(DateTime? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          value.millisecondsSinceEpoch,
          isUtc: true,
        );
}
