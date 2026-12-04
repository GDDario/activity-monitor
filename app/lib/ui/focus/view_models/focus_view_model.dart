import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// The single owner of focus-session UI state.
class FocusViewModel extends ChangeNotifier {
  FocusViewModel({
    required this.store,
    required this.loadTask,
    required this.setSubtask,
    required this.clock,
  });

  final Future<FocusStore> Function() store;
  final Future<TaskResult<TaskAggregate>> Function(TaskId, OccurrenceId)
  loadTask;
  final Future<TaskFailure?> Function(TaskAggregate, SubtaskId, bool)
  setSubtask;
  final DateTime Function() clock;

  FocusSession? _session;
  TaskAggregate? _aggregate;
  String? _failure;
  Timer? _ticker;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  FocusSession? get session => _session;
  TaskAggregate? get aggregate => _aggregate;
  String? get failure => _failure;
  Duration get remaining => _session?.remainingAt(clock()) ?? Duration.zero;

  Future<void> load() => _run(_reload);

  /// Returns false, changing nothing, when another occurrence holds the
  /// session and [replace] was not confirmed.
  Future<bool> begin(TaskAggregate value, {bool replace = false}) async {
    var opened = false;
    await _run(() async {
      await _reload();
      if (_failure != null) return;
      final current = _session;
      if (current != null &&
          current.occurrenceId == value.occurrence.id.value) {
        opened = true;
        return;
      }
      if (current != null && !replace) return;
      final next = FocusSession(
        taskId: value.task.id.value,
        occurrenceId: value.occurrence.id.value,
      );
      await (await store()).save(next, clock());
      _session = next;
      _aggregate = value;
      opened = true;
    });
    return opened;
  }

  Future<void> toggle() =>
      _change((s) => s.isRunning ? s.pause(clock()) : s.start(clock()));
  Future<void> restart() => _change((s) => s.restart());
  Future<void> skip() => _change((s) => s.skip());
  Future<void> select(FocusPhase phase) => _change((s) => s.select(phase));

  Future<void> end() => _run(_clear);

  Future<void> toggleSubtask(SubtaskId id, bool completed) => _run(() async {
    final value = _aggregate;
    if (value == null) return;
    final failure = await setSubtask(value, id, completed);
    await _reload();
    if (failure != null) _failure = failure.code.name;
  });

  // Commands are serialized so a tick cannot overwrite a newer user action.
  Future<void> _run(Future<void> Function() work) =>
      _queue = _queue.then((_) async {
        if (_disposed) return;
        _failure = null;
        try {
          await work();
        } on FocusFailure catch (e) {
          _failure = e.code;
        } catch (_) {
          _failure = 'storageUnavailable';
        }
        if (_disposed) return;
        _schedule();
        notifyListeners();
      });

  Future<void> _change(FocusSession Function(FocusSession) change) =>
      _run(() async {
        final current = _session;
        if (current == null) return;
        final next = change(current.settle(clock()));
        await (await store()).save(next, clock());
        _session = next;
      });

  Future<void> _reload() async {
    final repository = await store();
    var saved = await repository.load();
    if (saved == null) {
      _session = null;
      _aggregate = null;
      return;
    }
    final result = await loadTask(
      TaskId(saved.taskId),
      OccurrenceId(saved.occurrenceId),
    );
    final code = result.failure?.code;
    if (code == TaskFailureCode.notFound ||
        code == TaskFailureCode.deleted ||
        result.value?.occurrence.completed == true) {
      await _clear();
      return;
    }
    final settled = saved.settle(clock());
    if (!identical(settled, saved)) {
      await repository.save(settled, clock());
      saved = settled;
    }
    _session = saved;
    _aggregate = result.value ?? _aggregate;
    if (code != null) _failure = code.name;
  }

  Future<void> _clear() async {
    await (await store()).clear();
    _session = null;
    _aggregate = null;
  }

  void _schedule() {
    if (_session?.isRunning != true) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (_session?.isRunning != true) return;
      if (remaining > Duration.zero) {
        notifyListeners();
      } else {
        // Stop ticking until the next interval is saved.
        _ticker?.cancel();
        _ticker = null;
        unawaited(_change((s) => s));
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
