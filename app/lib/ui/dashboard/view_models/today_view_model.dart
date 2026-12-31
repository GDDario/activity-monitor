import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/domain/models/daily_overview.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/domain/use_cases/build_daily_overview.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/task_id.dart';

enum TodayFilter { all, solo, shared }

/// What a quick add did: it failed, or it saved a task that the current filter
/// shows or [hidden]s.
typedef QuickAddResult = ({TaskFailure? failure, bool hidden});

class TodayState {
  TodayState({
    required this.now,
    List<TaskAggregate> entries = const [],
    this.isLoading = true,
    this.failure,
    this.scope = const DailyTaskScope.all(),
    this.overview,
    Map<TaskId, int> streaks = const {},
  }) : entries = List.unmodifiable(entries),
       streaks = Map.unmodifiable(streaks);
  final DateTime now;
  final List<TaskAggregate> entries;
  final bool isLoading;
  final TaskFailure? failure;
  final DailyTaskScope scope;
  final DailyOverview? overview;
  final Map<TaskId, int> streaks;
  TodayFilter get filter => switch (scope.kind) {
    DailyScopeKind.solo => TodayFilter.solo,
    DailyScopeKind.shared => TodayFilter.shared,
    _ => TodayFilter.all,
  };
}

class TodayViewModel extends ChangeNotifier {
  TodayViewModel({
    required this.clock,
    required Future<TaskResult<List<TaskAggregate>>> Function(LocalDateRange)
    load,
    Stream<TaskChange>? changes,
    this._loadStreaks,
    this._add,
    this._checkSubtask,
    this._overview = const BuildDailyOverview(),
  }) : _loadRange = load {
    _state = TodayState(now: clock().toLocal());
    _subscription = changes?.listen((_) => unawaited(this.load()));
    _scheduleMinute();
  }

  final DateTime Function() clock;
  final Future<TaskResult<List<TaskAggregate>>> Function(LocalDateRange)
  _loadRange;
  final Future<TaskResult<Map<TaskId, int>>> Function(Set<TaskId>, LocalDate)?
  _loadStreaks;
  final Future<TaskResult<OccurrenceId>> Function(String, LocalDate)? _add;
  final Future<TaskResult<TaskSaveResult>> Function(
    TaskAggregate,
    SubtaskId,
    bool,
  )?
  _checkSubtask;
  final BuildDailyOverview _overview;
  StreamSubscription<TaskChange>? _subscription;
  Timer? _minuteTimer;
  late TodayState _state;
  TodayState get state => _state;
  LocalDate? _loadedDay, _loadingDay;
  int _sequence = 0;
  Future<void>? _latest;
  bool _disposed = false, _resumed = true;

  LocalDate get today {
    final local = clock().toLocal();
    return LocalDate(local.year, local.month, local.day);
  }

  List<TaskAggregate> get visible => _state.overview?.entries ?? const [];
  int get pendingCount => _state.overview?.progress.pending ?? 0;
  int get doneCount => _state.overview?.progress.completed ?? 0;

  /// The overview to show: while today reloads, that of the tasks it replaces,
  /// so that a list and its details stay in place.
  DailyOverview? get agenda {
    if (_state.overview != null) return _state.overview;
    if (!_state.isLoading || _loadedDay != today || _state.entries.isEmpty) {
      return null;
    }
    return _overview.execute(
      entries: _state.entries,
      now: clock().toLocal(),
      scope: _state.scope,
    );
  }

  OccurrenceId? _selected, _wanted;
  List<OccurrenceId> _order = const [];

  TaskAggregate? get selected =>
      agenda?.entries.where((a) => a.occurrence.id == _selected).firstOrNull;

  void select(OccurrenceId id) {
    if (_disposed) return;
    _selected = id;
    _wanted = null;
    notifyListeners();
  }

  /// Keeps the selection while it is shown, else takes the item that followed
  /// it, else the next activity, the first pending one or the first one.
  void _reselect(DailyOverview data) {
    final order = [
      for (final section in data.sections)
        for (final a in section.entries) a.occurrence.id,
    ];
    if (_wanted case final wanted?) {
      if (order.contains(wanted)) _selected = wanted;
      if (_state.entries.any((a) => a.occurrence.id == wanted)) _wanted = null;
    }
    if (!order.contains(_selected)) {
      _selected =
          _order
              .skipWhile((id) => id != _selected)
              .where(order.contains)
              .firstOrNull ??
          data.progress.next?.occurrence.id ??
          data.entries
              .where((a) => !a.occurrence.completed)
              .firstOrNull
              ?.occurrence
              .id ??
          order.firstOrNull;
    }
    _order = order;
  }

  /// What is typed in quick add and not yet saved. It is kept here because the
  /// field goes away in a compact window (REQ-DSK-007); no view shows it from
  /// here, so changing it notifies nobody.
  String quickAddDraft = '';

  bool _adding = false;

  /// Saves a task for today from [title]; `null` when there is nothing to do.
  Future<QuickAddResult?> quickAdd(String title) async {
    final add = _add;
    if (_disposed || _adding || add == null || title.trim().isEmpty) {
      return null;
    }
    _adding = true;
    notifyListeners();
    TaskResult<OccurrenceId> result;
    try {
      result = await add(title, today);
    } catch (_) {
      result = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
    if (_disposed) return null;
    _adding = false;
    // Also when the field that sent it is gone by now.
    if (result.failure == null && quickAddDraft == title) quickAddDraft = '';
    // A new task is personal, so only the shared filters leave it out.
    final hidden =
        _state.scope.kind == DailyScopeKind.shared ||
        _state.scope.kind == DailyScopeKind.companion;
    if (result.value case final id? when !hidden) {
      _wanted = id;
      // The reload may already have brought it.
      if (agenda case final data?) _reselect(data);
    }
    notifyListeners();
    return (failure: result.failure, hidden: result.isSuccess && hidden);
  }

  final Set<OccurrenceId> _checking = {};

  /// Whether a subtask is being saved and read back.
  bool isChecking(OccurrenceId id) => _checking.contains(id);

  Future<TaskFailure?> toggleSubtask(
    TaskAggregate aggregate,
    SubtaskId id,
    bool completed,
  ) async {
    final check = _checkSubtask;
    final occurrence = aggregate.occurrence.id;
    if (_disposed || check == null || !_checking.add(occurrence)) return null;
    notifyListeners();
    TaskResult<TaskSaveResult> result;
    try {
      result = await check(aggregate, id, completed);
    } catch (_) {
      result = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
    // Until it is read again, what is shown is the task before the change, and
    // another command on it would be refused as out of date.
    await load();
    if (_disposed) return null;
    _checking.remove(occurrence);
    notifyListeners();
    return result.failure;
  }

  void setFilter(TodayFilter filter) => setScope(switch (filter) {
    TodayFilter.all => const DailyTaskScope.all(),
    TodayFilter.solo => const DailyTaskScope.solo(),
    TodayFilter.shared => const DailyTaskScope.shared(),
  });

  void setScope(DailyTaskScope scope) {
    if (_disposed) return;
    _publish(scope: scope);
  }

  void _publish({DailyTaskScope? scope}) {
    final now = clock().toLocal();
    final requested = scope ?? _state.scope;
    final data =
        (!_state.isLoading || _state.overview != null) &&
            _state.failure == null &&
            _loadedDay == today
        ? _overview.execute(entries: _state.entries, now: now, scope: requested)
        : null;
    final shownData =
        data ??
        (_state.isLoading && _loadedDay == today && _state.entries.isNotEmpty
            ? _overview.execute(
                entries: _state.entries,
                now: now,
                scope: requested,
              )
            : null);
    if (shownData != null) _reselect(shownData);
    _state = TodayState(
      now: now,
      entries: _state.entries,
      isLoading: _state.isLoading,
      failure: _state.failure,
      scope: data?.scope ?? requested,
      overview: data,
      streaks: _state.streaks,
    );
    notifyListeners();
  }

  /// Completes when the latest load has finished, also if a newer one
  /// superseded this call.
  Future<void> load() {
    if (_disposed) return Future.value();
    return _latest = _load(++_sequence);
  }

  Future<void> _load(int sequence) async {
    final date = today;
    _loadingDay = date;
    _state = TodayState(
      now: clock().toLocal(),
      entries: _state.entries,
      scope: _state.scope,
      overview: _loadedDay == date ? _state.overview : null,
      streaks: _state.streaks,
    );
    notifyListeners();
    TaskResult<List<TaskAggregate>> result;
    try {
      result = await _loadRange(LocalDateRange(date, date));
    } catch (_) {
      result = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
    }
    if (_disposed) return;
    if (sequence != _sequence) return _latest;
    if (date != today) return load();
    final entries = result.value ?? <TaskAggregate>[];
    var failure = result.failure;
    var streaks = <TaskId, int>{};
    if (failure == null && _loadStreaks != null) {
      TaskResult<Map<TaskId, int>> history;
      try {
        history = await _loadStreaks(
          entries.map((a) => a.task.id).toSet(),
          date,
        );
      } catch (_) {
        history = TaskError(TaskFailure(TaskFailureCode.storageUnavailable));
      }
      if (_disposed) return;
      if (sequence != _sequence) return _latest;
      if (date != today) return load();
      streaks = history.value ?? {};
      failure = history.failure;
    }
    if (_loadedDay != date) {
      _selected = null;
      _order = const [];
    }
    _loadedDay = date;
    _loadingDay = null;
    _state = TodayState(
      now: clock().toLocal(),
      entries: failure == null ? entries : const [],
      isLoading: false,
      failure: failure,
      scope: _state.scope,
      streaks: streaks,
    );
    _publish();
  }

  void refreshForClock() {
    if (_disposed) return;
    if (_loadedDay != today && _loadingDay != today) {
      unawaited(load());
    } else {
      _publish();
    }
    _scheduleMinute();
  }

  void refreshForLocalDay() => refreshForClock();

  void setResumed(bool resumed) {
    if (_disposed) return;
    _resumed = resumed;
    if (resumed) {
      refreshForClock();
    } else {
      _minuteTimer?.cancel();
    }
  }

  void _scheduleMinute() {
    _minuteTimer?.cancel();
    if (_disposed || !_resumed) return;
    // Not up to a civil time: when daylight saving ends, the next local minute
    // names two instants. Zone offsets are whole minutes, so what has passed of
    // this one is the same in any zone.
    final now = clock();
    final passed = Duration(
      seconds: now.second,
      milliseconds: now.millisecond,
      microseconds: now.microsecond,
    );
    _minuteTimer = Timer(const Duration(minutes: 1) - passed, refreshForClock);
  }

  @override
  void dispose() {
    _disposed = true;
    _minuteTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
