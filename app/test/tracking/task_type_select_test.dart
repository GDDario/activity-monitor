import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/type_manager_view.dart';
import 'package:app/ui/tracking/widgets/task_type_select.dart';

import '../desktop/dialog_app.dart';
import '../desktop/fonts.dart';
import '../desktop/tracking_pages_fake.dart';
import '../helpers/home_fixture.dart';

/// Fails only to read the types, after saving as before.
class _Unreadable extends TrackingPagesFake {
  bool unreadable = false;

  @override
  Future<List<TaskType>> loadTypes() async {
    if (unreadable) throw const TrackingFailure('storageUnavailable');
    return super.loadTypes();
  }
}

TaskType _custom(String name, {String? group, bool hidden = false}) =>
    TaskType(id: name, name: name, icon: 'craft', group: group, hidden: hidden);

final _panel = find.byKey(const ValueKey('task-type-panel'));
final _field = find.byType(TaskTypeSelect);
Finder _row(String text) =>
    find.descendant(of: _panel, matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// The first text of what has the keyboard: a row's name, or the field's label.
String _focused() {
  final texts = <String>[];
  void visit(Element e) {
    if (e.widget case final Text text) {
      texts.add(text.data ?? text.textSpan!.toPlainText());
    }
    e.visitChildren(visit);
  }

  FocusManager.instance.primaryFocus!.context!.visitChildElements(visit);
  return texts.firstOrNull ?? '';
}

/// The draft type of the editor.
String _type(TaskEditorViewModel model) => model.state.draft.tracking.type.name;

Future<TaskEditorViewModel> _open(
  WidgetTester tester, {
  TrackingPagesFake? repository,
  TaskDraft? draft,
  Size size = const Size(1280, 800),
  double scale = 1,
  bool pt = false,
  bool dark = false,
  bool routed = false,
  Future<void>? saving,
  Future<void> Function()? opening,
}) async {
  final tracking = repository ?? TrackingPagesFake();
  var id = 0;
  final model = TaskEditorViewModel(
    draft:
        draft ??
        TaskDraft.newTask(
          date: LocalDate(2026, 12, 27),
          newId: () => '${id++}',
        ),
    newId: () => '${id++}',
    validate: (_) => {},
    save: (_) async {
      await saving;
      throw StateError('unused');
    },
    loadTypes: tracking.loadTypes,
  );
  addTearDown(model.dispose);
  await model.refreshTypes();
  await pumpOpener(
    tester,
    (context, _) => TaskEditorSheet.show(context, model),
    size: size,
    scale: scale,
    pt: pt,
    dark: dark,
    routed: routed,
    overrides: [
      trackingFactoryProvider.overrideWithValue(() async {
        await opening?.call();
        return TrackingViewModel(
          tracking,
          newId: () => 'created',
          clock: () => DateTime(2026, 12, 27),
        );
      }),
    ],
  );
  await tester.ensureVisible(_field);
  await tester.pumpAndSettle();
  return model;
}

void main() {
  setUpAll(loadAppFonts);

  group('tree', () {
    const strings = TrackingStrings(false);
    List<String> rows(List<TaskType> types, {TaskType? current}) => [
      for (final node in taskTypeTree(
        types,
        current: current ?? generalTaskType(),
        strings: strings,
      ))
        node.heading == null
            ? node.types.single.name
            : '${node.heading}: ${node.types.map((t) => t.name).join(', ')}',
    ];

    test('keeps the catalog order, a heading where its first type is', () {
      expect(rows(builtinTaskTypes()), [
        'General',
        'Read: Book, Comic',
        'Exercise: Gym, Calisthenics',
        'Study',
        'Work',
        'Watching series',
        'Cleaning',
      ]);
    });

    test('merges headings that differ only in case', () {
      expect(
        rows([
          ...builtinTaskTypes(),
          _custom('Zine', group: 'read'),
          _custom('Oil', group: 'Art'),
          _custom('Ink', group: 'ART'),
        ]),
        containsAllInOrder([
          'Read: Book, Comic, Zine',
          'Cleaning',
          'Art: Oil, Ink',
        ]),
      );
    });

    test('leaves hidden types out unless current', () {
      final hidden = _custom('Secret', group: 'Art', hidden: true);
      expect(rows([generalTaskType(), hidden]), ['General']);
      expect(rows([generalTaskType(), hidden], current: hidden), [
        'General',
        'Art: Secret',
      ]);
    });
  });

  for (final pt in [false, true]) {
    for (final dark in [false, true]) {
      for (final (size, scale) in [
        (const Size(320, 640), 2.0),
        (const Size(1280, 800), 1.0),
      ]) {
        testWidgets('a type is chosen from the tree '
            '(pt $pt, dark $dark, ${size.width})', (tester) async {
          final l = TrackingStrings(pt);
          final model = await _open(
            tester,
            size: size,
            scale: scale,
            pt: pt,
            dark: dark,
          );
          await _tap(tester, _field);

          expect(_row(l.text('Read')), findsOneWidget);
          expect(_row(l.text('Exercise')), findsWidgets);
          expect(_row(l.text('Book')), findsNothing);
          expect(_row(l.text('Gym')), findsNothing);
          final create = tester.getRect(_row(l.text('createTaskType')));
          final panel = tester.getRect(_panel);
          final field = tester.getRect(_field);
          final window = Offset.zero & size;
          expect(window.contains(panel.topLeft), isTrue);
          expect(panel.bottom, lessThanOrEqualTo(size.height));
          expect(panel.right, lessThanOrEqualTo(size.width));
          expect(panel.width, field.width);
          expect(panel.height, lessThanOrEqualTo(360));
          expect(create.bottom, lessThanOrEqualTo(panel.bottom));

          await _tap(tester, _row(l.text('Read')));
          expect(_type(model), 'General', reason: 'a heading only expands');
          await _tap(tester, _row(l.text('Book')));

          expect(_panel, findsNothing);
          expect(_type(model), 'Book');
          expect(
            find.textContaining('${l.text('Book')} · ${l.text('Read')}'),
            findsOneWidget,
          );

          await _tap(tester, _field);
          expect(_row(l.text('Book')), findsOneWidget);
          expect(_row(l.text('Gym')), findsNothing);
          expect(
            find.descendant(of: _panel, matching: find.byIcon(Icons.check)),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('the closed field is as high as the other fields', (
    tester,
  ) async {
    await _open(tester);
    final other = find.ancestor(
      of: find.text('Main progress metric'),
      matching: find.byType(InputDecorator),
    );
    expect(tester.getSize(_field).height, tester.getSize(other.first).height);
  });

  testWidgets('only types in use are listed among the hidden', (tester) async {
    final repository = TrackingPagesFake()
      ..types.addAll([
        _custom('Old', hidden: true),
        _custom('Mine', hidden: true),
      ]);
    final draft = TaskDraft.newTask(
      date: LocalDate(2026, 12, 27),
      newId: () => 'id',
    ).copyWith(tracking: TrackingSetup(type: repository.types.last));
    await _open(tester, repository: repository, draft: draft);
    await _tap(tester, _field);

    expect(_row('Mine'), findsOneWidget);
    expect(_row('Old'), findsNothing);
  });

  testWidgets('the keyboard alone chooses a type', (tester) async {
    final model = await _open(tester);
    Focus.of(
      tester.element(
        find.descendant(of: _field, matching: find.byType(InputDecorator)),
      ),
    ).requestFocus();
    await tester.pumpAndSettle();

    for (final opener in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await _key(tester, opener);
      expect(_focused(), 'General', reason: opener.keyLabel);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(_panel, findsNothing);
      expect(find.byType(TaskEditorSheet), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    }

    await _key(tester, LogicalKeyboardKey.enter);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focused(), 'Read');
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_row('Book'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.arrowLeft);
    expect(_row('Book'), findsNothing);
    await _key(tester, LogicalKeyboardKey.space);
    expect(_row('Book'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(_row('Book'), findsNothing);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focused(), 'Book');
    await _key(tester, LogicalKeyboardKey.enter);

    expect(_type(model), 'Book');
    expect(_panel, findsNothing);
    // Enter opens again, so the field has the keyboard back.
    await _key(tester, LogicalKeyboardKey.enter);
    expect(_focused(), 'Book');
    for (var i = 0; i < 20; i++) {
      await _key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(_focused(), 'Create task type');
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(_focused(), 'Creative');
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(find.byType(TypeEditorForm), findsOneWidget);
  });

  testWidgets('a tap outside closes only the tree', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'Read Dune');
    await _tap(tester, _field);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(_panel, findsNothing);
    expect(find.byType(TaskEditorSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(_panel, findsOneWidget);
  });

  testWidgets('the tree stays with its field when the editor scrolls', (
    tester,
  ) async {
    await _open(tester, size: const Size(1280, 800));
    await _tap(tester, _field);
    void expectAttached() => expect(
      tester.getRect(_panel).top == tester.getRect(_field).bottom + 4 ||
          tester.getRect(_panel).bottom == tester.getRect(_field).top - 4,
      isTrue,
      reason: '${tester.getRect(_panel)} and ${tester.getRect(_field)}',
    );
    expectAttached();
    final position = Scrollable.of(tester.element(_field)).position;
    final before = tester.getRect(_field).top;
    expect(position.pixels, greaterThanOrEqualTo(20));
    const delta = -20.0;

    // The wheel, away from the tree.
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getRect(_field).centerRight + const Offset(30, 0),
        scrollDelta: Offset(0, delta),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(_field).top, before - delta);
    if (_panel.evaluate().isNotEmpty) expectAttached();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tree fits a short window', (tester) async {
    await _open(tester, size: const Size(640, 300), scale: 2, pt: true);
    await _tap(tester, _field);

    final panel = tester.getRect(_panel);
    expect(panel.top, greaterThanOrEqualTo(0));
    expect(panel.bottom, lessThanOrEqualTo(300));
    expect(
      tester.getRect(_row('Criar tipo de tarefa')).bottom,
      lessThanOrEqualTo(panel.bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening scrolls to the current type', (tester) async {
    final repository = TrackingPagesFake()
      ..types.addAll([for (var i = 0; i < 20; i++) _custom('Extra $i')]);
    final draft = TaskDraft.newTask(
      date: LocalDate(2026, 12, 27),
      newId: () => 'id',
    ).copyWith(tracking: TrackingSetup(type: repository.types.last));
    await _open(tester, repository: repository, draft: draft);
    await _tap(tester, _field);

    expect(_focused(), 'Extra 19');
    final panel = tester.getRect(_panel);
    final row = tester.getRect(_row('Extra 19'));
    expect(row.top, greaterThanOrEqualTo(panel.top));
    expect(row.bottom, lessThanOrEqualTo(panel.bottom));
  });

  testWidgets('the field and the rows say what they are', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    SemanticsNode node(Finder finder) => tester.getSemantics(finder);
    final field = find.descendant(
      of: _field,
      matching: find.byType(InputDecorator),
    );
    expect(
      node(field),
      isSemantics(
        isButton: true,
        label: 'Task type',
        value: 'General',
        hasExpandedState: true,
        isExpanded: false,
      ),
    );
    await _tap(tester, _field);
    expect(node(field), isSemantics(isExpanded: true));
    expect(
      node(_row('Read')),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false),
    );
    expect(node(_row('Read')), isNot(isSemantics(isSelected: true)));
    expect(node(_row('General').last), isSemantics(isSelected: true));
    expect(node(_row('Study')), isNot(isSemantics(isSelected: true)));
    await _tap(tester, _row('Read'));
    expect(node(_row('Read')), isSemantics(isExpanded: true));
    handle.dispose();
  });

  testWidgets('the field waits while the editor saves', (tester) async {
    final saving = Completer<void>();
    final model = await _open(tester, saving: saving.future);
    final save = model.save();
    // The progress of saving never settles.
    await tester.pump();

    expect(
      tester
          .widget<InkWell>(
            find.descendant(of: _field, matching: find.byType(InkWell)),
          )
          .onTap,
      isNull,
    );
    saving.complete();
    await save;
  });

  testWidgets('a system Back closes only the tree', (tester) async {
    await _open(tester, size: const Size(390, 800), routed: true);
    await tester.enterText(find.byType(TextField).first, 'Read Dune');
    await _tap(tester, _field);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(_panel, findsNothing);
    expect(find.byType(TaskEditorSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('words stay whole with doubled text at 320 px', (tester) async {
    final draft = TaskDraft.newTask(
      date: LocalDate(2026, 12, 27),
      newId: () => 'id',
    ).copyWith(tracking: TrackingSetup(type: builtin('Gym')));
    await _open(
      tester,
      draft: draft,
      size: const Size(320, 640),
      scale: 2,
      pt: true,
    );
    void expectWhole(Finder finder, String word) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: finder, matching: find.byType(RichText)).first,
      );
      final start = paragraph.text.toPlainText().indexOf(word);
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: start + word.length),
          )
          .map((box) => box.top)
          .toSet();
      expect(lines, hasLength(1), reason: word);
    }

    final value = find.descendant(
      of: _field,
      matching: find.textContaining('Academia'),
    );
    expectWhole(value, 'Academia');
    expectWhole(value, 'Exercício');
    await _tap(tester, _field);
    expectWhole(_row('Academia'), 'Academia');
    expectWhole(_row('Calistenia'), 'Calistenia');
    expectWhole(_row('Exercício'), 'Exercício');
    expect(tester.takeException(), isNull);
  });

  /// The thumb of the tree's scrollbar.
  void expectThumb(WidgetTester tester, Object matcher) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: _panel,
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter,
        ),
      ),
    );
    expect(
      (Canvas canvas) => paint.foregroundPainter!.paint(
        canvas,
        tester.getSize(find.byWidget(paint)),
      ),
      matcher,
    );
  }

  testWidgets('a scrollbar shows that there is more', (tester) async {
    await _open(tester);
    await _tap(tester, _field);

    expectThumb(
      tester,
      paints..something((method, _) => '$method'.contains('drawR')),
    );
  }, variant: TargetPlatformVariant.all());

  testWidgets('no scrollbar thumb when the types fit', (tester) async {
    final repository = TrackingPagesFake()
      ..types.removeWhere((t) => t.id != generalTaskType().id);
    await _open(tester, repository: repository);
    await _tap(tester, _field);

    expectThumb(tester, paintsNothing);
  });

  testWidgets('a heading opened by hand is closed on reopening', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, _field);
    await _tap(tester, _row('Exercise'));
    expect(_row('Gym'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.escape);

    await _tap(tester, _field);

    expect(_row('Gym'), findsNothing);
  });

  group('creating a type', () {
    Future<void> create(WidgetTester tester, String text) async {
      await _tap(tester, _field);
      await _tap(tester, _row(text));
    }

    Future<void> save(WidgetTester tester, String name) async {
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TypeEditorForm),
              matching: find.byType(TextFormField),
            )
            .first,
        name,
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    }

    testWidgets('chooses it and keeps the draft', (tester) async {
      final model = await _open(tester);
      expect(find.text('Task types'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'Read Dune');
      await create(tester, 'Create task type');
      expect(_panel, findsNothing);
      expect(find.byType(TypeManagerView), findsNothing);

      await save(tester, 'Pottery');

      expect(find.byType(TypeEditorForm), findsNothing);
      expect(_type(model), 'Pottery');
      expect(model.state.draft.title, 'Read Dune');
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('canceled changes nothing', (tester) async {
      final repository = TrackingPagesFake();
      final count = repository.types.length;
      final model = await _open(tester, repository: repository, pt: true);
      await create(tester, 'Criar tipo de tarefa');

      await _tap(tester, find.byTooltip('Fechar').last);

      expect(find.byType(TypeEditorForm), findsNothing);
      expect(_type(model), 'General');
      expect(repository.types.length, count);
    });

    testWidgets('keeps the type of a saved task when declined', (tester) async {
      final repository = TrackingPagesFake();
      final model = await _open(
        tester,
        repository: repository,
        draft: TaskDraft.fromAggregate(homeTask('Algebra')),
      );
      await create(tester, 'Create task type');
      await save(tester, 'Pottery');

      expect(find.text('Change task type?'), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );

      expect(_type(model), 'General');
      expect(repository.types.map((t) => t.name), contains('Pottery'));
      await _tap(tester, _field);
      expect(_row('Pottery'), findsOneWidget);
    });

    for (final (pt, message) in [
      (false, 'Could not load your task types.'),
      (true, 'Não foi possível carregar os tipos de tarefa.'),
    ]) {
      testWidgets('chooses it once the types load ($message)', (tester) async {
        final repository = _Unreadable();
        final l = TrackingStrings(pt);
        final model = await _open(tester, repository: repository, pt: pt);
        await create(tester, l.text('createTaskType'));
        await tester.enterText(
          find
              .descendant(
                of: find.byType(TypeEditorForm),
                matching: find.byType(TextFormField),
              )
              .first,
          'Pottery',
        );
        repository.unreadable = true;
        await _tap(tester, find.widgetWithText(FilledButton, l.text('save')));

        expect(_type(model), 'General');
        expect(find.text(message), findsOneWidget);
        await _tap(tester, find.text(l.text('reload')));
        expect(_type(model), 'General');
        repository.unreadable = false;
        await _tap(tester, find.text(l.text('reload')));

        expect(_type(model), 'Pottery');
        expect(find.text(message), findsNothing);
      });
    }

    testWidgets('asks before the reload changes a saved task', (tester) async {
      final repository = _Unreadable();
      final model = await _open(
        tester,
        repository: repository,
        draft: TaskDraft.fromAggregate(homeTask('Algebra')),
      );
      await create(tester, 'Create task type');
      repository.unreadable = true;
      await save(tester, 'Pottery');
      repository.unreadable = false;
      await _tap(tester, find.text('Reload'));

      expect(find.text('Change task type?'), findsOneWidget);
      expect(_type(model), 'General');
      await _tap(tester, find.widgetWithText(FilledButton, 'Change type'));
      expect(_type(model), 'Pottery');
    });

    testWidgets('leaves a type picked before the reload', (tester) async {
      final repository = _Unreadable();
      final model = await _open(tester, repository: repository);
      await create(tester, 'Create task type');
      repository.unreadable = true;
      await save(tester, 'Pottery');
      await create(tester, 'Study');
      repository.unreadable = false;
      await _tap(tester, find.text('Reload'));

      expect(_type(model), 'Study');
    });

    testWidgets('is let go by picking the current type again', (tester) async {
      final repository = _Unreadable();
      final model = await _open(tester, repository: repository);
      await create(tester, 'Create task type');
      repository.unreadable = true;
      await save(tester, 'Pottery');
      await create(tester, 'General');
      repository.unreadable = false;
      await _tap(tester, find.text('Reload'));

      expect(_type(model), 'General');
    });

    testWidgets('is asked for once while the form opens', (tester) async {
      final opening = Completer<void>();
      var asked = 0;
      await _open(
        tester,
        opening: () {
          asked++;
          return opening.future;
        },
      );
      await create(tester, 'Create task type');
      await create(tester, 'Create task type');
      opening.complete();
      await tester.pumpAndSettle();

      expect(asked, 1);
      expect(find.byType(TypeEditorForm, skipOffstage: false), findsOneWidget);
      await _tap(tester, find.byTooltip('Close').last);
      // Asked for again once the form is gone.
      await create(tester, 'Create task type');
      expect(find.byType(TypeEditorForm), findsOneWidget);
    });

    testWidgets('keeps the finish date of the draft', (tester) async {
      final date = LocalDate(2027, 2, 1);
      final model = await _open(
        tester,
        draft: TaskDraft.newTask(
          date: LocalDate(2026, 12, 27),
          newId: () => 'id',
        ).copyWith(tracking: TrackingSetup(finishDate: date)),
      );
      await create(tester, 'Create task type');
      await save(tester, 'Pottery');

      expect(_type(model), 'Pottery');
      expect(model.state.draft.tracking.finishDate, date);
    });

    testWidgets('survives the editor going away meanwhile', (tester) async {
      final model = await _open(tester);
      await create(tester, 'Create task type');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      final editor = ModalRoute.of(
        tester.element(find.byType(TaskEditorSheet, skipOffstage: false)),
      )!;
      navigator.removeRoute(editor);
      await tester.pumpAndSettle();

      await save(tester, 'Pottery');

      expect(_type(model), 'General');
      expect(tester.takeException(), isNull);
    });
  });
}
