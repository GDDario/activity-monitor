import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';
import 'package:app/ui/tracking/widgets/task_type_select.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

import '../helpers/fake_goal_sources.dart';
import '../helpers/home_fixture.dart';
import '../helpers/profile_ready.dart';
import 'dialog_app.dart';

class _Tracking extends TrackingRepository {
  _Tracking() : super(const TrackingDatabase('unused'));
}

/// The question is the title, over what happens, between two named choices.
void _expectQuestion(
  WidgetTester tester,
  String title,
  String body,
  String cancel,
  String action,
) {
  final dialog = find.byType(AlertDialog);
  for (final text in [title, body, cancel, action]) {
    expect(
      find.descendant(of: dialog, matching: find.text(text)),
      findsOneWidget,
    );
  }
  expect(
    find.widgetWithText(FilledButton, action),
    findsOneWidget,
    reason: 'the main choice',
  );
  final box = tester.getSize(
    find.descendant(of: dialog, matching: find.byType(Material)).first,
  );
  expect(box.width, lessThanOrEqualTo(420));
  expect(tester.takeException(), isNull);
}

TaskEditorViewModel _editor(TaskDraft draft, {List<TaskType>? types}) {
  final model = TaskEditorViewModel(
    draft: draft,
    newId: () => 'new',
    validate: (_) => {},
    save: (_) async => throw StateError('unused'),
    loadTypes: types == null ? null : () async => types,
  );
  addTearDown(model.dispose);
  return model;
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('discarding a task draft names what is lost at $scale', (
      tester,
    ) async {
      final model = _editor(
        TaskDraft.newTask(date: LocalDate(2026, 12, 26), newId: () => 'id'),
      );
      await pumpOpener(
        tester,
        (context, _) => TaskEditorSheet.show(context, model),
        size: const Size(840, 600),
        scale: scale,
      );
      await tester.enterText(find.byType(TextField).first, 'Read');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      _expectQuestion(
        tester,
        'Discard changes?',
        'Your unsaved task changes will be lost.',
        'Keep editing',
        'Discard changes',
      );
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Read'), findsOneWidget);
    });
  }

  testWidgets('discarding tracking changes names what is lost', (tester) async {
    bool? answer;
    await pumpOpener(
      tester,
      (context, _) async =>
          answer = await confirmTrackingDiscard(context, true),
    );

    _expectQuestion(
      tester,
      'Discard unsaved changes?',
      'Your unsaved changes will be lost.',
      'Keep editing',
      'Discard',
    );
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('deleting a goal says so on its button', (tester) async {
    final goals = FakeGoals()..goals.add(testGoal('weekly'));
    await pumpOpener(
      tester,
      (context, ref) => openGoalDetails(context, ref, GoalId('weekly')),
      overrides: [
        goalCalculatorProvider.overrideWithValue(calculateInline),
        ...profileReadyOverrides(),
        taskClockProvider.overrideWithValue(() => DateTime.utc(2027, 1, 20)),
        goalRepositoryProvider.overrideWith((ref) async => goals),
        trackingRepositoryProvider.overrideWith((ref) async => FakeLogs()),
        taskRepositoryProvider.overrideWith((ref) async => FakeCompletions()),
      ],
    );
    final delete = find.widgetWithText(TextButton, 'Delete');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();

    _expectQuestion(
      tester,
      'Delete "weekly"?',
      'The goal, its targets and breaks are removed. Recorded activity and '
          'tasks are not changed.',
      'Cancel',
      'Delete goal',
    );
  });

  group('task details', () {
    Future<void> open(WidgetTester tester) async {
      final book = builtinTaskTypes().firstWhere((t) => t.icon == 'book');
      final repository = _Tracking();
      addTearDown(repository.dispose);
      final model = TrackingViewModel(
        repository,
        newId: () => 'new',
        clock: () => DateTime(2026, 11, 19, 12),
      );
      addTearDown(model.dispose);
      model.detail = TrackingDetail(
        id: 'book',
        title: 'Read Dune',
        revision: 0,
        setup: TrackingSetup(type: book),
        logs: [
          ActivityLog(
            id: 'log',
            taskId: 'book',
            recordedAt: DateTime(2026, 11, 18, 10),
            type: book,
            values: {'currentPage': 60},
          ),
        ],
      );
      await pumpOpener(
        tester,
        (context, _) => showDialog<void>(
          context: context,
          builder: (_) => TaskTrackingView(model: model),
        ),
      );
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('deleting an activity says what goes', (tester) async {
      await open(tester);
      await tap(tester, find.byTooltip('Delete'));

      _expectQuestion(
        tester,
        'Delete this activity?',
        'This session is removed from the task’s history.',
        'Cancel',
        'Delete activity',
      );
    });

    testWidgets('finishing asks about finishing', (tester) async {
      await open(tester);
      await tap(tester, find.text('Finish task'));

      _expectQuestion(
        tester,
        'Finish this task?',
        'Your activity history will be preserved. This changes future '
            'occurrences.',
        'Cancel',
        'Finish task',
      );
    });
  });

  testWidgets('changing the type of a saved task says so', (tester) async {
    final types = builtinTaskTypes();
    final model = _editor(
      TaskDraft.fromAggregate(homeTask('Algebra')),
      types: types,
    );
    await model.refreshTypes();
    await pumpOpener(
      tester,
      (context, _) => TaskEditorSheet.show(context, model),
    );
    for (final finder in [
      find.byType(TaskTypeSelect),
      find.text('Read'),
      find.text('Book'),
    ]) {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    _expectQuestion(
      tester,
      'Change task type?',
      'Future entries will use the new fields. Previous logs and setup values '
          'will remain in history.',
      'Cancel',
      'Change type',
    );
  });
}
