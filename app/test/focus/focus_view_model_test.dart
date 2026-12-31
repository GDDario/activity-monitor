import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/home_fixture.dart';

void main() {
  var now = DateTime.utc(2026, 12, 3, 12);
  late FakeFocusStore store;
  late FocusHarness harness;

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 12);
    store = FakeFocusStore();
    harness = FocusHarness(store, () => now)
      ..add(homeTask('walk'))
      ..add(homeTask('read'));
  });

  test('a stale action reloads the current session and never retries a superseded command', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    final original = model.session!;
    store.session = FocusSession(
      taskId: 'read',
      occurrenceId: harness.task('read').occurrence.id.value,
      logId: 'replacement',
    );
    await model.applyNotificationAction(original.actionToken);
    expect(model.failure, 'staleRevision');
    expect(model.session?.taskId, 'read');
    expect(model.session?.isRunning, isFalse);
    await model.toggle();
    expect(store.session?.taskId, 'read');
    expect(store.session?.isRunning, isTrue);
  });

  test(
    'a command meant for a replaced session leaves the new one alone',
    () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      store.session = FocusSession(
        taskId: 'read',
        occurrenceId: harness.task('read').occurrence.id.value,
        logId: 'replacement',
      );
      await model.end();
      expect(store.session?.logId, 'replacement');
      expect(model.session?.logId, 'replacement');
      expect(model.failure, 'staleRevision');
    },
  );

  test('a write refused as stale is reloaded, not repeated', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    store.failure = 'staleRevision';
    await model.toggle();
    expect(model.failure, 'staleRevision');
    expect(model.session?.isRunning, isFalse);
    await model.toggle();
    expect(store.session?.isRunning, isTrue);
  });

  test('a notification action survives saving the time so far, once', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await model.toggle();
    final shown = model.session!.actionToken;
    now = now.add(const Duration(minutes: 5));
    await model.leave();
    expect(model.session!.actionToken, isNot(shown));
    await model.applyNotificationAction(shown);
    expect(store.session!.isRunning, isFalse);
    // The same action again is about a state that is gone.
    await model.applyNotificationAction(shown);
    expect(store.session!.isRunning, isFalse);
  });

  test('begin opens a ready session and toggle runs and pauses it', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    expect(await model.begin(harness.task('walk')), isTrue);
    expect(model.remaining, const Duration(minutes: 25));
    await model.toggle();
    now = now.add(const Duration(seconds: 60));
    await model.toggle();
    expect(model.remaining, const Duration(minutes: 24));
    expect(store.session!.isRunning, isFalse);
  });

  test('each new session gets one log id and keeps it', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await model.toggle();
    await model.skip();
    await model.begin(harness.task('walk'));
    expect(store.session!.logId, 'log-1');
    await model.begin(harness.task('read'), replace: true);
    expect(store.session!.logId, 'log-2');
  });

  test('another task needs explicit replacement', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    expect(await model.begin(harness.task('read')), isFalse);
    expect(store.session!.taskId, 'walk');
    expect(await model.begin(harness.task('read'), replace: true), isTrue);
    expect(store.session!.taskId, 'read');
  });

  test('restores an elapsed session as the next interval', () async {
    store.session = FocusSession(
      taskId: 'walk',
      occurrenceId: 'occ-walk',
      logId: 'log',
    ).start(now);
    now = now.add(const Duration(hours: 1));
    final model = harness.model();
    addTearDown(model.dispose);
    await model.load();
    expect(model.session!.phase, FocusPhase.shortBreak);
    expect(model.session!.isRunning, isFalse);
    expect(model.aggregate!.task.title.value, 'walk');
  });

  test('ends when the occurrence is completed or deleted', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    harness.add(homeTask('walk', completed: true));
    await model.load();
    expect(model.session, isNull);
    expect(store.session, isNull);
    await model.begin(harness.task('read'));
    harness.add(homeTask('read', deleted: true));
    await model.load();
    expect(store.session, isNull);
  });

  test('a refused start is reported and changes nothing', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    store.failure = 'staleRevision';
    await model.toggle();
    expect(model.failure, 'staleRevision');
    expect(model.session!.isRunning, isFalse);
  });

  test('a storage failure keeps the saved session', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    harness.loadFailure = TaskFailureCode.storageUnavailable;
    await model.load();
    expect(model.failure, 'storageUnavailable');
    expect(store.session, isNotNull);
  });

  group('focus time', () {
    final minute = const Duration(minutes: 1);

    Future<FocusViewModel> running([String task = 'walk']) async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task(task));
      await model.toggle();
      return model;
    }

    void after(int minutes) => now = now.add(minute * minutes);

    TimeSegment segment(int from, int to) => TimeSegment(
      DateTime.utc(2026, 12, 3, 12).add(minute * from),
      DateTime.utc(2026, 12, 3, 12).add(minute * to),
    );

    test('a session without focus time leaves no log', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      await model.select(FocusPhase.shortBreak);
      await model.toggle();
      after(3);
      await model.skip();
      await model.end();

      expect(harness.logs.appends, 0);
      expect(harness.logs.logs, isEmpty);
    });

    test(
      'one log holds a segment per uninterrupted run (AC-GOL-007)',
      () async {
        final model = await running();
        after(10);
        await model.toggle();
        after(30);
        await model.toggle();
        after(10);
        await model.end();

        expect(harness.logs.logs, {
          'log-1': [segment(0, 10), segment(40, 50)],
        });
        expect(store.session, isNull);
      },
    );

    test('pausing records the time and saves the paused session', () async {
      final model = await running();
      after(7);
      await model.toggle();

      expect(harness.logs.logs['log-1'], [segment(0, 7)]);
      expect(store.session!.isRunning, isFalse);
      expect(store.session!.runningSince, isNull);
    });

    test('skipping records the time already focused', () async {
      final model = await running();
      after(5);
      await model.skip();

      expect(harness.logs.logs['log-1'], [segment(0, 5)]);
      expect(model.session!.phase, FocusPhase.shortBreak);
    });

    test('restarting records the time already focused', () async {
      final model = await running();
      after(8);
      await model.restart();

      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
      expect(model.session!.isRunning, isFalse);
      expect(model.remaining, const Duration(minutes: 25));
    });

    test('changing phase records the time already focused', () async {
      final model = await running();
      after(6);
      await model.select(FocusPhase.longBreak);

      expect(harness.logs.logs['log-1'], [segment(0, 6)]);
      expect(model.session!.phase, FocusPhase.longBreak);
    });

    test('ending records the time and removes the session', () async {
      final model = await running();
      after(9);
      await model.end();

      expect(harness.logs.logs['log-1'], [segment(0, 9)]);
      expect(model.session, isNull);
      expect(store.session, isNull);
    });

    test(
      'an interval that finished while closed is recorded (AC-GOL-008)',
      () async {
        await running();
        after(60);

        final reopened = harness.model();
        addTearDown(reopened.dispose);
        await reopened.load();

        expect(harness.logs.logs['log-1'], [segment(0, 25)]);
        expect(store.session!.phase, FocusPhase.shortBreak);
        expect(store.session!.runningSince, isNull);
      },
    );

    test('an elapsed interval is recorded when its countdown ends', () async {
      final model = await running();
      after(25);
      await model.skip();

      expect(harness.logs.logs['log-1'], [segment(0, 25)]);
      // The finished interval moved to its break, which skip then left.
      expect(model.session!.phase, FocusPhase.focus);
      expect(model.session!.interval, 2);
    });

    test('leaving the screen records an interval that has finished', () async {
      final model = await running();
      after(30);
      await model.leave();

      expect(harness.logs.logs['log-1'], [segment(0, 25)]);
      expect(store.session!.isRunning, isFalse);
    });

    test('opening a saved running session records elapsed time', () async {
      await running();
      after(8);
      final reopened = harness.model();
      addTearDown(reopened.dispose);
      await reopened.load();
      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
      expect(reopened.session!.isRunning, isTrue);
      after(2);
      await reopened.toggle();
      expect(harness.logs.logs['log-1'], [segment(0, 10)]);
    });

    test(
      'a failed checkpoint retries without duplicating or losing time',
      () async {
        final model = await running();
        after(5);
        store.failure = 'storageUnavailable';
        await model.leave();
        expect(model.failure, 'storageUnavailable');
        after(3);
        await model.load();
        await model.toggle();
        expect(harness.logs.logs['log-1'], [segment(0, 8)]);
      },
    );

    test('ordinary reload does not checkpoint a running session', () async {
      final model = await running();
      after(5);
      await model.load();
      expect(harness.logs.logs, isEmpty);
    });

    test('leaving the screen keeps a running interval running', () async {
      final model = await running();
      after(5);
      await model.leave();

      expect(harness.logs.logs['log-1'], [segment(0, 5)]);
      expect(store.session!.isRunning, isTrue);
      expect(store.session!.endsAt, DateTime.utc(2026, 12, 3, 12, 25));
      after(3);
      await model.toggle();
      expect(harness.logs.logs['log-1'], [segment(0, 8)]);
    });

    test('a second skip after a failed skip is not applied twice', () async {
      final model = await running();
      after(26);
      store.failure = 'storageUnavailable';
      await model.skip();
      expect(model.failure, 'storageUnavailable');

      await model.skip();

      expect(harness.logs.logs['log-1'], [segment(0, 25)]);
      expect(store.session!.phase, FocusPhase.focus);
      expect(store.session!.interval, 2);
      expect(store.session!.isRunning, isTrue);
    });

    test('a pause after a failed leave during a break still applies', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      await model.select(FocusPhase.shortBreak);
      await model.toggle();
      after(2);
      store.failure = 'storageUnavailable';
      await model.leave();
      expect(model.failure, 'storageUnavailable');

      await model.toggle();

      expect(model.failure, isNull);
      expect(store.session!.isRunning, isFalse);
      expect(model.remaining, minute * 3);
    });

    test('a row removed as the reload reads it is cleared locally', () async {
      final model = await running();
      after(5);
      var loads = 0;
      // The first read is the check at the start of the command.
      store.beforeLoad = () {
        if (++loads == 2) {
          harness.logs.logs['log-1'] = [segment(0, 4)];
          store.session = null;
        }
      };
      await model.load();

      expect(harness.logs.logs['log-1'], [segment(0, 4)]);
      expect(harness.logs.appends, 0);
      expect(model.session, isNull);
      expect(store.session, isNull);
    });

    test(
      'a new row replacing the removed row while its task loads is kept',
      () async {
        final model = await running();
        after(5);
        final replacement = FocusSession(taskId: 'read', logId: 'log-2');
        harness.onLoadTask = () => store.session = replacement;
        harness.loadFailure = TaskFailureCode.notFound;
        await model.load();

        expect(harness.logs.appends, 0);
        expect(model.session, isNull);
        expect(store.session, same(replacement));
      },
    );

    test('a task without Duration records nothing and says so', () async {
      harness.logs.withoutDuration.add('walk');
      final model = await running();
      expect(model.countsTowardGoals, isFalse);
      after(5);
      await model.toggle();

      expect(harness.logs.logs, isEmpty);
      expect(store.session!.isRunning, isFalse);
      expect(model.failure, isNull);
    });

    test('a task without Duration never reads its logs on stop', () async {
      harness.logs.withoutDuration.add('walk');
      final model = await running();
      for (var i = 0; i < 3; i++) {
        after(5);
        await model.toggle();
        await model.toggle();
      }

      expect(harness.logs.existsReads, 0);
    });

    test('an occurrence deleted while running keeps its time', () async {
      final model = await running();
      after(5);
      harness.add(homeTask('walk', deleted: true));
      await model.load();

      expect(harness.logs.logs['log-1'], [segment(0, 5)]);
      expect(model.session, isNull);
      expect(store.session, isNull);
    });

    test('a stop for a task that is gone is dropped and cleared', () async {
      final model = await running();
      after(5);
      harness.logs.missingTasks.add('walk');
      await model.toggle();

      expect(model.session, isNull);
      expect(store.session, isNull);
      expect(model.failure, isNull);

      harness.logs.missingTasks.clear();
      expect(await model.begin(harness.task('read')), isTrue);
      expect(model.session!.taskId, 'read');
    });

    test('a task that is gone does not block loading', () async {
      final model = await running();
      after(5);
      harness.logs.failures.add('storageUnavailable');
      await model.toggle();
      expect(model.failure, 'storageUnavailable');
      harness.logs.missingTasks.add('walk');
      await model.load();

      expect(model.session, isNull);
      expect(store.session, isNull);
    });

    test('a task with Duration counts toward goals', () async {
      final model = await running();

      expect(model.countsTowardGoals, isTrue);
    });

    test('a failed save is completed by the next command', () async {
      final model = await running();
      after(10);
      store.failure = 'storageUnavailable';
      await model.toggle();
      expect(model.failure, 'storageUnavailable');
      expect(model.session!.isRunning, isTrue);
      after(5);

      await model.toggle();

      expect(model.failure, isNull);
      expect(harness.logs.logs['log-1'], [segment(0, 10)]);
      expect(model.session!.isRunning, isFalse);
      expect(store.session!.isRunning, isFalse);
    });

    test('a failed record is retried when the session is reloaded', () async {
      final model = await running();
      after(10);
      harness.logs.failures.add('storageUnavailable');
      await model.skip();
      expect(model.failure, 'storageUnavailable');
      expect(harness.logs.logs, isEmpty);

      await model.load();

      expect(harness.logs.logs['log-1'], [segment(0, 10)]);
      expect(model.session!.phase, FocusPhase.shortBreak);
      expect(model.failure, isNull);
    });

    test('later focus time starts a new log after a deletion', () async {
      final model = await running();
      after(10);
      await model.toggle();
      harness.logs.delete('log-1');
      after(20);
      await model.toggle();
      after(5);
      await model.toggle();

      expect(harness.logs.logs, {
        'log-2': [segment(30, 35)],
      });
      expect(store.session!.logId, 'log-2');
    });

    test('a log that was never recorded is not replaced', () async {
      final model = await running();
      after(10);
      await model.toggle();

      expect(store.session!.logId, 'log-1');
      expect(harness.logs.logs.keys, ['log-1']);
    });
  });

  group('focus from a task without an occurrence (REQ-GOL-049)', () {
    setUp(() => harness.titles['book'] = 'Book');

    test('begins a task-only session with no occurrence', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      expect(await model.beginTask('book', 'Book'), isTrue);
      expect(store.session!.occurrenceId, isNull);
      expect(model.title, 'Book');
      expect(model.aggregate, isNull);
      expect(await model.beginTask('book', 'Book'), isTrue);
      expect(store.session!.logId, 'log-1');
    });

    test('another task needs explicit replacement', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.begin(harness.task('walk'));
      expect(await model.beginTask('book', 'Book'), isFalse);
      expect(store.session!.taskId, 'walk');
      expect(await model.beginTask('book', 'Book', replace: true), isTrue);
      expect(store.session!.occurrenceId, isNull);
    });

    test('survives completing an occurrence of the same task', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.beginTask('walk', 'walk');
      harness.titles['walk'] = 'walk';
      harness.add(homeTask('walk', completed: true));
      await model.load();
      expect(model.session, isNotNull);
      expect(store.session, isNotNull);
    });

    test('ends when the task is finished', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.beginTask('book', 'Book');
      await model.toggle();
      now = now.add(const Duration(minutes: 5));
      harness.finished.add('book');
      await model.load();
      expect(model.session, isNull);
      expect(store.session, isNull);
      expect(harness.logs.logs['log-1'], isNotEmpty);
    });

    test('ends when the task no longer exists', () async {
      final model = harness.model();
      addTearDown(model.dispose);
      await model.beginTask('book', 'Book');
      harness.titles.remove('book');
      await model.load();
      expect(model.session, isNull);
      expect(store.session, isNull);
    });
  });

  test('skipping a break starts the next focus interval', () async {
    final model = harness.model();
    addTearDown(model.dispose);
    await model.begin(harness.task('walk'));
    await model.skip();
    expect(model.session!.phase, FocusPhase.shortBreak);
    await model.skip();
    expect(model.session!.phase, FocusPhase.focus);
    expect(model.session!.isRunning, isTrue);
    expect(store.session!.isRunning, isTrue);
  });
}
