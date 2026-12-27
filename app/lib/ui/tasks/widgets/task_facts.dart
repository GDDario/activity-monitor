import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/widgets/named_values.dart';
import 'package:app/ui/tasks/task_localizations.dart';

String taskTimeOfDay(BuildContext context, int minute) =>
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);

String taskCadenceLabel(BuildContext context, Task task) =>
    TaskLocalizations.of(context).text(switch (task.schedule.cadence) {
      TaskCadence.oneTime => 'oneTime',
      TaskCadence.daily => 'daily',
      TaskCadence.weekly => 'weekly',
    });

/// Names and values of what a task is: cadence, companions, priority and tags.
class TaskFacts extends StatelessWidget {
  const TaskFacts({super.key, required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final l = TaskLocalizations.of(context);
    return NamedValues(
      values: [
        (l.text('repeats'), taskCadenceLabel(context, task)),
        (
          l.text('companions'),
          task.participants.isEmpty
              ? l.text('justYou')
              : task.participants.map((p) => p.name).join(', '),
        ),
        (l.text('priority'), l.text(task.priority.name)),
        if (task.tags.isNotEmpty)
          (l.text('tags'), task.tags.map((t) => '#${t.name.value}').join(', ')),
      ],
    );
  }
}
