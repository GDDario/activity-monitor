import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/use_cases/record_focus_time.dart';
import 'package:app/domain/value_objects/time_segment.dart';

import '../helpers/fake_focus_log_store.dart';
import '../helpers/fake_focus_store.dart';

void main() {
  final start = DateTime.utc(2026, 12, 3, 12);
  late FakeFocusStore sessions;
  late FakeFocusLogStore logs;
  late RecordFocusTime record;
  var ids = 0;

  setUp(() {
    ids = 0;
    sessions = FakeFocusStore();
    logs = FakeFocusLogStore();
    record = RecordFocusTime(
      sessions: sessions,
      logs: logs,
      newLogId: () => 'new-${++ids}',
      clock: () => start,
    );
  });

  FocusSession running() => FocusSession(
    taskId: 'task',
    occurrenceId: 'occ',
    logId: 'log',
  ).start(start);

  /// The stop of [minutes] of focus of a running session.
  FocusStop stopAfter(int minutes, [FocusSession? from]) {
    final session = from ?? running();
    return session.pause(session.runningSince!.add(Duration(minutes: minutes)));
  }

  test('stores the stopped time and then the stopped session', () async {
    final saved = await record.execute(FocusRecording(stopAfter(10)));

    expect(logs.logs['log'], [
      TimeSegment(start, start.add(const Duration(minutes: 10))),
    ]);
    expect(logs.owners['log'], 'task');
    expect(saved.runningSince, isNull);
    expect(sessions.session!.isRunning, isFalse);
    expect(sessions.session!.logId, 'log');
  });

  test('a stop without focus time creates no log', () async {
    final resting = FocusSession(
      taskId: 'task',
      occurrenceId: 'occ',
      logId: 'log',
      phase: FocusPhase.shortBreak,
    ).start(start).pause(start.add(const Duration(minutes: 2)));

    await record.execute(FocusRecording(resting));

    expect(logs.appends, 0);
    expect(logs.logs, isEmpty);
    expect(sessions.session, isNotNull);
  });

  test('a task without a Duration field records nothing', () async {
    logs.withoutDuration.add('task');

    final saved = await record.execute(FocusRecording(stopAfter(10)));

    expect(logs.logs, isEmpty);
    expect(saved.isRunning, isFalse);
    expect(sessions.session, isNotNull);
  });

  test('two focus runs make one log with two segments', () async {
    final first = stopAfter(10);
    await record.execute(FocusRecording(first));
    final again = first.session.start(start.add(const Duration(minutes: 40)));
    await record.execute(FocusRecording(stopAfter(15, again)));

    expect(logs.logs['log'], hasLength(2));
    expect(logs.total('log'), const Duration(minutes: 25));
  });

  test(
    'a failed session save is retried without duplicating the time',
    () async {
      final recording = FocusRecording(stopAfter(10));
      sessions.failure = 'storageUnavailable';

      await expectLater(
        record.execute(recording),
        throwsA(isA<FocusFailure>()),
      );
      expect(logs.total('log'), const Duration(minutes: 10));

      await record.execute(recording);

      expect(logs.logs['log'], hasLength(1));
      expect(logs.total('log'), const Duration(minutes: 10));
      expect(sessions.session!.isRunning, isFalse);
    },
  );

  test('a failed append saves nothing and is retried', () async {
    final recording = FocusRecording(stopAfter(10));
    logs.failures.add('storageUnavailable');

    await expectLater(
      record.execute(recording),
      throwsA(isA<TrackingFailure>()),
    );
    expect(sessions.session, isNull);
    expect(logs.logs, isEmpty);

    await record.execute(recording);

    expect(logs.total('log'), const Duration(minutes: 10));
    expect(sessions.session, isNotNull);
  });

  test('a deleted focus log is replaced by a new one (REQ-GOL-015)', () async {
    await record.execute(FocusRecording(stopAfter(10)));
    logs.delete('log');
    final later = stopAfter(
      10,
      sessions.session!.start(start.add(const Duration(minutes: 30))),
    );

    final saved = await record.execute(FocusRecording(later, logExisted: true));

    expect(saved.logId, 'new-1');
    expect(sessions.session!.logId, 'new-1');
    expect(logs.logs.keys, ['new-1']);
    expect(logs.total('new-1'), const Duration(minutes: 10));
  });

  test('a retry after a save failure keeps the new log it chose', () async {
    await record.execute(FocusRecording(stopAfter(10)));
    logs.delete('log');
    final recording = FocusRecording(
      stopAfter(
        10,
        sessions.session!.start(start.add(const Duration(minutes: 30))),
      ),
      logExisted: true,
    );
    sessions.failure = 'storageUnavailable';
    await expectLater(record.execute(recording), throwsA(isA<FocusFailure>()));

    await record.execute(recording);

    expect(logs.logs.keys, ['new-1']);
    expect(logs.logs['new-1'], hasLength(1));
    expect(sessions.session!.logId, 'new-1');
    expect(ids, 1);
  });

  test('a log still stored keeps its id', () async {
    await record.execute(FocusRecording(stopAfter(10)));
    final later = stopAfter(
      10,
      sessions.session!.start(start.add(const Duration(minutes: 30))),
    );

    final saved = await record.execute(FocusRecording(later, logExisted: true));

    expect(saved.logId, 'log');
    expect(logs.logs['log'], hasLength(2));
  });

  test('time that no longer fits the log starts a new one', () async {
    await record.execute(FocusRecording(stopAfter(10)));
    final later = stopAfter(
      10,
      sessions.session!.start(start.add(const Duration(minutes: 30))),
    );
    logs.conflicts.add(('log', later.stopped!.start));

    final saved = await record.execute(FocusRecording(later));

    expect(saved.logId, 'new-1');
    expect(logs.total('log'), const Duration(minutes: 10));
    expect(logs.total('new-1'), const Duration(minutes: 10));
    // Only the first overlap is worked around: the new log is not conflicted.
    expect(logs.logs.keys, ['log', 'new-1']);
  });
}
