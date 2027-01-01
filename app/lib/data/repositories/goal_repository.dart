import 'dart:async';
import 'dart:developer' as developer;

import 'package:app/domain/models/task.dart';
import 'package:app/domain/use_cases/save_task.dart';
import 'package:app/data/repositories/local_task_repository.dart'
    show encodeTaskSave;

import 'package:app/data/services/goal_database.dart';
import 'package:app/domain/models/goal.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';

/// `validation` (with a code per field), `conflict`, `notFound`, or
/// `storageUnavailable`.
class GoalFailure implements Exception {
  const GoalFailure(this.code, [this.fields = const {}, this.cause]);
  final String code;
  final Map<String, String> fields;

  /// The technical cause, for diagnosis only: SQLite result codes or an error
  /// type, never paths, SQL, or activity content.
  final String? cause;

  @override
  String toString() => 'GoalFailure(${[code, ?cause].join(', ')})';
}

/// Stored goals. Every change names the revision it is based on, or is based
/// on one read just before, so newer changes are never overwritten.
class GoalRepository {
  GoalRepository(
    this.database, {
    required this.newId,
    required this.clock,
    this.onTasksCreated,
  });
  final void Function(TaskChange)? onTasksCreated;

  final GoalDatabase database;
  final String Function() newId;
  final DateTime Function() clock;
  final _changes = StreamController<GoalId>.broadcast();

  /// The goal of each change stored through this repository. Links removed by
  /// deleting a task are not announced here.
  Stream<GoalId> get changes => _changes.stream;

  Future<void> dispose() => _changes.close();

  /// Goals oldest first.
  Future<List<Goal>> loadGoals({bool includeArchived = false}) =>
      _load({'includeArchived': includeArchived});

  /// The goals linked to [taskId], oldest first.
  Future<List<Goal>> loadGoalsForTask(
    TaskId taskId, {
    bool includeArchived = false,
  }) => _load({'taskId': taskId.value, 'includeArchived': includeArchived});

  /// The goal [id], archived or not.
  Future<Goal> loadGoal(GoalId id) async {
    final goals = await _load({'id': id.value, 'includeArchived': true});
    if (goals.isEmpty) throw const GoalFailure('notFound');
    return goals.single;
  }

  /// Creates [goal] when [expected] is null; otherwise replaces the stored
  /// revision [expected]. The state only changes through [setState].
  Future<void> saveGoal(
    Goal goal, {
    int? expected,
    List<TaskDraft> newTasks = const [],
  }) async {
    if (goal.tasks.isEmpty && goal.sourceTypeId == null) {
      throw const GoalFailure('validation', {'tasks': 'required'});
    }
    var state = GoalState.active;
    if (expected != null) {
      final stored = await _loadRevision(goal.id, expected);
      _requireEditable(stored);
      state = stored.state;
    }
    if (goal.state != state) {
      throw const GoalFailure('validation', {'state': 'notAllowed'});
    }
    final prepared = <PreparedTaskSave>[];
    for (final draft in newTasks) {
      if (expected != null ||
          !draft.isNew ||
          !goal.tasks.any((link) => link.taskId == draft.taskId) ||
          validateTaskDraft(draft).isNotEmpty) {
        throw const GoalFailure('validation', {'tasks': 'invalid'});
      }
      prepared.add(SaveTask.prepareNew(draft, now: clock(), newId: newId));
    }
    await _write(goal, expected, newTasks: prepared);
    if (prepared.isNotEmpty) {
      onTasksCreated?.call(
        TaskChange(
          taskIds: {for (final p in prepared) p.aggregate.task.id},
          dates: {
            for (final p in prepared) p.aggregate.occurrence.effectiveDate,
          },
          sharedMetadataChanged: true,
        ),
      );
    }
  }

  /// Pausing opens a pause from [today]. Becoming active closes the open pause
  /// on the day before [today]. Archiving stores [today] as the end of the
  /// history and keeps an open pause. Leaving the archive covers the archived
  /// days, up to the day before [today], with a break, unless an open pause
  /// already does (REQ-GOL-025).
  Future<void> setState(
    GoalId id,
    GoalState state,
    LocalDate today,
    int expected,
  ) async {
    final goal = await _loadRevision(id, expected);
    final yesterday = today.addDays(-1);
    final archivedOn = goal.archivedOn;
    var breaks = goal.breaks;
    if (goal.state == GoalState.archived &&
        state != GoalState.archived &&
        archivedOn != null &&
        archivedOn.compareTo(yesterday) <= 0 &&
        !breaks.any(_isOpenPause)) {
      breaks = [
        ...breaks,
        GoalBreak(
          id: newId(),
          kind: GoalBreakKind.manual,
          from: archivedOn,
          until: yesterday,
        ),
      ];
    }
    breaks = switch (state) {
      GoalState.active => _closePause(breaks, yesterday),
      GoalState.paused => _openPause(breaks, today),
      GoalState.archived => breaks,
    };
    await _write(
      goal.copyWith(
        state: state,
        breaks: breaks,
        archivedOn:
            goal.state != GoalState.archived && state == GoalState.archived
            ? today
            : null,
        clearArchivedOn: state != GoalState.archived,
      ),
      expected,
    );
  }

  /// Removes the goal with its links, targets, and breaks. Recorded activity
  /// is untouched.
  Future<void> deleteGoal(GoalId id, int expected) async {
    await _request({
      'operation': 'delete',
      'id': id.value,
      'expected': expected,
    });
    _announce(id);
  }

  Future<void> link(GoalId goalId, TaskId taskId, {String? metricId}) async {
    final goal = await loadGoal(goalId);
    _requireEditable(goal);
    await _write(
      _valid(
        () => goal.copyWith(
          tasks: [
            ...goal.tasks,
            GoalTaskLink(taskId, metricId: metricId),
          ],
        ),
      ),
      goal.revision,
    );
  }

  /// Removing the last task is allowed; the goal is kept.
  Future<void> unlink(GoalId goalId, TaskId taskId) async {
    final goal = await loadGoal(goalId);
    _requireEditable(goal);
    final remaining = [
      for (final t in goal.tasks)
        if (t.taskId != taskId) t,
    ];
    if (remaining.length == goal.tasks.length) {
      throw const GoalFailure('notFound');
    }
    await _write(goal.copyWith(tasks: remaining), goal.revision);
  }

  List<GoalBreak> _openPause(List<GoalBreak> breaks, LocalDate from) =>
      breaks.any(_isOpenPause)
      ? breaks
      : [
          ...breaks,
          GoalBreak(id: newId(), kind: GoalBreakKind.pause, from: from),
        ];

  /// A pause that would end before it starts covered no day and is removed.
  List<GoalBreak> _closePause(List<GoalBreak> breaks, LocalDate until) => [
    for (final b in breaks)
      if (!_isOpenPause(b))
        b
      else if (until.compareTo(b.from) >= 0)
        GoalBreak(id: b.id, kind: b.kind, from: b.from, until: until),
  ];

  static bool _isOpenPause(GoalBreak b) =>
      b.kind == GoalBreakKind.pause && b.until == null;

  Future<Goal> _loadRevision(GoalId id, int expected) async {
    final goal = await loadGoal(id);
    if (goal.revision != expected) throw const GoalFailure('conflict');
    return goal;
  }

  /// Archived goals are read-only (REQ-GOL-025).
  void _requireEditable(Goal goal) {
    if (goal.state == GoalState.archived) {
      throw const GoalFailure('validation', {'state': 'archived'});
    }
  }

  Goal _valid(Goal Function() build) {
    try {
      return build();
    } on GoalValidationException catch (e) {
      throw GoalFailure('validation', e.fields);
    }
  }

  Future<void> _write(
    Goal goal,
    int? expected, {
    List<PreparedTaskSave> newTasks = const [],
  }) async {
    await _request({
      'operation': 'save',
      'goal': _encode(goal),
      if (newTasks.isNotEmpty)
        'newTasks': newTasks.map(encodeTaskSave).toList(),
      'expected': expected,
      'createdAt': clock().toUtc().toIso8601String(),
    });
    _announce(goal.id);
  }

  void _announce(GoalId id) {
    if (!_changes.isClosed) _changes.add(id);
  }

  Future<Map<String, Object?>> _request(Map<String, Object?> data) async {
    final result = await database.request(data);
    if (result['failure'] case final String code) {
      final failure = GoalFailure(
        code,
        Map<String, String>.from(result['fields'] as Map? ?? const {}),
        result['cause'] as String?,
      );
      if (code == 'storageUnavailable') _log(data['operation'], failure);
      throw failure;
    }
    return result;
  }

  Future<List<Goal>> _load(Map<String, Object?> filter) async {
    final result = await _request({'operation': 'load', ...filter});
    try {
      return [for (final row in result['goals'] as List) _decode(row as Map)];
    } catch (e) {
      // Stored rows that no longer form a valid goal cannot be presented.
      final failure = GoalFailure(
        'storageUnavailable',
        const {},
        '${e.runtimeType}',
      );
      _log('load', failure);
      throw failure;
    }
  }

  void _log(Object? operation, GoalFailure failure) => developer.log(
    'Goal database operation unavailable',
    name: 'goal_repository',
    error: '$operation:${failure.cause}',
  );
}

Map<String, Object?> _encode(Goal goal) => {
  'id': goal.id.value,
  'title': goal.title.value,
  'description': goal.description,
  'measure': goal.measure.kind.name,
  'unit': goal.measure.unit,
  'direction': goal.measure.direction.name,
  'reading': goal.measure.reading?.name,
  'source_type_id': goal.sourceTypeId,
  'source_field_id': goal.sourceFieldId,
  'cadence': goal.cadence.name,
  'start_date': goal.startDate.toString(),
  'end_date': goal.endDate?.toString(),
  'state': goal.state.name,
  'archived_on': goal.archivedOn?.toString(),
  'tasks': [
    for (final t in goal.tasks)
      {'task_id': t.taskId.value, 'metric_id': t.metricId},
  ],
  'targets': [
    for (final t in goal.targets)
      {'effective_from': t.effectiveFrom.toString(), 'target': t.target},
  ],
  'breaks': [
    for (final b in goal.breaks)
      {
        'id': b.id,
        'kind': _breakKinds[b.kind],
        'from_date': b.from.toString(),
        'until_date': b.until?.toString(),
      },
  ],
};

const _breakKinds = {
  GoalBreakKind.manual: 'break',
  GoalBreakKind.pause: 'pause',
};

Goal _decode(Map<Object?, Object?> row) {
  LocalDate? date(Object? value) =>
      value == null ? null : LocalDate.parse(value as String);
  return Goal(
    id: GoalId(row['id'] as String),
    title: row['title'] as String,
    description: row['description'] as String?,
    measure: GoalMeasure(
      GoalMeasureKind.values.byName(row['measure'] as String),
      unit: row['unit'] as String?,
      direction: GoalDirection.values.byName(row['direction'] as String),
      reading: row['reading'] == null
          ? null
          : GoalReading.values.byName(row['reading'] as String),
    ),
    cadence: GoalCadence.values.byName(row['cadence'] as String),
    startDate: date(row['start_date'])!,
    endDate: date(row['end_date']),
    state: GoalState.values.byName(row['state'] as String),
    archivedOn: date(row['archived_on']),
    revision: row['revision'] as int,
    sourceTypeId: row['source_type_id'] as String?,
    sourceFieldId: row['source_field_id'] as String?,
    tasks: [
      for (final t in (row['tasks'] as List).cast<Map>())
        GoalTaskLink(
          TaskId(t['task_id'] as String),
          metricId: t['metric_id'] as String?,
        ),
    ],
    targets: [
      for (final t in (row['targets'] as List).cast<Map>())
        GoalTarget(date(t['effective_from'])!, t['target'] as double),
    ],
    breaks: [
      for (final b in (row['breaks'] as List).cast<Map>())
        GoalBreak(
          id: b['id'] as String,
          kind: _breakKinds.entries.firstWhere((e) => e.value == b['kind']).key,
          from: date(b['from_date'])!,
          until: date(b['until_date']),
        ),
    ],
  );
}
