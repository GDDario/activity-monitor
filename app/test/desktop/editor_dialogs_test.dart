import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/people/view_models/people_view_model.dart';
import 'package:app/ui/people/views/person_editor_sheet.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/type_manager_view.dart';
import 'package:app/ui/tracking/view_models/tracking_form_model.dart';
import 'package:app/ui/tracking/widgets/tracking_fields_form.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/person.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/fake_people_repository.dart';
import '../helpers/profile_ready.dart';
import 'dialog_app.dart';
import 'fonts.dart';

TaskEditorViewModel _taskModel() {
  var id = 0;
  return TaskEditorViewModel(
    draft: TaskDraft.newTask(
      date: LocalDate(2026, 12, 26),
      newId: () => '${id++}',
    ),
    newId: () => '${id++}',
    validate: (_) => {},
    save: (_) async => throw StateError('unused'),
  );
}

Future<TaskEditorViewModel> _openTask(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  double scale = 1,
}) async {
  final model = _taskModel();
  addTearDown(model.dispose);
  await pumpOpener(
    tester,
    (context, _) => TaskEditorSheet.show(context, model),
    size: size,
    scale: scale,
  );
  return model;
}

Future<void> _choose(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Cancel and the main action sit inside the window, side by side at its
/// right.
void _expectFooter(WidgetTester tester, String main) {
  final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
  final action = tester.getRect(find.widgetWithText(FilledButton, main));
  final window = tester.view.physicalSize;
  expect(cancel.right, lessThan(action.left));
  expect(cancel.center.dy, closeTo(action.center.dy, 2));
  expect(action.bottom, lessThanOrEqualTo(window.height));
  expect(action.center.dx, greaterThan(window.width / 2));
}

void main() {
  // What fits a menu depends on the width of the text.
  setUpAll(loadAppFonts);

  for (final size in [const Size(1280, 720), const Size(840, 600)]) {
    testWidgets('the task editor has two columns at ${size.width}', (
      tester,
    ) async {
      await _openTask(tester, size: size);

      final title = tester.getRect(
        find.widgetWithText(TextField, 'Task title'),
      );
      final cadence = tester.getRect(find.text('Cadence frequency'));
      expect(cadence.left, greaterThan(title.right));
      expect(cadence.top, lessThan(size.height / 2));
      _expectFooter(tester, 'Create task');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the task editor is 860 wide at 1280', (tester) async {
    await _openTask(tester);

    final dialog = find
        .ancestor(
          of: find.text('Cadence frequency'),
          matching: find.byType(Material),
        )
        .last;
    expect(tester.getSize(dialog).width, 860);
  });

  testWidgets('the task editor has one column with doubled text', (
    tester,
  ) async {
    await _openTask(tester, scale: 2);

    final title = tester.getRect(find.widgetWithText(TextField, 'Task title'));
    final cadence = tester.getRect(find.text('Cadence frequency'));
    expect(cadence.top, greaterThan(title.bottom));
    _expectFooter(tester, 'Create task');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a task draft survives crossing the wide threshold', (
    tester,
  ) async {
    final model = await _openTask(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Task title'),
      'Read Dune',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Description / Notes (optional)'),
      'Slowly',
    );
    await tester.ensureVisible(find.text('Add subtask'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add subtask'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Subtask title'),
      'Chapter one',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Tag name'),
      'half typed',
    );

    for (final size in [const Size(600, 720), const Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();

      expect(find.text('Read Dune'), findsOneWidget);
      expect(find.text('Slowly'), findsOneWidget);
      expect(find.text('Chapter one'), findsOneWidget);
      expect(find.text('half typed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    expect(model.state.draft.title, 'Read Dune');
    expect(model.state.draft.subtasks.single.title, 'Chapter one');
  });

  testWidgets('cadence and priority are segmented controls', (tester) async {
    final model = await _openTask(tester);

    for (final name in ['cadence', 'priority']) {
      expect(find.byKey(ValueKey('$name-toggle')), findsOneWidget);
    }
    expect(find.byType(ChoiceChip), findsNothing);
    await _choose(tester, find.text('Weekly'));
    await _choose(tester, find.byKey(const ValueKey('priority-high')));
    expect(model.state.draft.cadence, TaskCadence.weekly);
    expect(model.state.draft.priority, TaskPriority.high);
  });

  testWidgets('short type fields sit side by side', (tester) async {
    await pumpOpener(
      tester,
      (context, _) => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: SizedBox(
            width: 464,
            child: TrackingFieldsForm(
              model: TrackingFormModel(
                type: builtinTaskTypes().singleWhere((t) => t.icon == 'book'),
                scope: FieldScope.setup,
              ),
              sideBySide: true,
            ),
          ),
        ),
      ),
    );

    final total = tester.getRect(
      find.ancestor(
        of: find.textContaining('Total pages'),
        matching: find.byType(TextFormField),
      ),
    );
    final start = tester.getRect(
      find.ancestor(
        of: find.textContaining('Starting page'),
        matching: find.byType(TextFormField),
      ),
    );
    expect(start.top, total.top);
    expect(start.left, greaterThan(total.right));
  });

  group('goal editor', () {
    Future<void> open(WidgetTester tester, {Size? size}) => pumpOpener(
      tester,
      (context, ref) => openGoalEditor(context, ref),
      size: size ?? const Size(1280, 720),
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => DateTime.utc(2027, 1, 20)),
        goalRepositoryProvider.overrideWith((ref) async => FakeGoals()),
        trackingRepositoryProvider.overrideWith((ref) async => FakeLogs()),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
      ],
    );

    for (final size in [const Size(1280, 720), const Size(840, 600)]) {
      testWidgets('has two columns at ${size.width}', (tester) async {
        await open(tester, size: size);

        final tasks = tester.getRect(
          find.widgetWithText(OutlinedButton, 'Create a task'),
        );
        final measure = tester.getRect(find.byKey(const ValueKey('measure')));
        final title = tester.getRect(find.widgetWithText(TextField, 'Title'));
        expect(measure.left, greaterThan(tasks.right));
        expect(title.left, measure.left);
        expect(measure.top, lessThan(size.height / 2));
        _expectFooter(tester, 'Save');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('menus have the normal field height and time shares a row', (
      tester,
    ) async {
      await open(tester);

      for (final menu in ['measure', 'cadence']) {
        expect(tester.getSize(find.byKey(ValueKey(menu))).height, 48);
      }
      final hours = tester.getRect(find.widgetWithText(TextFormField, 'Hours'));
      final minutes = tester.getRect(
        find.widgetWithText(TextFormField, 'Minutes'),
      );
      expect(minutes.top, hours.top);
      expect(minutes.left, greaterThan(hours.right));
    });

    testWidgets('keeps the draft across the wide threshold', (tester) async {
      await open(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Read more',
      );

      for (final size in [const Size(600, 720), const Size(1280, 720)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.text('Read more'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  testWidgets('a wide tracking frame is as tall as its content', (
    tester,
  ) async {
    var closed = 0;
    await pumpOpener(
      tester,
      (context, _) => showDialog<void>(
        context: context,
        builder: (_) => TrackingSurface(
          title: 'Record',
          maxWidth: 560,
          onClose: () => closed++,
          footer: FilledButton(onPressed: () {}, child: const Text('Save')),
          child: const SizedBox(height: 100, child: Text('body')),
        ),
      ),
    );

    final frame = tester.getSize(
      find
          .ancestor(of: find.text('body'), matching: find.byType(Material))
          .first,
    );
    expect(frame.width, 560);
    expect(frame.height, lessThan(400));
    _expectFooter(tester, 'Save');
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    expect(closed, 1);
  });

  testWidgets('the person editor is a 520 dialog on wide', (tester) async {
    final people = FakePeopleRepository(PeopleSnapshot(people: const []));
    addTearDown(people.dispose);
    final model = PersonEditorViewModel(
      people,
      PersonDraft(id: 'p', name: '', role: '', categories: {}),
    );
    addTearDown(model.dispose);
    await pumpOpener(
      tester,
      (context, _) => PersonEditorSheet.show(context, model),
    );

    expect(find.byType(BottomSheet), findsNothing);
    final frame = find
        .ancestor(
          of: find.byKey(const ValueKey('person-name')),
          matching: find.byType(Material),
        )
        .last;
    expect(tester.getSize(find.byType(Dialog)), const Size(1280, 720));
    expect(tester.getSize(frame).width, 520);
    _expectFooter(tester, 'Save person');

    await tester.enterText(find.byKey(const ValueKey('person-name')), 'Ana');
    tester.view.physicalSize = const Size(600, 720);
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('a new field is titled as such on wide', (tester) async {
    final model = TrackingViewModel(
      _Tracking(),
      newId: () => 'new',
      clock: () => DateTime(2026, 12, 26),
    );
    addTearDown(model.dispose);
    await pumpOpener(
      tester,
      (context, _) => showDialog<void>(
        context: context,
        builder: (_) => TypeManagerView(model: model),
      ),
    );
    await tester.tap(find.text('Create type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add field'));
    await tester.pumpAndSettle();

    expect(find.text('Add field'), findsNWidgets(2));
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
  });
}

class _Tracking extends TrackingRepository {
  _Tracking() : super(const TrackingDatabase('unused'));
}
