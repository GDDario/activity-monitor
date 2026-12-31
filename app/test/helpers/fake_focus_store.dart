import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

import 'fake_focus_log_store.dart';

class FakeFocusStore implements FocusStore {
  FocusSession? session;
  String? failure;

  @override
  Future<FocusSession?> load() async => session;

  @override
  Future<void> save(
    FocusSession next,
    DateTime now, {
    FocusSession? expected,
    bool requireEmpty = false,
  }) async {
    final code = failure;
    failure = null;
    if (code != null) throw FocusFailure(code);
    if ((expected != null &&
            (session?.logId != expected.logId ||
                session?.revision != expected.revision)) ||
        (requireEmpty && session != null)) {
      throw const FocusFailure('staleRevision');
    }
    session = next;
  }

  @override
  Future<void> clear({FocusSession? expected}) async {
    if (expected != null &&
        (session?.logId != expected.logId ||
            session?.revision != expected.revision)) {
      throw const FocusFailure('staleRevision');
    }
    session = null;
  }
}

class FocusHarness {
  FocusHarness(this.store, this.clock);
  final FakeFocusStore store;
  final DateTime Function() clock;
  final logs = FakeFocusLogStore();
  final Map<String, TaskAggregate> tasks = {};
  final List<(SubtaskId, bool)> checked = [];
  TaskFailureCode? loadFailure;

  /// Task-only sessions: titles by task id, and the tasks that are finished.
  final Map<String, String> titles = {};
  final Set<String> finished = {};
  int _logIds = 0;

  String _newLogId() => 'log-${++_logIds}';

  void add(TaskAggregate value) => tasks[value.task.id.value] = value;
  TaskAggregate task(String id) => tasks[id]!;

  FocusViewModel model() => FocusViewModel(
    store: () async => store,
    clock: clock,
    newLogId: _newLogId,
    logs: () async => logs,
    loadTask: (taskId, occurrenceId) async {
      if (loadFailure case final code?) return TaskError(TaskFailure(code));
      final value = tasks[taskId.value]!;
      if (value.occurrence.isDeleted) {
        return TaskError(TaskFailure(TaskFailureCode.deleted));
      }
      return TaskSuccess(value);
    },
    loadTaskInfo: (taskId) async => titles[taskId] == null
        ? null
        : (title: titles[taskId]!, finished: finished.contains(taskId)),
    setSubtask: (aggregate, id, completed) async {
      checked.add((id, completed));
      return null;
    },
  );
}
