import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';

class PanelEditorViewModel extends ChangeNotifier {
  PanelEditorViewModel(
    this._repository,
    IndicatorPanel original, {
    this.loader,
    IndicatorPeriod? viewed,
    List<IndicatorReading> readings = const [],
  }) : id = original.id,
       _viewed = viewed ?? original.period,
       _readings = Map.unmodifiable({
         for (final reading in readings) reading.indicator.id: reading,
       }) {
    _fill(original);
  }

  PanelEditorViewModel.create(this._repository, this.id)
    : loader = null,
      _viewed = IndicatorPeriod.week,
      _readings = const {};

  final IndicatorRepository _repository;
  final String id;
  final LoadIndicators? loader;
  IndicatorPanel? _original;
  PanelTemplate? _template;
  PanelTemplate? _initialTemplate;
  String _name = '';
  IndicatorPeriod _period = IndicatorPeriod.week;
  List<Indicator> _indicators = const [];
  bool _nameEdited = false;
  bool _busy = false;
  bool _disposed = false;
  String? _failure, _reloadFailure;
  bool _nameInvalid = false;
  IndicatorPeriod _viewed;
  Map<String, IndicatorReading> _readings;
  int _readingSequence = 0;
  bool _readingsUnavailable = false;

  bool get creating => _original == null;
  PanelTemplate? get template => _template;
  String get name => _name;
  IndicatorPeriod get period => _period;
  List<Indicator> get indicators => _indicators;
  bool get canAdd => indicators.length < IndicatorPanel.indicatorLimit;
  bool get busy => _busy;
  String? get failure => _failure;
  String? get reloadFailure => _reloadFailure;
  bool get nameInvalid => _nameInvalid;
  IndicatorPeriod get viewed => _viewed;
  Map<String, IndicatorReading> get readings => _readings;
  bool get readingsUnavailable => _readingsUnavailable;
  bool get needsReload => _failure == 'conflict' || _failure == 'notFound';
  bool get dirty => switch (_original) {
    final original? =>
      name != original.name ||
          period != original.period ||
          !listEquals(indicators, original.indicators),
    null => _nameEdited || _template != _initialTemplate,
  };

  Future<void> refresh() async {
    final loader = this.loader;
    if (loader == null || _disposed) return;
    final sequence = ++_readingSequence;
    try {
      final result = await loader.execute(indicators, _viewed);
      if (_disposed || sequence != _readingSequence) return;
      final ids = indicators.map((item) => item.id).toSet();
      _readings = Map.unmodifiable({
        for (final reading in result.readings)
          if (ids.contains(reading.indicator.id)) reading.indicator.id: reading,
      });
      _readingsUnavailable = false;
    } catch (_) {
      if (_disposed || sequence != _readingSequence) return;
      _readingsUnavailable = true;
    }
    _notify();
  }

  void chooseTemplate(
    PanelTemplate? template,
    String suggestedName,
    String Function() newId, {
    bool initial = false,
  }) {
    if (!creating || _busy || !initial && template == _template) return;
    _template = template;
    _period = template?.period ?? IndicatorPeriod.week;
    _indicators = List.unmodifiable(template?.buildIndicators(newId) ?? []);
    if (!_nameEdited) {
      _name = suggestedName;
      _nameInvalid = false;
    }
    if (initial) _initialTemplate = template;
    _notify();
  }

  void setName(String name) {
    if (_busy) return;
    _nameEdited = true;
    _name = name;
    _nameInvalid = false;
    _notify();
  }

  void setPeriod(IndicatorPeriod period) {
    if (_busy) return;
    _period = period;
    _viewed = period;
    unawaited(refresh());
    _notify();
  }

  void put(Indicator indicator) {
    if (_busy) return;
    final index = indicators.indexWhere((item) => item.id == indicator.id);
    if (index < 0 && !canAdd) return;
    final next = [...indicators];
    if (index < 0) {
      next.add(indicator);
    } else {
      next[index] = indicator;
    }
    _indicators = List.unmodifiable(next);
    _readings = Map.unmodifiable(Map.of(_readings)..remove(indicator.id));
    unawaited(refresh());
    _notify();
  }

  void setWide(String id, bool wide) {
    if (_busy) return;
    final index = indicators.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final item = indicators[index];
    if (item.wide == wide || requiresWideIndicator(item.view)) return;
    final next = [...indicators];
    next[index] = Indicator(
      id: item.id,
      measure: item.measure,
      source: item.source,
      view: item.view,
      period: item.period,
      wide: wide,
      name: item.name,
      fieldTypeId: item.fieldTypeId,
      fieldId: item.fieldId,
    );
    _indicators = List.unmodifiable(next);
    _notify();
  }

  void remove(String id) {
    if (_busy) return;
    _indicators = List.unmodifiable(indicators.where((item) => item.id != id));
    _readings = Map.unmodifiable(Map.of(_readings)..remove(id));
    _notify();
  }

  void move(int from, int to) {
    if (_busy || from == to || to < 0 || to >= indicators.length) return;
    final next = [...indicators];
    next.insert(to, next.removeAt(from));
    _indicators = List.unmodifiable(next);
    _notify();
  }

  Future<IndicatorPanel?> save() async {
    if (_busy || needsReload) return null;
    _busy = true;
    _failure = null;
    _notify();
    try {
      final panel = IndicatorPanel(
        id: id,
        name: name,
        period: period,
        indicators: indicators,
      );
      await _repository.savePanel(panel, expected: _original?.revision);
      return panel;
    } on IndicatorValidationException catch (error) {
      _nameInvalid = error.fields.containsKey('name');
    } on IndicatorFailure catch (error) {
      _failure = error.fields['panels'] == 'tooMany'
          ? 'panelLimit'
          : error.code;
      _nameInvalid = error.fields.containsKey('name');
    } catch (_) {
      _failure = 'storageUnavailable';
    } finally {
      _busy = false;
      _notify();
    }
    return null;
  }

  Future<bool> reload() async {
    if (_busy) return false;
    _busy = true;
    _reloadFailure = null;
    _notify();
    try {
      final panels = await _repository.loadPanels();
      final latest = panels.where((item) => item.id == id).firstOrNull;
      if (latest == null) {
        _reloadFailure = 'notFound';
        return false;
      }
      _fill(latest);
      _viewed = latest.period;
      unawaited(refresh());
      return true;
    } catch (_) {
      _reloadFailure = 'storageUnavailable';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _fill(IndicatorPanel panel) {
    _original = panel;
    _name = panel.name;
    _period = panel.period;
    _indicators = panel.indicators;
    _nameInvalid = false;
    _failure = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
