import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/daily_overview.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';

import '../helpers/home_fixture.dart';

void main() {
  var now = DateTime(2026, 11, 17, 10);
  var entries = <TaskAggregate>[];
  setUp(() {
    now = DateTime(2026, 11, 17, 10);
    entries = [
      homeTask('early', minute: 480),
      homeTask('later', minute: 900),
      homeTask('loose'),
    ];
  });

  Future<TodayViewModel> model({
    Future<TaskResult<OccurrenceId>> Function(String, Object)? add,
  }) async {
    final model = TodayViewModel(
      clock: () => now,
      load: (_) async => TaskSuccess(entries),
      add: add,
    );
    addTearDown(model.dispose);
    await model.load();
    return model;
  }

  String? selected(TodayViewModel model) => model.selected?.task.id.value;

  test('starts with the next activity', () async {
    expect(selected(await model()), 'later');
  });

  test('without a next activity starts with the first pending one', () async {
    entries = [homeTask('done', completed: true), homeTask('pending')];

    expect(selected(await model()), 'pending');
  });

  test('with nothing pending starts with the first one', () async {
    entries = [homeTask('done', completed: true)];

    expect(selected(await model()), 'done');
  });

  test('has no selection without tasks', () async {
    entries = [];

    expect(selected(await model()), isNull);
  });

  test('keeps the selection across reloads', () async {
    final today = await model();
    today.select(OccurrenceId('occ-loose'));

    final reload = today.load();
    expect(selected(today), 'loose', reason: 'while reloading');
    await reload;

    expect(selected(today), 'loose');
  });

  test('selects the following item when the selected one goes', () async {
    final today = await model();
    today.select(OccurrenceId('occ-early'));
    entries = entries.sublist(1);

    await today.load();

    expect(selected(today), 'later');
  });

  test('selects the following item when a filter hides it', () async {
    entries = [
      homeTask('a', minute: 480),
      homeTask(
        'b',
        minute: 540,
        participants: [const TaskParticipant('p', 'Ana')],
      ),
      homeTask('c', minute: 600),
    ];
    final today = await model();
    today.select(OccurrenceId('occ-b'));

    today.setScope(const DailyTaskScope.solo());

    expect(selected(today), 'c');
  });

  test('selects from the new day after midnight', () async {
    final today = await model();
    today.select(OccurrenceId('occ-loose'));
    now = DateTime(2026, 11, 18, 8);
    entries = [homeTask('tomorrow', date: homeDay.addDays(1))];

    await today.load();

    expect(selected(today), 'tomorrow');
  });

  test('quick add selects the new occurrence once it is loaded', () async {
    final today = await model(
      add: (title, _) async => TaskSuccess(OccurrenceId('occ-$title')),
    );

    final result = await today.quickAdd('new');
    expect(selected(today), 'later');
    entries = [...entries, homeTask('new')];
    await today.load();

    expect(result!.failure, isNull);
    expect(result.hidden, isFalse);
    expect(selected(today), 'new');
  });

  test('quick add under a shared filter keeps filter and selection', () async {
    entries = [
      homeTask('shared', participants: [const TaskParticipant('p', 'Ana')]),
    ];
    final today = await model(
      add: (title, _) async => TaskSuccess(OccurrenceId('occ-$title')),
    );
    today.setScope(const DailyTaskScope.shared());

    final result = await today.quickAdd('new');
    entries = [...entries, homeTask('new')];
    await today.load();

    expect(result!.hidden, isTrue);
    expect(today.state.scope, const DailyTaskScope.shared());
    expect(selected(today), 'shared');
  });

  test('quick add ignores blank titles and a second submission', () async {
    final saving = Completer<TaskResult<OccurrenceId>>();
    var calls = 0;
    final today = await model(
      add: (_, _) {
        calls++;
        return saving.future;
      },
    );

    expect(await today.quickAdd('  '), isNull);
    final first = today.quickAdd('one');
    expect(await today.quickAdd('one'), isNull);
    saving.complete(TaskSuccess(OccurrenceId('occ-one')));
    await first;

    expect(calls, 1);
  });

  test('quick add turns a thrown error into a storage failure', () async {
    final today = await model(add: (_, _) async => throw StateError('disk'));

    final result = await today.quickAdd('one');

    expect(result!.failure!.code, TaskFailureCode.storageUnavailable);
    // The next one is not taken for a second submission.
    expect(await today.quickAdd('one'), isNotNull);
  });
}
