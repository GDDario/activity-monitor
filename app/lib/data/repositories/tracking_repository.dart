import 'dart:async';

import 'package:app/data/services/database/focus_session_row.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/domain/value_objects/time_segment.dart';

export 'package:app/domain/models/task_tracking.dart' show TrackedTask;

class TrackingFailure implements Exception {
  const TrackingFailure(this.code, [this.fields = const {}]);
  final String code;
  final Map<String, String> fields;
}

class TrackingDetail {
  const TrackingDetail({
    required this.id,
    required this.title,
    required this.revision,
    required this.setup,
    required this.logs,
  });
  final String id, title;
  final int revision;
  final TrackingSetup setup;
  final List<ActivityLog> logs;
}

/// A finished task, with when its latest log was recorded, if it has any.
typedef FinishedTask = ({
  String id,
  String title,
  TaskType type,
  DateTime? lastActivity,
});

/// What recording focus time needs from tracking storage (REQ-GOL-011).
abstract interface class FocusLogStore {
  /// See [TrackingRepository.appendFocusSegment].
  Future<void> appendFocusSegment({
    required String taskId,
    required String logId,
    required TimeSegment segment,
    FocusSession? session,
    FocusSession? expected,
  });

  /// Whether log [logId] of task [taskId] is stored.
  Future<bool> logExists(String taskId, String logId);

  /// Whether the type of task [taskId] has a Duration field to hold focus time,
  /// so that its focus time counts toward goals (REQ-GOL-014).
  Future<bool> recordsFocusTime(String taskId);
}

const _reads = {'types', 'detail', 'finished', 'logs', 'setups', 'tasks'};

class TrackingRepository implements FocusLogStore {
  TrackingRepository(this.database, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _changes = StreamController<String>.broadcast();
  Stream<String> get changes => _changes.stream;
  Future<void> dispose() => _changes.close();
  final TrackingDatabase database;
  Future<Map<String, Object?>> _request(
    String op, [
    Map<String, Object?> data = const {},
  ]) async {
    final result = await database.request({'operation': op, ...data});
    if (result['failure'] case final String code) {
      throw TrackingFailure(
        code,
        result['fields'] == null
            ? const {}
            : Map<String, String>.from(result['fields'] as Map),
      );
    }
    if (!_reads.contains(op) && !_changes.isClosed) {
      _changes.add(data['taskId'] as String? ?? '');
    }
    return result;
  }

  Future<List<TaskType>> loadTypes() async =>
      ((await _request('types'))['types'] as List).map(decodeTaskType).toList();
  Future<void> saveType(TaskType type, {int? expected}) async {
    await _request('saveType', {
      'type': encodeTaskType(type),
      'expected': expected,
    });
  }

  Future<void> setVisibility(String id, bool hidden, int expected) async {
    await _request('visibility', {
      'id': id,
      'hidden': hidden,
      'expected': expected,
    });
  }

  Future<void> dismissNotice(String id, int expected) async {
    await _request('notice', {'id': id, 'expected': expected});
  }

  Future<TrackingDetail> loadDetail(String id) async {
    final r = await _request('detail', {'taskId': id});
    return TrackingDetail(
      id: id,
      title: r['title'] as String,
      revision: r['revision'] as int,
      setup: decodeTrackingSetup(r['setup']),
      logs: (r['logs'] as List).map(decodeActivityLog).toList(),
    );
  }

  /// The logs of [taskIds] with their segments, oldest first. With a [range],
  /// only those whose session instant or any segment falls on one of its local
  /// dates; they are returned whole. Dates follow [startOfDay].
  Future<List<ActivityLog>> loadLogs(
    Set<String> taskIds, {
    LocalDateRange? range,
    StartOfDay startOfDay = deviceStartOfDay,
  }) async {
    if (taskIds.isEmpty) return const [];
    String instant(LocalDate date) =>
        startOfDay(date).toUtc().toIso8601String();
    final r = await _request('logs', {
      'taskIds': taskIds.toList(),
      if (range != null) 'from': instant(range.start),
      // No date follows the last representable one.
      if (range != null && range.end != LocalDate(9999, 12, 31))
        'before': instant(range.end.addDays(1)),
    });
    // Stored instants of different precision do not sort as text.
    return orderedTrackingLogs(
      (r['logs'] as List).map(decodeActivityLog).toList(),
    );
  }

  /// The current setup of each of [taskIds], with its type at the latest
  /// revision. Unknown tasks have no entry.
  Future<Map<String, TrackingSetup>> loadSetups(Set<String> taskIds) async {
    if (taskIds.isEmpty) return const {};
    final r = await _request('setups', {'taskIds': taskIds.toList()});
    return {
      for (final entry in (r['setups'] as Map).entries)
        entry.key as String: decodeTrackingSetup(entry.value),
    };
  }

  /// Every task by title, finished ones included, with its type at the latest
  /// revision.
  Future<List<TrackedTask>> loadTasks() async =>
      _decodeTasks(await _request('tasks'));

  /// [loadTasks] with the tags, read together.
  Future<({List<TrackedTask> tasks, TaskTags tags})> loadTaggedTasks() async {
    final result = await _request('tasks', {'tags': true});
    final byTask = <String, Set<String>>{};
    for (final row in result['taskTags'] as List) {
      (byTask[row['taskId'] as String] ??= {}).add(row['tagId'] as String);
    }
    return (
      tasks: _decodeTasks(result),
      tags: (
        names: {
          for (final row in result['tags'] as List)
            row['id'] as String: row['name'] as String,
        },
        byTask: byTask,
      ),
    );
  }

  List<TrackedTask> _decodeTasks(Map<String, Object?> result) => [
    for (final row in result['tasks'] as List)
      (
        id: row['id'] as String,
        title: row['title'] as String,
        setup: decodeTrackingSetup(row['setup']),
      ),
  ];

  /// The finished tasks by title, with their type at the latest revision.
  Future<List<FinishedTask>> loadFinished() async => [
    for (final row in (await _request('finished'))['tasks'] as List)
      (
        id: row['id'] as String,
        title: row['title'] as String,
        type: decodeTrackingSetup(row['setup']).type,
        lastActivity: switch (row['lastActivity']) {
          final String at => DateTime.parse(at),
          _ => null,
        },
      ),
  ];
  Future<void> saveLog(
    ActivityLog log, {
    required int taskRevision,
    int? expected,
    required DateTime now,
  }) async {
    await _request('saveLog', {
      'log': encodeActivityLog(log),
      'taskRevision': taskRevision,
      'expected': expected,
      'now': now.toUtc().toIso8601String(),
    });
  }

  /// Adds [segment] and its length to the focus log [logId] of a task, creating
  /// the log if it does not exist. A [segment] starting where a stored one ends
  /// extends that one. Appending a segment start that the log already holds, or
  /// the end part of a stored segment, changes nothing to it, so a write can be
  /// repeated.
  ///
  /// A [session] is saved as the focus session in the same transaction: after a
  /// failure neither it nor the time is stored. When the stored session is no
  /// longer [expected], this fails with `staleRevision`.
  ///
  /// Throws a [TrackingFailure] with `notFound` for an unknown task,
  /// `noDurationField` if there is no Duration field to hold the time,
  /// `conflict` if [logId] belongs to another task or the segment overlaps its
  /// time, and `storageUnavailable`.
  @override
  Future<void> appendFocusSegment({
    required String taskId,
    required String logId,
    required TimeSegment segment,
    FocusSession? session,
    FocusSession? expected,
  }) async {
    await _request('appendFocusSegment', {
      'taskId': taskId,
      'logId': logId,
      'segment': encodeTimeSegment(segment),
      if (session != null) 'session': encodeFocusSession(session),
      'expectedLogId': expected?.logId,
      'expectedRevision': expected?.revision,
    });
  }

  @override
  Future<bool> logExists(String taskId, String logId) async =>
      (await loadDetail(taskId)).logs.any((l) => l.id == logId);

  @override
  Future<bool> recordsFocusTime(String taskId) async =>
      (await loadSetups({taskId}))[taskId]?.type.sessionDurationField != null;

  Future<void> deleteLog(ActivityLog log, int taskRevision) async {
    await _request('deleteLog', {
      'taskId': log.taskId,
      'id': log.id,
      'expected': log.revision,
      'taskRevision': taskRevision,
    });
  }

  Future<void> lifecycle(
    String taskId,
    int expected,
    bool finish,
    String today,
  ) async {
    await _request('lifecycle', {
      'taskId': taskId,
      'expected': expected,
      'finish': finish,
      'today': today,
      'now': _clock().millisecondsSinceEpoch,
    });
  }
}
