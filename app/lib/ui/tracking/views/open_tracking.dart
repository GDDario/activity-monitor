import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/focus/views/open_focus.dart';
import 'package:app/ui/progress/widgets/task_goals_section.dart';
import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/activity_log_view.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';
import 'package:app/ui/tracking/views/type_manager_view.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

Future<void> openTypeManager(BuildContext context, WidgetRef ref) async {
  try {
    final model = await _prepare(
      context,
      ref,
      TrackingStrings.of(context)
          .tr('Loading task types…', 'Carregando tipos de tarefa…'),
      (m) => m.loadTypes(),
    );
    try {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TypeManagerView(model: model),
      );
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) _unavailable(context);
  }
}

Future<void> openTaskTracking(
  BuildContext context,
  WidgetRef ref,
  String id, {
  VoidCallback? onEdit,
  TaskAggregate? aggregate,
}) async {
  try {
    final model = await _prepare(
      context,
      ref,
      TrackingStrings.of(context)
          .tr('Loading task details…', 'Carregando detalhes da tarefa…'),
      (m) => m.load(id),
    );
    try {
      if (!context.mounted) return;
      if (model.detail == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(TrackingStrings.of(context).error(model.failure)),
          ),
        );
        return;
      }
      final actions = ref.read(taskActionsViewModelProvider);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => TaskTrackingView(
          model: model,
          onEdit: onEdit,
          aggregate: aggregate,
          goals: TaskGoalsSection(taskId: TaskId(id)),
          // Focus is offered for any unfinished task: linked to the
          // occurrence when opened from a card, else to the task (REQ-GOL-049).
          onFocus:
              model.detail!.setup.finished ||
                  (aggregate != null && aggregate.occurrence.completed)
              ? null
              : () {
                  if (!context.mounted) return;
                  if (aggregate != null) {
                    openFocus(context, ref, aggregate: aggregate);
                  } else {
                    openFocus(
                      context,
                      ref,
                      task: (id: id, title: model.detail!.title),
                    );
                  }
                },
          completionAction: aggregate == null
              ? null
              : TextButton(
                  onPressed: () async {
                    await actions.perform(
                      aggregate.occurrence.completed
                          ? TaskAction.reopen
                          : TaskAction.complete,
                      aggregate,
                    );
                    if (dialogContext.mounted && actions.failure == null) {
                      Navigator.pop(dialogContext);
                    } else if (dialogContext.mounted &&
                        actions.failure != null) {
                      await showDialog<void>(
                        context: dialogContext,
                        builder: (c) => AlertDialog(
                          content: Text(
                            TaskLocalizations.of(c).failure(actions.failure!),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: Text(TrackingStrings.of(c).text('close')),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                  child: Text(
                    TaskLocalizations.of(context).text(
                      aggregate.occurrence.completed ? 'reopen' : 'markDone',
                    ),
                  ),
                ),
        ),
      );
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            TrackingStrings.of(context).error('storageUnavailable'),
          ),
        ),
      );
    }
  }
}

/// Opens the editor of the log [logId] of a focus session: the log holding its
/// focus time, or, when no focus time ran yet, a new log with that id
/// (REQ-GOL-013).
Future<void> openFocusLog(
  BuildContext context,
  WidgetRef ref,
  String taskId,
  String logId,
) async {
  try {
    final model = await _prepare(
      context,
      ref,
      TrackingStrings.of(context)
          .tr('Loading activity log…', 'Carregando registro de atividade…'),
      (m) => m.load(taskId),
    );
    try {
      if (!context.mounted) return;
      if (model.detail == null) {
        _unavailable(context);
        return;
      }
      final editor = LogEditorModel(
        model,
        original: model.detail!.logs.where((l) => l.id == logId).firstOrNull,
        id: logId,
      );
      try {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ActivityLogView(model: editor),
        );
      } finally {
        editor.dispose();
      }
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) _unavailable(context);
  }
}

Future<void> openFinishedTasks(BuildContext context, WidgetRef ref) async {
  try {
    final model = await _prepare(
      context,
      ref,
      TrackingStrings.of(context)
          .tr('Loading finished tasks…', 'Carregando tarefas finalizadas…'),
      (m) => m.loadFinished(),
    );
    try {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => ListenableBuilder(
          listenable: model,
          builder: (c, _) {
            final l = TrackingStrings.of(c);
            return TrackingSurface(
              title: l.text('finished'),
              onClose: () => Navigator.pop(c),
              child: Column(
                children: [
                  if (model.failure != null) Text(l.error(model.failure)),
                  if (model.finished.isEmpty)
                    Text(
                      l.tr('No finished tasks.', 'Nenhuma tarefa finalizada.'),
                    ),
                  for (final task in model.finished)
                    ListTile(
                      title: Text(task.title),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await openTaskTracking(c, ref, task.id);
                        await model.loadFinished();
                      },
                    ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) _unavailable(context);
  }
}

/// Creates a tracking model and runs [load] on it, with inline status when slow.
Future<TrackingViewModel> _prepare(
  BuildContext context,
  WidgetRef ref,
  String label,
  Future<void> Function(TrackingViewModel) load,
) => whileLoading(context, label, () async {
  final model = await ref.read(trackingFactoryProvider)();
  try {
    await load(model);
  } catch (_) {
    model.dispose();
    rethrow;
  }
  return model;
});

void _unavailable(BuildContext context) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(TrackingStrings.of(context).error('storageUnavailable')),
      ),
    );
  }
}
