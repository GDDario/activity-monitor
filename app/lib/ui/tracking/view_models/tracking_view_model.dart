import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';

class TrackingViewModel extends ChangeNotifier {
  TrackingViewModel(
    this.repository, {
    required this.newId,
    required this.clock,
  });
  final TrackingRepository repository;
  final String Function() newId;
  final DateTime Function() clock;
  TrackingDetail? detail;

  /// The occurrence the task was opened from, read again with [detail].
  TaskAggregate? occurrence;
  Future<TaskAggregate?> Function(TaskAggregate)? readOccurrence;
  List<TaskType> types = [];
  List<FinishedTask> finished = [];
  bool busy = false, _disposed = false;

  /// Whether [detail] is known to be out of date, and what delays reading it.
  bool _stale = false, _refreshing = false, _held = false;
  bool _refreshFailed = false;
  int _runs = 0;
  String? failure;
  List<TrackingMetric> get metrics =>
      detail == null ? [] : trackingMetrics(detail!.setup, detail!.logs);
  double? summaryFor(TrackingMetric metric, MetricSummary summary) =>
      metric.summarize(summary);
  TrackingProgress? get progress {
    final n = clock().toLocal();
    return detail == null
        ? null
        : trackingProgress(
            detail!.setup,
            detail!.logs,
            LocalDate(n.year, n.month, n.day),
          );
  }

  Future<bool> run(Future<void> Function() work) async {
    if (busy || _disposed) return false;
    busy = true;
    failure = null;
    _refreshFailed = false;
    _runs++;
    notifyListeners();
    String? failed;
    try {
      await work();
    } on TrackingFailure catch (e) {
      failed = e.code;
    } catch (_) {
      failed = 'storageUnavailable';
    }
    if (_disposed) return failed == null;
    failure = failed;
    busy = false;
    notifyListeners();
    unawaited(_refreshStale());
    return failed == null;
  }

  /// Reads [detail] again after something else changed it, keeping what is
  /// shown meanwhile. It waits for a command and for [holding], and a change
  /// made while reading is answered by one more read.
  Future<void> refresh() {
    _stale = true;
    return _refreshStale();
  }

  Future<void> _refreshStale() async {
    if (_refreshing) return;
    _refreshing = true;
    while (_stale && !busy && !_held && !_disposed) {
      final shown = detail;
      if (shown == null) break;
      _stale = false;
      final runs = _runs;
      TrackingDetail? read;
      TaskAggregate? opened;
      String? failed;
      try {
        read = await repository.loadDetail(shown.id);
        if (occurrence case final occurrence?) {
          opened = await readOccurrence?.call(occurrence);
        }
      } on TrackingFailure catch (e) {
        failed = e.code;
      } catch (_) {
        failed = 'storageUnavailable';
      }
      if (_disposed) return;
      if (_held || runs != _runs) {
        // What was read may be older than what is shown by now.
        _stale = true;
        continue;
      }
      if (failed == null) {
        detail = read;
        occurrence = opened ?? occurrence;
        // Never hides why a command failed.
        if (_refreshFailed) failure = null;
      } else {
        failure ??= failed;
      }
      _refreshFailed = failed != null && failure == failed;
      notifyListeners();
    }
    _refreshing = false;
  }

  /// Keeps [detail] as it is while [edit] runs: an editor saves over what it
  /// was opened from, or says that it changed.
  Future<void> holding(Future<void> Function() edit) async {
    _held = true;
    try {
      await edit();
    } finally {
      _held = false;
    }
  }

  Future<void> loadTypes() async {
    await run(() async {
      types = await repository.loadTypes();
    });
  }

  Future<void> load(String id) async {
    await run(() async {
      _stale = false;
      detail = await repository.loadDetail(id);
    });
  }

  Future<void> loadFinished() async {
    await run(() async {
      finished = await repository.loadFinished();
    });
  }

  Future<void> visibility(TaskType t) async {
    await run(() async {
      await repository.setVisibility(t.id, !t.hidden, t.revision);
      types = await repository.loadTypes();
    });
  }

  Future<void> dismiss(TaskType t) async {
    await run(() async {
      await repository.dismissNotice(t.id, t.revision);
      types = await repository.loadTypes();
    });
  }

  Future<void> saveType(TaskType type, int? expected) async {
    await repository.saveType(type, expected: expected);
  }

  Future<void> saveLog(ActivityLog log, {int? expected}) async {
    await repository.saveLog(
      log,
      taskRevision: detail!.revision,
      expected: expected,
      now: clock(),
    );
  }

  Future<void> deleteLog(ActivityLog log) async {
    await run(() async {
      await repository.deleteLog(log, detail!.revision);
      detail = await repository.loadDetail(log.taskId);
    });
  }

  /// Finishes or reopens the task, which may already be so by now.
  Future<void> lifecycle({required bool finish}) async {
    await run(() async {
      final d = detail!, n = clock().toLocal();
      if (d.setup.finished == finish) return;
      await repository.lifecycle(
        d.id,
        d.revision,
        finish,
        LocalDate(n.year, n.month, n.day).toString(),
      );
      detail = await repository.loadDetail(d.id);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class TypeEditorModel extends ChangeNotifier {
  TypeEditorModel({required this.newId, this.original})
    : id = original?.id ?? newId(),
      name = original?.name ?? '',
      group = original?.group ?? '',
      icon = original?.icon ?? 'task',
      fields = [...?original?.fields];
  final String Function() newId;
  TaskType? original;
  final String id;
  String name, group, icon;
  List<TrackingField> fields;
  bool busy = false, dirty = false, _disposed = false;
  String? failure;
  void change({String? name, String? group, String? icon}) {
    if (busy) return;
    this.name = name ?? this.name;
    this.group = group ?? this.group;
    this.icon = icon ?? this.icon;
    dirty = true;
    failure = null;
    notifyListeners();
  }

  /// Keeps the draft when only the saved visibility of its type changed.
  void rebase(TaskType latest) => original = latest;

  void setField(TrackingField field, int? index) {
    // The field dialog can outlive the draft it was opened from.
    if (busy || _disposed) return;
    if (index == null) {
      fields = [...fields, field];
    } else {
      fields = [...fields]..[index] = field;
    }
    dirty = true;
    notifyListeners();
  }

  void remove(int index) {
    if (busy) return;
    fields = [...fields]..removeAt(index);
    dirty = true;
    notifyListeners();
  }

  void move(int from, int to) {
    if (busy || to < 0 || to >= fields.length) return;
    final next = [...fields], field = fields[from];
    next.removeAt(from);
    next.insert(to, field);
    fields = next;
    dirty = true;
    notifyListeners();
  }

  Future<bool> save(Future<void> Function(TaskType, int?) save) async {
    if (busy) return false;
    busy = true;
    failure = null;
    notifyListeners();
    try {
      final type = TaskType(
        id: id,
        name: name,
        icon: icon,
        group: group,
        fields: fields,
        revision: original?.revision ?? 0,
      );
      await save(type, original?.revision);
      if (_disposed) return true;
      busy = false;
      dirty = false;
      notifyListeners();
      return true;
    } on ArgumentError {
      failure = 'validation';
    } on TrackingFailure catch (e) {
      failure = e.code;
    } catch (_) {
      failure = 'storageUnavailable';
    }
    if (_disposed) return false;
    busy = false;
    notifyListeners();
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
