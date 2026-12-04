enum FocusPhase {
  focus(Duration(minutes: 25)),
  shortBreak(Duration(minutes: 5)),
  longBreak(Duration(minutes: 15));

  const FocusPhase(this.length);
  final Duration length;
}

/// The single pomodoro-style session for one task occurrence (REQ-FOC).
///
/// A countdown is stored as its end instant so time away is included.
class FocusSession {
  FocusSession({
    required this.taskId,
    required this.occurrenceId,
    this.phase = FocusPhase.focus,
    this.interval = 1,
    Duration? remaining,
    DateTime? endsAt,
  }) : pausedRemaining = remaining ?? phase.length,
       endsAt = endsAt?.toUtc() {
    if (taskId.isEmpty ||
        occurrenceId.isEmpty ||
        interval < 1 ||
        interval > intervals ||
        pausedRemaining.isNegative ||
        pausedRemaining > phase.length) {
      throw ArgumentError('Invalid focus session');
    }
  }

  static const intervals = 4;

  final String taskId, occurrenceId;
  final FocusPhase phase;
  final int interval;
  final Duration pausedRemaining;
  final DateTime? endsAt;

  bool get isRunning => endsAt != null;

  Duration remainingAt(DateTime now) {
    final end = endsAt;
    if (end == null) return pausedRemaining;
    final left = end.difference(now.toUtc());
    if (left.isNegative) return Duration.zero;
    return left > phase.length ? phase.length : left;
  }

  FocusSession start(DateTime now) =>
      isRunning ? this : _with(endsAt: now.add(pausedRemaining));

  FocusSession pause(DateTime now) =>
      isRunning ? _with(remaining: remainingAt(now)) : this;

  FocusSession restart() => _with();

  FocusSession select(FocusPhase next) => _with(phase: next);

  FocusSession skip() => switch (phase) {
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
  };

  /// Moves an elapsed countdown to the following interval, paused.
  FocusSession settle(DateTime now) =>
      isRunning && remainingAt(now) == Duration.zero ? skip() : this;

  FocusSession _with({
    FocusPhase? phase,
    int? interval,
    Duration? remaining,
    DateTime? endsAt,
  }) => FocusSession(
    taskId: taskId,
    occurrenceId: occurrenceId,
    phase: phase ?? this.phase,
    interval: interval ?? this.interval,
    remaining: remaining,
    endsAt: endsAt,
  );
}
