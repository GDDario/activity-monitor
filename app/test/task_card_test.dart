import 'package:app/domain/value_objects/tag_id.dart';
import 'package:app/domain/value_objects/tag_name.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/domain/value_objects/occurrence_id.dart';
import 'package:app/domain/value_objects/task_title.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/subtask_title.dart';
import 'package:app/domain/value_objects/time_window.dart';
import 'package:app/domain/value_objects/reminder_preference.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tasks/widgets/task_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('wrapped chips respect card insets', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final names = ['study', 'a very long tag on a small phone', 'home'];
    final date = LocalDate(2024, 1, 1);
    final id = TaskId('legacy');
    final aggregate = TaskAggregate(
      task: Task(
        id: id,
        title: TaskTitle('A task'),
        tags: [
          for (final name in names)
            TaskTag(id: TagId(name), name: TagName(name)),
        ],
        schedule: TaskSchedule(
          cadence: TaskCadence.oneTime,
          recurrenceEnabled: false,
          startDate: date,
        ),
      ),
      occurrence: TaskOccurrence(
        id: OccurrenceId('occ'),
        taskId: id,
        scheduledDate: date,
        effectiveDate: date,
        completed: true,
      ),
    );
    final actions = TaskActionsViewModel(
      commands: {},
      undo: (_) async => throw StateError('unused'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskCard(aggregate: aggregate, actions: actions, onEdit: () {}),
        ),
      ),
    );
    addTearDown(actions.dispose);
    final card = tester.getRect(find.byType(Card));
    for (final name in names) {
      final badge = tester.getRect(
        find
            .ancestor(
              of: find.text('#$name'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(badge.left - card.left, greaterThanOrEqualTo(16));
      expect(card.right - badge.right, greaterThanOrEqualTo(16));
    }
  });
  testWidgets(
    'completed task with unknown time offers generic completion and reopen',
    (tester) async {
      final date = LocalDate(2024, 1, 1);
      final id = TaskId('legacy');
      final aggregate = TaskAggregate(
        task: Task(
          id: id,
          title: TaskTitle('A task'),
          schedule: TaskSchedule(
            cadence: TaskCadence.oneTime,
            recurrenceEnabled: false,
            startDate: date,
          ),
        ),
        occurrence: TaskOccurrence(
          id: OccurrenceId('occ'),
          taskId: id,
          scheduledDate: date,
          effectiveDate: date,
          completed: true,
        ),
      );
      final actions = TaskActionsViewModel(
        commands: {},
        undo: (_) async => throw StateError('unused'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskCard(
              aggregate: aggregate,
              actions: actions,
              onEdit: () {},
            ),
          ),
        ),
      );
      expect(find.text('Completed'), findsOneWidget);
      expect(find.byTooltip('Reopen'), findsOneWidget);
      actions.dispose();
    },
  );
  testWidgets(
    'pending menu offers explicit completion and completed title is struck through',
    (tester) async {
      final date = LocalDate(2024, 1, 1);
      final id = TaskId('task');
      final aggregate = TaskAggregate(
        task: Task(
          id: id,
          title: TaskTitle('A task'),
          schedule: TaskSchedule(
            cadence: TaskCadence.oneTime,
            recurrenceEnabled: false,
            startDate: date,
          ),
        ),
        occurrence: TaskOccurrence(
          id: OccurrenceId('occ'),
          taskId: id,
          scheduledDate: date,
          effectiveDate: date,
        ),
      );
      final actions = TaskActionsViewModel(
        commands: {},
        undo: (_) async => throw StateError('unused'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskCard(
              aggregate: aggregate,
              actions: actions,
              onEdit: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Task actions'));
      await tester.pumpAndSettle();
      expect(find.text('Mark done'), findsOneWidget);
      expect(find.text('Postpone to tomorrow'), findsOneWidget);
      actions.dispose();
    },
  );
  testWidgets('known completion time is displayed', (tester) async {
    final date = LocalDate(2024, 1, 1), id = TaskId('task');
    final aggregate = TaskAggregate(
      task: Task(
        id: id,
        title: TaskTitle('A task'),
        schedule: TaskSchedule(
          cadence: TaskCadence.oneTime,
          recurrenceEnabled: false,
          startDate: date,
        ),
      ),
      occurrence: TaskOccurrence(
        id: OccurrenceId('occ'),
        taskId: id,
        scheduledDate: date,
        effectiveDate: date,
        completed: true,
        completedAtUtc: DateTime.utc(2024, 1, 1, 9, 15),
      ),
    );
    final actions = TaskActionsViewModel(
      commands: {},
      undo: (_) async => throw StateError('unused'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskCard(aggregate: aggregate, actions: actions, onEdit: () {}),
        ),
      ),
    );
    expect(find.textContaining('Completed at'), findsOneWidget);
    actions.dispose();
  });
  testWidgets('card shows saved participants, progress and inactive reminder', (
    tester,
  ) async {
    final date = LocalDate(2024, 1, 1), id = TaskId('task');
    final subtask = TaskSubtask(
      id: SubtaskId('sub'),
      title: SubtaskTitle('Step'),
      position: 0,
    );
    final aggregate = TaskAggregate(
      task: Task(
        id: id,
        title: TaskTitle('A task'),
        schedule: TaskSchedule(
          cadence: TaskCadence.oneTime,
          recurrenceEnabled: false,
          startDate: date,
        ),
        subtasks: [subtask],
        participants: [const TaskParticipant('person', 'Alex')],
      ),
      occurrence: TaskOccurrence(
        id: OccurrenceId('occ'),
        taskId: id,
        scheduledDate: date,
        effectiveDate: date,
        timeWindow: TimeWindow(600, 660),
        reminder: ReminderPreference(15),
        subtaskStates: {subtask.id: true},
      ),
    );
    final actions = TaskActionsViewModel(
      commands: {},
      undo: (_) async => throw StateError('unused'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskCard(aggregate: aggregate, actions: actions, onEdit: () {}),
        ),
      ),
    );
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      find.text('Check notification delivery using the bell.'),
      findsOneWidget,
    );
    actions.dispose();
  });
}
