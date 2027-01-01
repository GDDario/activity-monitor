import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';

/// What is behind one indicator of the shown panel, read again whenever the
/// panel has new numbers.
class IndicatorDetailViewModel extends ChangeNotifier {
  /// With [typeId], the indicator narrowed to that task type.
  IndicatorDetailViewModel(
    this.panels, {
    required this.indicatorId,
    this.typeId,
  }) {
    panels.addListener(_follow);
    unawaited(load());
  }

  final IndicatorsViewModel panels;
  final String indicatorId;
  final String? typeId;

  IndicatorReading? _reading;
  List<IndicatorReading>? _seen;
  bool _failed = false, _gone = false, _outdated = false, _disposed = false;
  int _sequence = 0;

  IndicatorReading? get reading => _reading;

  /// The indicator left the panel while its details were open.
  bool get gone => _gone;
  bool get unavailable => _failed || panels.unavailable;

  Indicator? get _indicator {
    final saved = panels.selectedPanel?.indicators
        .where((indicator) => indicator.id == indicatorId)
        .firstOrNull;
    final type = typeId;
    if (saved == null || type == null) return saved;
    return Indicator(
      id: saved.id,
      measure: saved.measure,
      source: IndicatorSource.type(type),
      view: IndicatorView.number,
      period: saved.period,
      fieldTypeId: saved.fieldTypeId,
      fieldId: saved.fieldId,
    );
  }

  void _follow() {
    if (!identical(_seen, panels.readings)) {
      unawaited(load());
    } else if (_outdated != panels.unavailable) {
      _outdated = panels.unavailable;
      notifyListeners();
    }
  }

  Future<void> retry() async {
    await panels.load();
    await load();
  }

  Future<void> load() async {
    if (_disposed) return;
    final sequence = ++_sequence;
    _seen = panels.readings;
    final indicator = _indicator;
    final panel = panels.selectedPanel;
    if (indicator == null || panel == null) {
      _gone = true;
      notifyListeners();
      return;
    }
    try {
      final result = await panels.loader.execute(
        [indicator],
        panels.viewedPeriodFor(panel),
        asOf: panels.asOf,
        detailed: true,
      );
      if (_disposed || sequence != _sequence) return;
      _reading = result.readings.single;
      _failed = false;
      _gone = false;
    } catch (_) {
      if (_disposed || sequence != _sequence) return;
      _failed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    panels.removeListener(_follow);
    super.dispose();
  }
}
