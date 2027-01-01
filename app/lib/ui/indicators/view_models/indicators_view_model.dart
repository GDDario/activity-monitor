import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:app/data/repositories/indicator_repository.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/use_cases/load_indicators.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/indicator_span.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';

class IndicatorRemoval {
  const IndicatorRemoval(this.panel, this.indicator, this.position);

  final IndicatorPanel panel;
  final Indicator indicator;
  final int position;
  int get revision => panel.revision + 1;
}

class IndicatorRemovalResult {
  const IndicatorRemovalResult({this.receipt, this.error});
  final IndicatorRemoval? receipt;
  final String? error;
}

class IndicatorsViewModel extends ChangeNotifier {
  IndicatorsViewModel(this.repository, this.loader, {required this.newId}) {
    _subscriptions = [
      for (final stream in <Stream<Object?>>[
        repository.changes,
        loader.goals.goals.changes,
        loader.tracking.changes,
        loader.tasks.changes,
      ])
        stream.listen((_) => _scheduleLoad()),
    ];
  }

  final IndicatorRepository repository;
  final LoadIndicators loader;
  final String Function() newId;
  late final List<StreamSubscription<Object?>> _subscriptions;
  final _periods = <String, IndicatorPeriod>{};
  List<IndicatorPanel>? _panels;
  String? _selectedId, _selectOnLoad;
  List<IndicatorReading>? _readings;
  DateTime? _calculatedAt;
  LocalDate? _asOf, _calculatedAsOf;

  /// The period [_readings] were calculated for.
  IndicatorPeriod? _calculatedPeriod;
  bool _loading = false, _unavailable = false, _disposed = false;
  bool _customizing = false;
  bool _resumed = true;
  int _sequence = 0;
  Timer? _newDay, _reloadTimer;
  Completer<void>? _pendingReload;

  List<IndicatorPanel>? get panels => _panels;
  IndicatorPanel? get selectedPanel =>
      _panels?.where((p) => p.id == _selectedId).firstOrNull;
  IndicatorPeriod? get viewedPeriod => switch (selectedPanel) {
    final panel? => viewedPeriodFor(panel),
    null => null,
  };
  IndicatorPeriod viewedPeriodFor(IndicatorPanel panel) =>
      _periods[panel.id] ?? panel.period;
  List<IndicatorReading>? get readings => _readings;
  DateTime? get calculatedAt => _calculatedAt;
  DateTime get currentTime => loader.clock().toLocal();
  LocalDate? get asOf => _asOf;
  IndicatorSpan? get viewedSpan {
    final period = _calculatedPeriod;
    final instant = _calculatedAt;
    if (period == null || instant == null) return null;
    return IndicatorSpan(
      period,
      _calculatedAsOf ?? localDateOf(instant, loader.startOfDay),
      isPast: _calculatedAsOf != null,
    );
  }

  bool get loading => _loading;
  bool get unavailable => _unavailable;

  bool beginCustomization() {
    if (_customizing || _disposed) return false;
    _customizing = true;
    return true;
  }

  void endCustomization() => _customizing = false;

  PanelEditorViewModel newPanelEditor() =>
      PanelEditorViewModel.create(repository, newId());

  PanelEditorViewModel editPanel(IndicatorPanel panel) => PanelEditorViewModel(
    repository,
    panel,
    loader: loader,
    viewed: viewedPeriodFor(panel),
    readings:
        panel.id == _selectedId && _asOf == null && _calculatedAsOf == null
        ? _readings ?? const []
        : const [],
  );

  Future<PanelEditorViewModel> editPanelCurrent(IndicatorPanel panel) async {
    if (panel.id != _selectedId || _asOf == null && _calculatedAsOf == null) {
      return editPanel(panel);
    }
    try {
      final result = await loader.execute(
        panel.indicators,
        viewedPeriodFor(panel),
      );
      return PanelEditorViewModel(
        repository,
        panel,
        loader: loader,
        viewed: viewedPeriodFor(panel),
        readings: result.readings,
      );
    } catch (_) {
      return editPanel(panel);
    }
  }

  Future<IndicatorChoices> loadEditorChoices() => IndicatorChoices.load(loader);

  IndicatorEditorViewModel editIndicator({
    required IndicatorPeriod panelPeriod,
    required IndicatorPeriod viewed,
    Indicator? original,
  }) => IndicatorEditorViewModel(
    loader,
    id: original?.id ?? newId(),
    panelPeriod: panelPeriod,
    viewedPeriod: viewed,
    original: original,
  );

  void showCreatedPanel(String id) {
    _selectOnLoad = id;
    unawaited(_scheduleLoad());
  }

  Future<void> _scheduleLoad() {
    if (_disposed) return Future.value();
    _sequence++;
    if (_pendingReload case final pending?) return pending.future;

    // Let changes from both synchronous and asynchronous streams arrive.
    final pending = _pendingReload = Completer<void>();
    _reloadTimer = Timer(Duration.zero, () {
      _pendingReload = null;
      pending.complete(load());
    });
    return pending.future;
  }

  Future<void> load() async {
    if (_pendingReload case final pending?) return pending.future;
    if (_disposed) return;
    final sequence = ++_sequence;
    _awaitNewDay();
    _loading = true;
    notifyListeners();
    try {
      final panels = await repository.loadPanels();
      if (_disposed || sequence != _sequence) return;
      final oldPeriod = viewedPeriod;
      final oldIndex = _panels?.indexWhere((p) => p.id == _selectedId) ?? 0;
      final requested = _selectOnLoad ?? _selectedId;
      final next =
          panels.where((p) => p.id == requested).firstOrNull ??
          (panels.isEmpty
              ? null
              : panels[oldIndex.clamp(0, panels.length - 1)]);
      _selectOnLoad = null;
      if (next?.id != _selectedId) {
        _asOf = null;
        _selectedId = next?.id;
        _readings = null;
        _calculatedAt = null;
      }
      // A choice equal to the default follows it from now on.
      _periods.removeWhere(
        (id, period) =>
            !panels.any((panel) => panel.id == id && panel.period != period),
      );
      _panels = List.unmodifiable(panels);
      if (oldPeriod != viewedPeriod) _asOf = null;
      final panel = selectedPanel;
      if (_readings case final readings? when panel != null) {
        final ids = panel.indicators.map((indicator) => indicator.id).toSet();
        if (readings.any((reading) => !ids.contains(reading.indicator.id))) {
          _readings = List.unmodifiable(
            readings.where((reading) => ids.contains(reading.indicator.id)),
          );
        }
      }
      notifyListeners();
      if (panel == null) {
        _readings = null;
        _calculatedAt = null;
      } else {
        final period = viewedPeriod!;
        final asOf = _asOf;
        final result = await loader.execute(
          panel.indicators,
          period,
          asOf: asOf,
        );
        if (_disposed || sequence != _sequence) return;
        _calculatedPeriod = period;
        _calculatedAsOf = asOf;
        _readings = List.unmodifiable(result.readings);
        _calculatedAt = result.calculatedAt;
      }
      _unavailable = false;
    } catch (_) {
      if (_disposed || sequence != _sequence) return;
      _unavailable = true;
    }
    if (_disposed || sequence != _sequence) return;
    _loading = false;
    notifyListeners();
  }

  void selectPanel(String id) {
    if (id == _selectedId || !(_panels?.any((p) => p.id == id) ?? false)) {
      return;
    }
    _selectOnLoad = null;
    _selectedId = id;
    _asOf = null;
    _unavailable = false;
    _readings = null;
    _calculatedAt = null;
    _scheduleLoad();
    notifyListeners();
  }

  void selectPeriod(IndicatorPeriod period) {
    final id = _selectedId;
    if (id == null || viewedPeriod == period) return;
    _periods[id] = period;
    _asOf = null;
    _scheduleLoad();
    notifyListeners();
  }

  void previousPeriod() {
    final period = viewedPeriod;
    if (period == null) return;
    final day = _asOf ?? localDateOf(loader.clock(), loader.startOfDay);
    _asOf = IndicatorSpan(period, day).range.start.addDays(-1);
    _scheduleLoad();
    notifyListeners();
  }

  void nextPeriod() {
    final period = viewedPeriod;
    final day = _asOf;
    if (period == null || day == null) return;
    final next = IndicatorSpan(period, day).range.end.addDays(1);
    final today = localDateOf(loader.clock(), loader.startOfDay);
    final end = IndicatorSpan(period, next).range.end;
    _asOf = end.compareTo(today) >= 0 ? null : end;
    _scheduleLoad();
    notifyListeners();
  }

  void backToNow() {
    if (_asOf == null) return;
    _asOf = null;
    _scheduleLoad();
    notifyListeners();
  }

  Future<String?> _write(
    Future<void> Function() action, {
    String? select,
  }) async {
    try {
      await action();
      if (!_disposed) {
        _selectOnLoad = select;
        await _scheduleLoad();
      }
      return null;
    } on IndicatorFailure catch (failure) {
      if (failure.fields['panels'] == 'tooMany') return 'panelLimit';
      if (failure.code == 'conflict' ||
          failure.code == 'notFound' ||
          failure.fields['position'] == 'outOfRange') {
        await _scheduleLoad();
      }
      return failure.code;
    } catch (_) {
      return 'storageUnavailable';
    }
  }

  Future<String?> createEmpty(String name) {
    final panel = IndicatorPanel(
      id: newId(),
      name: name,
      period: IndicatorPeriod.week,
    );
    return _write(() => repository.savePanel(panel), select: panel.id);
  }

  Future<String?> useTemplate(PanelTemplate template, String name) async {
    final panel = IndicatorPanel(
      id: newId(),
      name: name,
      period: template.period,
      indicators: template.buildIndicators(newId),
    );
    return _write(() => repository.savePanel(panel), select: panel.id);
  }

  Future<String?> duplicate(String name) async {
    final panel = selectedPanel;
    if (panel == null) return 'notFound';
    final copy = IndicatorPanel(
      id: newId(),
      name: name,
      period: panel.period,
      indicators: [
        for (final i in panel.indicators)
          Indicator(
            id: newId(),
            measure: i.measure,
            source: i.source,
            view: i.view,
            period: i.period,
            wide: i.wide,
            name: i.name,
            fieldTypeId: i.fieldTypeId,
            fieldId: i.fieldId,
          ),
      ],
    );
    return _write(() => repository.savePanel(copy), select: copy.id);
  }

  Future<String?> move(int offset) async {
    final panel = selectedPanel;
    if (panel == null) return 'notFound';
    return _write(() => repository.movePanel(panel.id, offset, panel.revision));
  }

  Future<String?> delete([IndicatorPanel? confirmed]) async {
    final panel = confirmed ?? selectedPanel;
    if (panel == null) return 'notFound';
    return _write(() => repository.deletePanel(panel.id, panel.revision));
  }

  Future<IndicatorRemovalResult> removeIndicator(String id) async {
    final panel = selectedPanel;
    final position = panel?.indicators.indexWhere((i) => i.id == id) ?? -1;
    if (panel == null || position < 0) {
      return const IndicatorRemovalResult(error: 'notFound');
    }
    final updated = IndicatorPanel(
      id: panel.id,
      name: panel.name,
      period: panel.period,
      revision: panel.revision,
      indicators: panel.indicators.where((i) => i.id != id).toList(),
    );
    final error = await _write(
      () => repository.savePanel(updated, expected: panel.revision),
    );
    return IndicatorRemovalResult(
      error: error,
      receipt: error == null
          ? IndicatorRemoval(panel, panel.indicators[position], position)
          : null,
    );
  }

  Future<String?> undoRemoval(IndicatorRemoval removal) => _write(
    () => repository.savePanel(removal.panel, expected: removal.revision),
  );
  void setResumed(bool resumed) {
    _resumed = resumed;
    _newDay?.cancel();
    if (resumed) _scheduleLoad();
  }

  void _awaitNewDay() {
    _newDay?.cancel();
    if (!_resumed) return;
    final now = loader.clock().toLocal();
    _newDay = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _scheduleLoad,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _reloadTimer?.cancel();
    _pendingReload?.complete();
    _newDay?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
