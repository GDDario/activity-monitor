import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/views/focus_view.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

/// Opens the focus screen, starting a session for [aggregate] when given.
Future<void> openFocus(
  BuildContext context,
  WidgetRef ref, {
  TaskAggregate? aggregate,
}) async {
  final model = ref.read(focusViewModelProvider);
  if (aggregate == null) {
    await model.load();
  } else if (!await model.begin(aggregate)) {
    if (!context.mounted) return;
    if (model.failure == null) {
      final l = FocusStrings.of(context);
      final replace = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l.replaceTitle),
          content: Text(l.replaceBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l.keep),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.replace),
            ),
          ],
        ),
      );
      if (replace != true) return;
      await model.begin(aggregate, replace: true);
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
        builder: (route, ref, _) => FocusView(
          model: model,
          onRecord: () {
            final id = model.session?.taskId;
            if (id != null) openTaskTracking(route, ref, id);
          },
        ),
      ),
    ),
  );
}
