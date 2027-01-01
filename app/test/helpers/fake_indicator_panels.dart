import 'dart:async';

import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/data/services/indicator_database.dart';
import 'package:app/domain/models/indicator.dart';

class FakeIndicatorPanels extends IndicatorRepository {
  FakeIndicatorPanels()
    : super(IndicatorDatabase('unused'), clock: DateTime.now);
  final items = <IndicatorPanel>[];
  final changed = StreamController<String>.broadcast();
  String? failure;
  Completer<void>? saveGate;
  int loads = 0;
  @override
  Stream<String> get changes => changed.stream;
  @override
  Future<List<IndicatorPanel>> loadPanels() async {
    loads++;
    if (failure != null) throw IndicatorFailure(failure!);
    return List.of(items);
  }

  @override
  Future<void> savePanel(IndicatorPanel panel, {int? expected}) async {
    if (saveGate case final gate?) await gate.future;
    if (failure != null) throw IndicatorFailure(failure!);
    final index = items.indexWhere((p) => p.id == panel.id);
    if (expected == null && index >= 0) {
      throw const IndicatorFailure('conflict');
    }
    if (expected != null) {
      if (index < 0) throw const IndicatorFailure('notFound');
      if (items[index].revision != expected) {
        throw const IndicatorFailure('conflict');
      }
    }
    final saved = IndicatorPanel(
      id: panel.id,
      name: panel.name,
      period: panel.period,
      indicators: panel.indicators,
      revision: expected == null ? 0 : expected + 1,
    );
    if (index < 0) {
      items.add(saved);
    } else {
      items[index] = saved;
    }
    changed.add(panel.id);
  }

  @override
  Future<void> movePanel(String id, int offset, int expected) async {
    final index = items.indexWhere((p) => p.id == id);
    if (items[index].revision != expected) {
      throw const IndicatorFailure('conflict');
    }
    final panel = items.removeAt(index);
    items.insert(index + offset, panel);
    changed.add(id);
  }

  @override
  Future<void> deletePanel(String id, int expected) async {
    items.removeWhere((p) => p.id == id);
    changed.add(id);
  }

  @override
  Future<void> dispose() async {
    await changed.close();
    await super.dispose();
  }
}
