import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_result.dart';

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
    store.failure = 'timerRunning';
    await model.toggle();
    expect(model.failure, 'timerRunning');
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
}
