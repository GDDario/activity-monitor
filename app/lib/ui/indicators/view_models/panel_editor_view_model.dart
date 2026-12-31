import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';

class PanelEditorViewModel extends ChangeNotifier {
  PanelEditorViewModel(this._repository, IndicatorPanel original)
    : id = original.id {
    _fill(original);
  }

  PanelEditorViewModel.create(this._repository, this.id);

  final IndicatorRepository _repository;
  final String id;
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
  bool get needsReload => _failure == 'conflict' || _failure == 'notFound';
  bool get dirty => switch (_original) {
    final original? =>
      name != original.name ||
          period != original.period ||
          !listEquals(indicators, original.indicators),
    null => _nameEdited || _template != _initialTemplate,
  };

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
    _notify();
  }

  void remove(String id) {
    if (_busy) return;
    _indicators = List.unmodifiable(indicators.where((item) => item.id != id));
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
