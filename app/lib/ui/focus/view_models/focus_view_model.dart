import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/focus_repository.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/record_focus_time.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// What focus needs to know of a task it is not linked to an occurrence of.
typedef FocusTaskInfo = ({String title, bool finished});

/// The title and finished state of task [taskId], or null when it no longer
/// exists.
Future<FocusTaskInfo?> loadFocusTaskInfo(
  TrackingRepository repository,
  String taskId,
) async {
  try {
    final detail = await repository.loadDetail(taskId);
    return (title: detail.title, finished: detail.setup.finished);
  } on TrackingFailure catch (e) {
    if (e.code == 'notFound') return null;
    rethrow;
  }
}

/// The single owner of focus-session UI state.
class FocusViewModel extends ChangeNotifier {
  FocusViewModel({
    required this.store,
    required this.newLogId,
    required this.logs,
    required this.loadTask,
    required this.loadTaskInfo,
    required this.setSubtask,
    required this.clock,
  });

  final Future<FocusStore> Function() store;
  final String Function() newLogId;
  final Future<FocusLogStore> Function() logs;
  final Future<TaskResult<TaskAggregate>> Function(TaskId, OccurrenceId)
  loadTask;
  final Future<FocusTaskInfo?> Function(String) loadTaskInfo;
  final Future<TaskFailure?> Function(TaskAggregate, SubtaskId, bool)
  setSubtask;
  final DateTime Function() clock;

  FocusSession? _session;
  TaskAggregate? _aggregate;
  String? _title;
  String? _failure;
  Timer? _ticker;

  /// The focus log id known to exist, so that its disappearance is a deletion.
  String? _knownLogId;

  /// A stop whose recording failed; finished before anything else happens.
  FocusRecording? _pending;

  bool _countsTowardGoals = true;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  FocusSession? get session => _session;

  /// The occurrence the session is linked to, or null for a task-only session.
  TaskAggregate? get aggregate => _aggregate;

  /// The title of the session's task.
  String? get title => _title;
  String? get failure => _failure;

  /// Whether focus time on this task is recorded, which needs a Duration field
  /// in its type (REQ-GOL-014).
  bool get countsTowardGoals => _countsTowardGoals;
  Duration get remaining => _session?.remainingAt(clock()) ?? Duration.zero;

  Future<void> load() => _run(_reload);

  /// Starts a session linked to the occurrence of [value]. Returns false,
  /// changing nothing, when another session holds the focus and [replace] was
  /// not confirmed.
  Future<bool> begin(TaskAggregate value, {bool replace = false}) => _begin(
    taskId: value.task.id.value,
    occurrenceId: value.occurrence.id.value,
    title: value.task.title.value,
    aggregate: value,
    replace: replace,
  );

  /// Starts a session linked to the task only (REQ-GOL-049); see [begin].
  Future<bool> beginTask(String taskId, String title, {bool replace = false}) =>
      _begin(
        taskId: taskId,
        occurrenceId: null,
        title: title,
        replace: replace,
      );

  Future<bool> _begin({
    required String taskId,
    required String? occurrenceId,
    required String title,
    TaskAggregate? aggregate,
    required bool replace,
  }) async {
    var opened = false;
    await _run(() async {
      await _reload();
      if (_failure != null) return;
      final current = _session;
      if (current != null &&
          current.taskId == taskId &&
          current.occurrenceId == occurrenceId) {
        opened = true;
        return;
      }
      if (current != null && !replace) return;
      if (current != null) await _finish(current);
      final next = FocusSession(
        taskId: taskId,
        occurrenceId: occurrenceId,
        logId: newLogId(),
      );
      await (await store()).save(next, clock());
      _session = next;
      _aggregate = aggregate;
      _title = title;
      _knownLogId = null;
      await _refreshCounts();
      opened = true;
    });
    return opened;
  }

  Future<void> toggle() => _change(
    (s) => s.isRunning
        ? s.pause(clock())
        : (session: s.start(clock()), stopped: null),
  );
  Future<void> restart() => _change((s) => s.restart(clock()));
  Future<void> skip() => _change((s) => s.skip(clock()));
  Future<void> select(FocusPhase phase) =>
      _change((s) => s.select(phase, clock()));

  /// Records the focus time run so far, as the screen is left. A running
  /// interval keeps running.
  Future<void> leave() =>
      _change((s) => s.checkpoint(clock()), onlySavesTime: true);

  Future<void> end() => _run(() async {
    final current = _session;
    if (current == null) return;
    await _finish(current);
    await _clear();
  });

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
          await _endRemoved();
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

  Future<void> _change(
    FocusStop Function(FocusSession) change, {
    bool onlySavesTime = false,
  }) => _run(() async {
    // A command interrupted by a failure is completed first; it is what the
    // user was asking for. After a write that only saved time, the new command
    // still applies.
    if (_pending case final pending?) {
      await _settle();
      if (!pending.onlySavesTime) return;
    }
    final current = _session;
    if (current == null) return;
    final settled = current.complete(clock());
    final next = change(settled.session);
    await _commit(
      (session: next.session, stopped: settled.stopped ?? next.stopped),
      current.logId,
      // Not when the interval also moved on.
      onlySavesTime: onlySavesTime && identical(settled.session, current),
    );
  });

  /// Records the time of [stop] and saves its session, keeping the stop until
  /// that has succeeded so that it can be repeated unchanged.
  Future<void> _commit(
    FocusStop stop,
    String logId, {
    bool onlySavesTime = false,
  }) async {
    final recording = FocusRecording(
      stop,
      logExisted: _knownLogId == logId,
      onlySavesTime: onlySavesTime,
    );
    _pending = recording;
    await _settle();
  }

  Future<void> _settle() async {
    final recording = _pending;
    if (recording == null) return;
    final FocusSession saved;
    try {
      saved = await RecordFocusTime(
        sessions: await store(),
        logs: await logs(),
        newLogId: newLogId,
        clock: clock,
      ).execute(recording);
    } on TrackingFailure catch (e) {
      if (e.code != 'notFound') rethrow;
      // The task is gone: its time cannot be kept and retrying cannot help.
      await _clear();
      return;
    }
    _pending = null;
    if (recording.written) _knownLogId = saved.logId;
    _session = saved;
  }

  /// Records the focus time [session] is running, if any, before the session
  /// is replaced or removed.
  Future<void> _finish(FocusSession session) async {
    var current = session;
    if (_pending != null) {
      // Time may have run since the interrupted write.
      await _settle();
      final saved = _session;
      if (saved == null) return;
      current = saved;
    }
    await _commit(_stopAll(current), current.logId);
  }

  FocusStop _stopAll(FocusSession session) {
    final settled = session.complete(clock());
    final ended = settled.session.end(clock());
    return (session: ended.session, stopped: settled.stopped ?? ended.stopped);
  }

  Future<void> _refreshCounts() async {
    final id = _session?.taskId;
    if (id == null) return;
    try {
      _countsTowardGoals = await (await logs()).recordsFocusTime(id);
    } on TrackingFailure {
      // The advice is kept as it was; recording reports its own failures.
    }
  }

  /// Makes sure the session's log is known to exist after the user edited it
  /// elsewhere, so that its later deletion is noticed.
  Future<void> refreshLog() => _run(() async {
    final current = _session;
    if (current == null) return;
    _knownLogId = await (await logs()).logExists(current.taskId, current.logId)
        ? current.logId
        : null;
  });

  Future<void> _reload() async {
    final repository = await store();
    await _settle();
    final saved = await repository.load();
    if (saved == null) {
      _resetSession();
      return;
    }
    final occurrenceId = saved.occurrenceId;
    TaskResult<TaskAggregate>? result;
    TaskFailureCode? code;
    if (occurrenceId == null) {
      // A task-only session lives until its task is finished (REQ-GOL-049).
      final info = await loadTaskInfo(saved.taskId);
      if (info == null || info.finished) {
        if (info != null) await _finish(saved);
        await _clear();
        return;
      }
      _title = info.title;
      _aggregate = null;
    } else {
      result = await loadTask(TaskId(saved.taskId), OccurrenceId(occurrenceId));
      code = result.failure?.code;
      if (code == TaskFailureCode.notFound) {
        final current = await repository.load();
        if (current?.logId == saved.logId) {
          await _clear();
        } else {
          _resetSession();
        }
        return;
      }
      if (code == TaskFailureCode.deleted) {
        await _finish(saved);
        await _clear();
        return;
      }
      if (result.value?.occurrence.completed == true) {
        await _finish(saved);
        await _clear();
        return;
      }
    }
    // Only a session first read from storage was left running unrecorded.
    final opening = _session == null;
    // Shown before recording, so that a failed write does not hide it.
    _session = saved;
    if (result != null) {
      _aggregate = result.value ?? _aggregate;
      _title = _aggregate?.task.title.value ?? _title;
    }
    await _refreshCounts();
    final settled = saved.complete(clock());
    if (!identical(settled.session, saved)) {
      await _commit(settled, saved.logId);
    } else if (opening) {
      final checkpoint = saved.checkpoint(clock());
      if (checkpoint.stopped != null) {
        await _commit(checkpoint, saved.logId, onlySavesTime: true);
      }
    }
    if (code != null && _session != null) _failure = code.name;
  }

  // Physical removal already recorded the time in the deletion transaction.
  Future<void> _endRemoved() async {
    final held = _session;
    if (held == null) return;
    final stored = await (await store()).load();
    if (stored?.taskId != held.taskId ||
        stored?.occurrenceId != held.occurrenceId) {
      _resetSession();
    }
  }

  Future<void> _clear() async {
    await (await store()).clear();
    _resetSession();
  }

  void _resetSession() {
    _session = null;
    _aggregate = null;
    _title = null;
    _knownLogId = null;
    _pending = null;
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
        unawaited(_change((s) => (session: s, stopped: null)));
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
