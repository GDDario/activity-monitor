import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/focus_session.dart';

final _start = DateTime.utc(2026, 12, 3, 12);
FocusSession _ready() => FocusSession(taskId: 't', occurrenceId: 'o');

void main() {
  test('counts down while running and holds while paused', () {
    final running = _ready().start(_start);
    final later = _start.add(const Duration(seconds: 60));
    final paused = running.pause(later);
    expect(paused.isRunning, isFalse);
    expect(
      paused.remainingAt(later.add(const Duration(hours: 1))),
      const Duration(minutes: 24),
    );
  });

  test('cycles through short breaks and a long break after four', () {
    var session = _ready();
    for (var interval = 1; interval < 4; interval++) {
      session = session.skip();
      expect(session.phase, FocusPhase.shortBreak);
      expect(session.interval, interval);
      session = session.skip();
      expect(session.phase, FocusPhase.focus);
      expect(session.interval, interval + 1);
    }
    session = session.skip();
    expect(session.phase, FocusPhase.longBreak);
    expect(session.skip().interval, 1);
  });

  test('an elapsed countdown settles into the next interval, paused', () {
    final running = _ready().start(_start);
    final late = _start.add(const Duration(hours: 3));
    expect(running.remainingAt(late), Duration.zero);
    final next = running.settle(late);
    expect(next.phase, FocusPhase.shortBreak);
    expect(next.isRunning, isFalse);
    expect(next.remainingAt(late), const Duration(minutes: 5));
  });

  test('clock changes never exceed the interval length', () {
    final running = _ready().start(_start);
    expect(
      running.remainingAt(_start.subtract(const Duration(days: 1))),
      const Duration(minutes: 25),
    );
  });

  test('choosing and restarting reset the full duration, paused', () {
    final chosen = _ready().start(_start).select(FocusPhase.longBreak);
    expect(chosen.isRunning, isFalse);
    expect(chosen.remainingAt(_start), const Duration(minutes: 15));
    expect(
      chosen.start(_start).restart().remainingAt(_start),
      const Duration(minutes: 15),
    );
  });
}
