import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/value_objects/time_segment.dart';

final _start = DateTime.utc(2026, 12, 3, 12);
FocusSession _ready() =>
    FocusSession(taskId: 't', occurrenceId: 'o', logId: 'log');
DateTime _at(int minutes) => _start.add(Duration(minutes: minutes));

void main() {
  test('counts down while running and holds while paused', () {
    final running = _ready().start(_start);
    final later = _start.add(const Duration(seconds: 60));
    final paused = running.pause(later).session;
    expect(paused.isRunning, isFalse);
    expect(
      paused.remainingAt(later.add(const Duration(hours: 1))),
      const Duration(minutes: 24),
    );
  });

  test('cycles through short breaks and a long break after four', () {
    var session = _ready();
    for (var interval = 1; interval < 4; interval++) {
      session = session.skip(_start).session;
      expect(session.phase, FocusPhase.shortBreak);
      expect(session.interval, interval);
      session = session.skip(_start).session;
      expect(session.phase, FocusPhase.focus);
      expect(session.interval, interval + 1);
    }
    session = session.skip(_start).session;
    expect(session.phase, FocusPhase.longBreak);
    expect(session.skip(_start).session.interval, 1);
  });

  test('an elapsed countdown settles into the next interval, paused', () {
    final running = _ready().start(_start);
    final late = _start.add(const Duration(hours: 3));
    expect(running.remainingAt(late), Duration.zero);
    final next = running.complete(late).session;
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
    final chosen = _ready()
        .start(_start)
        .select(FocusPhase.longBreak, _start)
        .session;
    expect(chosen.isRunning, isFalse);
    expect(chosen.remainingAt(_start), const Duration(minutes: 15));
    expect(
      chosen.start(_start).restart(_start).session.remainingAt(_start),
      const Duration(minutes: 15),
    );
  });

  test('pausing between two focus runs emits one segment for each', () {
    final first = _ready().start(_start).pause(_at(10));
    expect(first.stopped, TimeSegment(_start, _at(10)));
    expect(first.session.runningSince, isNull);

    final second = first.session.start(_at(40)).pause(_at(55));
    expect(second.stopped, TimeSegment(_at(40), _at(55)));
  });

  test('a finished interval emits its segment up to its end', () {
    final stop = _ready().start(_start).complete(_at(180));
    expect(stop.stopped, TimeSegment(_start, _at(25)));
    expect(stop.session.phase, FocusPhase.shortBreak);
    expect(stop.session.runningSince, isNull);
  });

  test('completing an unfinished interval changes and emits nothing', () {
    final running = _ready().start(_start);
    final stop = running.complete(_at(10));
    expect(stop.session, same(running));
    expect(stop.stopped, isNull);
  });

  test('skipping a running focus interval emits the time it ran', () {
    final stop = _ready().start(_start).skip(_at(7));
    expect(stop.stopped, TimeSegment(_start, _at(7)));
    expect(stop.session.phase, FocusPhase.shortBreak);
  });

  test('ending a running focus interval emits the time it ran', () {
    final stop = _ready().start(_start).end(_at(12));
    expect(stop.stopped, TimeSegment(_start, _at(12)));
    expect(stop.session.isRunning, isFalse);
    expect(stop.session.runningSince, isNull);
  });

  test('stopping after the interval elapsed never exceeds its end', () {
    final running = _ready().start(_start);
    final expected = TimeSegment(_start, _at(25));
    expect(running.pause(_at(60)).stopped, expected);
    expect(running.skip(_at(60)).stopped, expected);
    expect(running.end(_at(60)).stopped, expected);
  });

  test('restarting a running focus interval emits the time it ran', () {
    final stop = _ready().start(_start).restart(_at(9));
    expect(stop.stopped, TimeSegment(_start, _at(9)));
    expect(stop.session.isRunning, isFalse);
    expect(stop.session.runningSince, isNull);
    expect(stop.session.remainingAt(_at(9)), const Duration(minutes: 25));
  });

  test('changing phase during a running focus interval emits its time', () {
    final stop = _ready().start(_start).select(FocusPhase.shortBreak, _at(4));
    expect(stop.stopped, TimeSegment(_start, _at(4)));
    expect(stop.session.phase, FocusPhase.shortBreak);
    expect(stop.session.isRunning, isFalse);
  });

  test('restarting or choosing a phase never emits more than the interval', () {
    final running = _ready().start(_start);
    final expected = TimeSegment(_start, _at(25));
    expect(running.restart(_at(60)).stopped, expected);
    expect(running.select(FocusPhase.focus, _at(60)).stopped, expected);
  });

  test('restarting or choosing a phase emits nothing without focus time', () {
    final paused = _ready().start(_start).pause(_at(10)).session;
    expect(paused.restart(_at(20)).stopped, isNull);
    expect(paused.select(FocusPhase.longBreak, _at(20)).stopped, isNull);
    final resting = _ready().select(FocusPhase.shortBreak, _start).session;
    expect(resting.start(_start).restart(_at(2)).stopped, isNull);
    expect(
      resting.start(_start).select(FocusPhase.focus, _at(2)).stopped,
      isNull,
    );
  });

  test('a paused focus interval emits nothing', () {
    final paused = _ready().start(_start).pause(_at(10)).session;
    expect(paused.pause(_at(20)).stopped, isNull);
    expect(paused.complete(_at(60)).stopped, isNull);
    expect(paused.end(_at(20)).stopped, isNull);
    expect(paused.skip(_at(20)).stopped, isNull);
  });

  test('breaks emit nothing', () {
    for (final phase in [FocusPhase.shortBreak, FocusPhase.longBreak]) {
      final running = _ready().select(phase, _start).session.start(_start);
      expect(running.runningSince, isNull);
      expect(running.pause(_at(2)).stopped, isNull);
      expect(running.skip(_at(2)).stopped, isNull);
      expect(running.end(_at(2)).stopped, isNull);
      expect(running.complete(_at(60)).stopped, isNull);
    }
  });

  test('starting a running interval again keeps when it began', () {
    final running = _ready().start(_start).start(_at(5));
    expect(running.runningSince, _start);
  });

  test('a clock moved back before the start emits nothing', () {
    expect(_ready().start(_start).pause(_at(-5)).stopped, isNull);
  });

  test('instants are kept to the millisecond so they survive storage', () {
    final precise = _start.add(const Duration(microseconds: 1234));
    final running = _ready().start(precise);
    final kept = _start.add(const Duration(milliseconds: 1));
    expect(running.runningSince, kept);
    expect(running.endsAt, kept.add(const Duration(minutes: 25)));
  });

  test('the log id lasts through every change of the session', () {
    final running = _ready().start(_start);
    for (final next in [
      running,
      running.pause(_at(1)).session,
      running.skip(_at(1)).session,
      running.complete(_at(60)).session,
      running.end(_at(1)).session,
      running.restart(_at(1)).session,
      running.select(FocusPhase.longBreak, _at(1)).session,
    ]) {
      expect(next.logId, 'log');
    }
  });

  test('another log id changes nothing else', () {
    final running = _ready().start(_start);
    final moved = running.withLogId('other');
    expect(moved.logId, 'other');
    expect(moved.runningSince, running.runningSince);
    expect(moved.endsAt, running.endsAt);
    expect(moved.phase, running.phase);
    expect(moved.interval, running.interval);
  });

  test('rejects an empty log id', () {
    expect(
      () => FocusSession(taskId: 't', occurrenceId: 'o', logId: ''),
      throwsArgumentError,
    );
  });

  test('rejects a running-since instant without a running focus interval', () {
    expect(
      () => FocusSession(
        taskId: 't',
        occurrenceId: 'o',
        logId: 'log',
        runningSince: _start,
      ),
      throwsArgumentError,
    );
    expect(
      () => FocusSession(
        taskId: 't',
        occurrenceId: 'o',
        logId: 'log',
        phase: FocusPhase.shortBreak,
        endsAt: _at(5),
        runningSince: _start,
      ),
      throwsArgumentError,
    );
  });

  group('a session without an occurrence (REQ-GOL-049)', () {
    FocusSession taskOnly() => FocusSession(taskId: 't', logId: 'log');

    test('is valid and keeps no occurrence through every command', () {
      final session = taskOnly();
      expect(session.occurrenceId, isNull);
      expect(session.start(_start).occurrenceId, isNull);
      expect(session.skip(_start).session.occurrenceId, isNull);
      expect(session.withLogId('other').occurrenceId, isNull);
      expect(session.select(FocusPhase.longBreak, _start).session.taskId, 't');
    });

    test('still rejects an empty occurrence id', () {
      expect(
        () => FocusSession(taskId: 't', occurrenceId: '', logId: 'log'),
        throwsArgumentError,
      );
    });
  });

  group('skipping a break (REQ-GOL-049)', () {
    test('starts the next focus interval running', () {
      final onBreak = _ready().skip(_start).session;
      expect(onBreak.phase, FocusPhase.shortBreak);
      final next = onBreak.skip(_at(1));
      expect(next.session.phase, FocusPhase.focus);
      expect(next.session.interval, 2);
      expect(next.session.isRunning, isTrue);
      expect(next.session.runningSince, _at(1));
      expect(next.session.remainingAt(_at(1)), const Duration(minutes: 25));
      expect(next.stopped, isNull);
    });

    test('after the long break starts focus 1 of 4', () {
      final longBreak = _ready().select(FocusPhase.longBreak, _start).session;
      final next = longBreak.skip(_start).session;
      expect(next.interval, 1);
      expect(next.isRunning, isTrue);
    });

    test('an elapsed break still settles into focus, paused', () {
      final onBreak = _ready().skip(_start).session.start(_start);
      final settled = onBreak.complete(_at(10)).session;
      expect(settled.phase, FocusPhase.focus);
      expect(settled.isRunning, isFalse);
    });

    test('skipping focus goes to a paused break', () {
      final next = _ready().start(_start).skip(_at(3)).session;
      expect(next.phase, FocusPhase.shortBreak);
      expect(next.isRunning, isFalse);
    });
  });
}
