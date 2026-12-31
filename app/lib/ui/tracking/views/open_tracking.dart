import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/task_id.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/lasting_context.dart';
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

/// Marks the windows where the form of a new type is being opened.
final _openingCreator = Expando<bool>();

/// Opens only the form of a new task type. Returns the id of the saved type, or
/// null when canceled or already asked for.
Future<String?> openTypeCreator(BuildContext context, WidgetRef ref) async {
  final lasting = lastingContext(context);
  if (_openingCreator[lasting] ?? false) return null;
  _openingCreator[lasting] = true;
  try {
    final model = await ref.read(trackingFactoryProvider)();
    try {
      if (!context.mounted) return null;
      return await showTypeEditor(context, model);
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) _unavailable(context);
    return null;
  } finally {
    _openingCreator[lasting] = null;
  }
}

/// Marks the windows where task details are being opened, so that asking twice
/// opens them once.
final _openingDetails = Expando<bool>();

/// Opens the details of the task [id]. [onEdit] gets a context that is still
/// there when what opened them is not.
Future<void> openTaskTracking(
  BuildContext context,
  WidgetRef ref,
  String id, {
  void Function(BuildContext context)? onEdit,
  TaskAggregate? aggregate,
}) async {
  final lasting = lastingContext(context);
  if (_openingDetails[lasting] ?? false) return;
  _openingDetails[lasting] = true;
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
      model
        ..occurrence = aggregate
        ..readOccurrence = ref.read(reloadOccurrenceProvider);
      final actions = ref.read(taskActionsViewModelProvider);
      TaskTrackingView view([TaskDetailsPage? page]) {
        final aggregate = model.occurrence;
        return TaskTrackingView(
          model: model,
          page: page,
          onEdit: onEdit == null ? null : () => onEdit(lasting),
          aggregate: aggregate,
          goals: TaskGoalsSection(taskId: TaskId(id)),
          // Focus is offered for any unfinished task: linked to the occurrence
          // when opened from a card, else to the task (REQ-GOL-049).
          onFocus:
              model.detail!.setup.finished ||
                  (aggregate != null && aggregate.occurrence.completed)
              ? null
              : () => openFocus(
                  lasting,
                  aggregate: aggregate,
                  task: aggregate == null
                      ? (id: id, title: model.detail!.title)
                      : null,
                ),
          completion: aggregate == null
              ? null
              : _completion(lasting, actions, aggregate),
        );
      }

      if (!isWideWindow(context)) {
        final closed = showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => view(),
        );
        _openingDetails[lasting] = null;
        await closed;
        return;
      }
      // REQ-DSK-015: a page, over any dialog the task was opened from.
      final destination = _destinationOf(context);
      final closed = Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (pageContext) => Consumer(
            builder: (_, ref, _) {
              // The page covers what else would show a change made elsewhere.
              ref.listen(
                taskChangesProvider,
                (_, change) =>
                    change.whenData((_) => unawaited(model.refresh())),
              );
              return ListenableBuilder(
                listenable: model,
                builder: (_, _) => view((
                  destination: destination,
                  leave: () =>
                      Navigator.of(pageContext)
                          .popUntil((route) => route.isFirst),
                )),
              );
            },
          ),
        ),
      );
      _openingDetails[lasting] = null;
      await closed;
    } finally {
      model.dispose();
    }
  } catch (_) {
    if (context.mounted) _unavailable(context);
  } finally {
    _openingDetails[lasting] = null;
  }
}

/// Reopens the finished task [id] for a pane that is gone, saying so if that
/// fails.
Future<void> reopenTask(BuildContext context, String id) async {
  String? failure;
  try {
    final model = await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(trackingFactoryProvider)();
    try {
      await model.load(id);
      if (model.detail != null) await model.lifecycle(finish: false);
      failure = model.failure;
    } finally {
      model.dispose();
    }
  } catch (_) {
    failure = 'storageUnavailable';
  }
  if (failure == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(TrackingStrings.of(context).error(failure))),
  );
}

/// The destination the person is on, which the page keeps marked.
AppDestination _destinationOf(BuildContext context) {
  final path = GoRouter.maybeOf(context)
      ?.routerDelegate
      .currentConfiguration
      .uri
      .path;
  return AppDestination.values.firstWhere(
    (destination) => destination.path == path,
    orElse: () => AppDestination.today,
  );
}

TaskDetailsCompletion _completion(
  BuildContext context,
  TaskActionsViewModel actions,
  TaskAggregate aggregate,
) {
  final completed = aggregate.occurrence.completed;
  return (
    label: TaskLocalizations.of(context)
        .text(completed ? 'reopen' : 'markDone'),
    run: (details) async {
      await actions.perform(
        completed ? TaskAction.reopen : TaskAction.complete,
        aggregate,
      );
      if (!details.mounted) return;
      if (actions.failure == null) {
        if (ModalRoute.of(details)?.isCurrent ?? true) Navigator.pop(details);
        return;
      }
      await showDialog<void>(
        context: details,
        builder: (c) => AlertDialog(
          content: Text(TaskLocalizations.of(c).failure(actions.failure!)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(TrackingStrings.of(c).text('close')),
            ),
          ],
        ),
      );
    },
  );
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
