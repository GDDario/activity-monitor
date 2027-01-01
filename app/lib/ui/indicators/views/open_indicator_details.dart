import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/indicators/view_models/indicator_detail_view_model.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';
import 'package:app/ui/indicators/views/indicator_detail_view.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/tasks/views/open_task_editor.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

/// Opens what is behind [indicator], narrowed to the task type [typeId] when
/// given, and completes when it is closed.
Future<void> openIndicatorDetails(
  BuildContext context,
  WidgetRef ref,
  IndicatorsViewModel panels,
  Indicator indicator, {
  String? typeId,
}) async {
  if (indicator.measure == IndicatorMeasure.goal) {
    return openGoalDetails(context, ref, GoalId(indicator.source.id!));
  }
  final model = IndicatorDetailViewModel(
    panels,
    indicatorId: indicator.id,
    typeId: typeId,
  );
  try {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Consumer(
        builder: (_, ref, _) => IndicatorDetailView(
          model: model,
          onOpenTask: (taskId, occurrence) => openIndicatorTask(
            dialogContext,
            ref,
            taskId,
            occurrence: occurrence,
          ),
          onOpenGoal: (id) => openGoalDetails(dialogContext, ref, id),
        ),
      ),
    );
  } finally {
    model.dispose();
  }
}

/// Opens the details of a task, for the occurrence of a row when there is one.
Future<void> openIndicatorTask(
  BuildContext context,
  WidgetRef ref,
  String taskId, {
  IndicatorOccurrenceRow? occurrence,
}) async {
  TaskAggregate? aggregate;
  if (occurrence != null) {
    // As when its day is opened: a day never opened gets its occurrence.
    final day = await ref.read(ensureTaskRangeProvider)(
      LocalDateRange(occurrence.date, occurrence.date),
    );
    aggregate = day.value
        ?.where(
          (entry) =>
              entry.task.id.value == taskId &&
              entry.occurrence.scheduledDate == occurrence.scheduledDate,
        )
        .firstOrNull;
    if (!context.mounted) return;
  }
  final opened = aggregate;
  await openTaskTracking(
    context,
    ref,
    taskId,
    aggregate: opened,
    onEdit: opened == null
        ? null
        : (context) => openTaskEditor(
            context,
            TaskEditorRequest(
              date: opened.occurrence.effectiveDate,
              taskId: opened.task.id,
              occurrenceId: opened.occurrence.id,
            ),
          ),
  );
}
