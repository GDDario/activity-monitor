import 'dart:async';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';

import '../helpers/fake_goal_sources.dart';

const watercolorId = 'watercolor';

TaskType builtin(String name) =>
    builtinTaskTypes().singleWhere((t) => t.name == name);

/// Task types and finished tasks kept in memory.
class TrackingPagesFake extends FakeLogs {
  final types = <TaskType>[
    ...builtinTaskTypes(),
    TaskType(
      id: watercolorId,
      name: 'Watercolor',
      icon: 'craft',
      group: 'Creative',
      fields: [
        TrackingField(
          id: 'paper',
          label: 'Paper size',
          kind: FieldKind.choice,
          scope: FieldScope.setup,
          choices: ['A4', 'A3'],
        ),
        TrackingField(
          id: 'sketches',
          label: 'Sketches finished',
          kind: FieldKind.number,
          scope: FieldScope.log,
          required: true,
        ),
      ],
    ),
  ];
  final details = <String, TrackingDetail>{};
  final reopened = <String>[];
  bool unavailable = false, conflict = false;

  /// Holds back every reading of details.
  Completer<void>? held;

  void _check() {
    if (unavailable) throw const TrackingFailure('storageUnavailable');
  }

  /// Adds a finished book, read on [days] of November 2026.
  void addFinished(String id, String title, {List<int> days = const []}) {
    final book = builtin('Book');
    details[id] = TrackingDetail(
      id: id,
      title: title,
      revision: 0,
      setup: TrackingSetup(
        type: book,
        values: {'totalPages': 248},
        mainMetric: 'currentPage',
        closures: [TrackingClosure(LocalDate(2026, 11, 1), null)],
      ),
      logs: [
        for (final day in days)
          ActivityLog(
            id: '$id-$day',
            taskId: id,
            recordedAt: DateTime(2026, 11, day, 9),
            type: book,
            values: {'currentPage': day * 10},
          ),
      ],
    );
  }

  @override
  Future<List<TaskType>> loadTypes() async {
    _check();
    return [...types];
  }

  @override
  Future<void> saveType(TaskType type, {int? expected}) async {
    _check();
    if (conflict) throw const TrackingFailure('staleRevision');
    final i = types.indexWhere((t) => t.id == type.id);
    if (i < 0) {
      types.add(type);
    } else {
      types[i] = type.copyWith(
        revision: types[i].revision + 1,
        hidden: types[i].hidden,
      );
    }
    changed.add('');
  }

  @override
  Future<void> setVisibility(String id, bool hidden, int expected) async {
    _check();
    final i = types.indexWhere((t) => t.id == id);
    types[i] = types[i].copyWith(hidden: hidden, revision: expected + 1);
    changed.add('');
  }

  @override
  Future<List<FinishedTask>> loadFinished() async {
    _check();
    return [
      for (final d
          in details.values.toList()
            ..sort((a, b) => a.title.compareTo(b.title)))
        if (d.setup.finished)
          (
            id: d.id,
            title: d.title,
            type: d.setup.type,
            lastActivity: d.logs.lastOrNull?.recordedAt,
          ),
    ];
  }

  @override
  Future<TrackingDetail> loadDetail(String id) async {
    _check();
    final stored = details[id]!;
    await held?.future;
    return stored;
  }

  @override
  Future<void> lifecycle(
    String taskId,
    int expected,
    bool finish,
    String today,
  ) async {
    _check();
    if (conflict) throw const TrackingFailure('staleRevision');
    reopened.add(taskId);
    final d = details[taskId]!;
    details[taskId] = TrackingDetail(
      id: d.id,
      title: d.title,
      revision: d.revision + 1,
      setup: d.setup.reopen(LocalDate.parse(today)),
      logs: d.logs,
    );
    changed.add('');
  }
}
