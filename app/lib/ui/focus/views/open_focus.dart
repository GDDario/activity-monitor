import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

/// Opens the focus screen, starting a session for the occurrence of
/// [aggregate], or for [task] alone (REQ-GOL-049), when given.
Future<void> openFocus(
  BuildContext context, {
  TaskAggregate? aggregate,
  ({String id, String title})? task,
}) async {
  final model = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(focusViewModelProvider);
  Future<bool> begin({bool replace = false}) => whileLoading(
    context,
    FocusStrings.of(context).starting,
    () => aggregate != null
        ? model.begin(aggregate, replace: replace)
        : model.beginTask(task!.id, task.title, replace: replace),
  );
  Future<void>? restoration;
  if (aggregate == null && task == null) {
    restoration = model.load();
  } else if (!await begin()) {
    if (!context.mounted) return;
    if (model.failure == null) {
      final l = FocusStrings.of(context);
      final replace = await confirm(
        context,
        title: l.replaceTitle,
        body: l.replaceBody,
        cancel: l.keep,
        action: l.replace,
        filled: false,
      );
      if (!replace || !context.mounted) return;
      await begin(replace: true);
    }
    if (model.failure case final code?) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(FocusStrings.of(context).failure(code))),
        );
      }
      return;
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (route) => Consumer(
        builder: (route, ref, _) {
          final focus = FocusView(
            model: model,
            onRecord: () async {
              final session = model.session;
              if (session == null) return;
              await openFocusLog(route, ref, session.taskId, session.logId);
              await model.refreshLog();
            },
          );
          if (restoration == null) return focus;
          return FutureBuilder<void>(
            future: restoration,
            builder: (context, state) => Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: LoadingRegion(
                loading: state.connectionState == ConnectionState.waiting,
                label: FocusStrings.of(context).loadingSession,
                placeholder: const SafeArea(
                  child: Center(child: EmptyRing(size: 232)),
                ),
                child: focus,
              ),
            ),
          );
        },
      ),
    ),
  );
  await model.leave();
  if (model.failure case final code? when context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(FocusStrings.of(context).failure(code))),
    );
  }
}
