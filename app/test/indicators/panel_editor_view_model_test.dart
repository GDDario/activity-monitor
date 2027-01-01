import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/indicators/view_models/panel_editor_view_model.dart';

import '../helpers/fake_indicator_panels.dart';
import '../helpers/indicator_panel_fixture.dart';

void main() {
  late FakeIndicatorPanels repository;
  late IndicatorPanel original;
  late PanelEditorViewModel editor;

  setUp(() {
    repository = FakeIndicatorPanels();
    original = exampleOverview();
    repository.items.add(original);
    editor = PanelEditorViewModel(repository, original);
    addTearDown(repository.dispose);
    addTearDown(editor.dispose);
  });

  test('template changes fill the name until the user edits it', () {
    final creating = PanelEditorViewModel.create(repository, 'new');
    addTearDown(creating.dispose);
    var id = 0;
    String newId() => '${id++}';
    creating.chooseTemplate(panelTemplate('overview'), 'Overview', newId);
    creating.chooseTemplate(panelTemplate('reading'), 'Reading', newId);
    expect(creating.name, 'Reading');
    creating.setName('My reading');
    creating.chooseTemplate(null, 'Empty panel', newId);
    expect(creating.name, 'My reading');
  });

  test('draft edits leave the saved panel untouched', () {
    editor.setName('My panel');
    editor.setPeriod(IndicatorPeriod.year);
    editor.move(0, 1);
    editor.remove(original.indicators.last.id);
    expect(repository.items.single, same(original));
  });

  test('reverting a move restores the clean draft', () {
    editor.move(0, 1);
    expect(editor.dirty, isTrue);
    editor.move(1, 0);
    expect(editor.dirty, isFalse);
  });

  test('size changes stay in the draft and preserve the indicator', () {
    final item = original.indicators.firstWhere(
      (indicator) => !requiresWideIndicator(indicator.view),
    );
    editor.setWide(item.id, !item.wide);
    final changed = editor.indicators.firstWhere((i) => i.id == item.id);
    expect(changed.wide, !item.wide);
    expect(changed.measure, item.measure);
    expect(repository.items.single, same(original));
  });

  test('a presentation that requires wide cannot be made small', () {
    final item = original.indicators.firstWhere(
      (indicator) => requiresWideIndicator(indicator.view),
    );
    editor.setWide(item.id, false);
    expect(editor.indicators.firstWhere((i) => i.id == item.id), same(item));
    expect(editor.dirty, isFalse);
  });

  test('save persists the complete draft in order', () async {
    editor.move(0, 1);
    editor.remove(original.indicators.last.id);
    final added = Indicator(
      id: 'added',
      measure: IndicatorMeasure.sessions,
      source: const IndicatorSource.everything(),
      view: IndicatorView.number,
    );
    editor.put(added);
    expect(await editor.save(), isNotNull);
    expect(repository.items.single.indicators, [
      original.indicators[1],
      original.indicators[0],
      ...original.indicators.skip(2).take(4),
      added,
    ]);
  });

  test('the draft refuses a twenty-fifth indicator', () {
    for (var index = 0; index < 25; index++) {
      editor.put(
        Indicator(
          id: 'new-$index',
          measure: IndicatorMeasure.sessions,
          source: const IndicatorSource.everything(),
          view: IndicatorView.number,
        ),
      );
    }
    expect(editor.indicators, hasLength(24));
  });

  test('save reports invalid names without writing', () async {
    editor.setName('   ');
    expect(await editor.save(), isNull);
    expect(editor.nameInvalid, isTrue);
  });

  test('failure keeps the draft available to retry', () async {
    editor.setName('Pending');
    repository.failure = 'storageUnavailable';
    expect(await editor.save(), isNull);
    expect(editor.failure, 'storageUnavailable');
    expect(editor.name, 'Pending');
    repository.failure = null;
    expect(await editor.save(), isNotNull);
    expect(repository.items.single.name, 'Pending');
  });

  test('a stale order is rejected and reload replaces the draft', () async {
    final latest = IndicatorPanel(
      id: original.id,
      name: 'Latest',
      period: original.period,
      indicators: original.indicators,
      revision: original.revision + 1,
    );
    repository.items[0] = latest;
    editor.move(0, 1);
    expect(await editor.save(), isNull);
    expect(editor.failure, 'conflict');
    expect(editor.indicators.first, original.indicators[1]);
    expect(await editor.reload(), isTrue);
    expect(editor.name, 'Latest');
    expect(editor.indicators, latest.indicators);
    expect(editor.dirty, isFalse);
  });

  test('a failed reload keeps the stale draft intact', () async {
    editor.setName('Pending');
    repository.failure = 'storageUnavailable';
    expect(await editor.reload(), isFalse);
    expect(editor.name, 'Pending');
    expect(editor.reloadFailure, 'storageUnavailable');
  });
}
