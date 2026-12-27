import 'package:material_ui/material_ui.dart';

import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';

import 'task_undo_banner.dart';

/// The Undo feedback of wide windows: a bounded bar at the bottom center of
/// [child] (REQ-DSK-022). A list under it ends with [inset] of padding, so that
/// its last row can be scrolled above the bar.
class UndoBarOverlay extends StatelessWidget {
  const UndoBarOverlay({super.key, required this.actions, required this.child});
  final TaskActionsViewModel actions;
  final Widget child;

  static const maxWidth = 520.0;

  static double inset(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(96);

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: TaskUndoBanner(model: actions),
          ),
        ),
      ),
    ],
  );
}
