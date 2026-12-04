import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

class FakeFocusStore implements FocusStore {
  FocusSession? session;
  String? failure;

  @override
  Future<FocusSession?> load() async => session;

  @override
  Future<void> save(FocusSession next, DateTime now) async {
    final code = failure;
    failure = null;
    if (code != null) throw FocusFailure(code);
    session = next;
  }

  @override
  Future<void> clear() async => session = null;
}

class FocusHarness {
  FocusHarness(this.store, this.clock);
  final FakeFocusStore store;
  final DateTime Function() clock;
  final Map<String, TaskAggregate> tasks = {};
  final List<(SubtaskId, bool)> checked = [];
  TaskFailureCode? loadFailure;

  void add(TaskAggregate value) => tasks[value.task.id.value] = value;
  TaskAggregate task(String id) => tasks[id]!;

  FocusViewModel model() => FocusViewModel(
    store: () async => store,
    clock: clock,
    loadTask: (taskId, occurrenceId) async {
      if (loadFailure case final code?) return TaskError(TaskFailure(code));
      final value = tasks[taskId.value]!;
      if (value.occurrence.isDeleted) {
        return TaskError(TaskFailure(TaskFailureCode.deleted));
      }
      return TaskSuccess(value);
    },
    setSubtask: (aggregate, id, completed) async {
      checked.add((id, completed));
      return null;
    },
  );
}
