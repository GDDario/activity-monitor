import 'dart:async';
import 'dart:developer' as developer;

import 'package:app/data/services/indicator_database.dart';
import 'package:app/domain/models/indicator.dart';

class IndicatorFailure implements Exception {
  const IndicatorFailure(this.code, [this.fields = const {}, this.cause]);

  final String code;
  final Map<String, String> fields;
  final String? cause;

  @override
  String toString() => 'IndicatorFailure(${[code, ?cause].join(', ')})';
}

class IndicatorRepository {
  IndicatorRepository(this.database, {required this.clock});

  final IndicatorDatabase database;
  final DateTime Function() clock;
  final _changes = StreamController<String>.broadcast();

  Stream<String> get changes => _changes.stream;

  Future<void> dispose() => _changes.close();

  Future<List<IndicatorPanel>> loadPanels() async {
    final result = await _request({'operation': 'load'});
    try {
      return [
        for (final row in (result['panels'] as List).cast<Map>())
          _decodePanel(row),
      ];
    } catch (e) {
      final failure = IndicatorFailure(
        'storageUnavailable',
        const {},
        '${e.runtimeType}',
      );
      _log('load', failure);
      throw failure;
    }
  }

  Future<void> savePanel(IndicatorPanel panel, {int? expected}) =>
      _write(panel.id, 'save', expected, {
        'panel': {
          'id': panel.id,
          'name': panel.name,
          'period': panel.period.name,
          'indicators': panel.indicators.map(_encodeIndicator).toList(),
        },
        'createdAt': clock().toUtc().toIso8601String(),
      });

  Future<void> movePanel(String id, int offset, int expected) =>
      _write(id, 'move', expected, {'offset': offset});

  Future<void> deletePanel(String id, int expected) =>
      _write(id, 'delete', expected);

  Future<void> _write(
    String id,
    String operation,
    int? expected, [
    Map<String, Object?> data = const {},
  ]) async {
    final result = await _request({
      'operation': operation,
      'id': id,
      'expected': expected,
      ...data,
    });
    if (result['unchanged'] != true && !_changes.isClosed) _changes.add(id);
  }

  Future<Map<String, Object?>> _request(Map<String, Object?> data) async {
    final result = await database.request(data);
    if (result['failure'] case final String code) {
      final failure = IndicatorFailure(
        code,
        Map<String, String>.from(result['fields'] as Map? ?? const {}),
        result['cause'] as String?,
      );
      if (code == 'storageUnavailable') _log(data['operation'], failure);
      throw failure;
    }
    return result;
  }

  void _log(Object? operation, IndicatorFailure failure) => developer.log(
    'Indicator database operation unavailable',
    name: 'indicator_repository',
    error: '$operation:${failure.cause}',
  );
}

Map<String, Object?> _encodeIndicator(Indicator indicator) => {
  'id': indicator.id,
  'measure': indicator.measure.name,
  'source_kind': indicator.source.kind.name,
  'source_id': indicator.source.id,
  'field_type_id': indicator.fieldTypeId,
  'field_id': indicator.fieldId,
  'view': indicator.view.name,
  'period': indicator.period?.name,
  'wide': indicator.wide ? 1 : 0,
  'name': indicator.name,
};

IndicatorPanel _decodePanel(Map<Object?, Object?> row) => IndicatorPanel(
  id: row['id'] as String,
  name: row['name'] as String,
  period: IndicatorPeriod.values.byName(row['period'] as String),
  revision: row['revision'] as int,
  indicators: [
    for (final indicator in (row['indicators'] as List).cast<Map>())
      _decodeIndicator(indicator),
  ],
);

Indicator _decodeIndicator(Map<Object?, Object?> row) {
  final sourceKind = IndicatorSourceKind.values.byName(
    row['source_kind'] as String,
  );
  final sourceId = row['source_id'] as String?;
  final period = row['period'] as String?;
  return Indicator(
    id: row['id'] as String,
    measure: IndicatorMeasure.values.byName(row['measure'] as String),
    source: switch (sourceKind) {
      IndicatorSourceKind.everything => const IndicatorSource.everything(),
      IndicatorSourceKind.type => IndicatorSource.type(sourceId),
      IndicatorSourceKind.task => IndicatorSource.task(sourceId),
      IndicatorSourceKind.goal => IndicatorSource.goal(sourceId),
      IndicatorSourceKind.tag => IndicatorSource.tag(sourceId),
    },
    fieldTypeId: row['field_type_id'] as String?,
    fieldId: row['field_id'] as String?,
    view: IndicatorView.values.byName(row['view'] as String),
    period: period == null ? null : IndicatorPeriod.values.byName(period),
    wide: row['wide'] == 1,
    name: row['name'] as String?,
  );
}
