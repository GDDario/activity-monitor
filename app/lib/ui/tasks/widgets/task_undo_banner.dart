import 'package:material_ui/material_ui.dart';

import 'package:app/ui/tasks/task_localizations.dart';
import 'package:app/ui/tasks/view_models/task_actions_view_model.dart';

class TaskUndoBanner extends StatelessWidget {
  const TaskUndoBanner({super.key, required this.model});
  final TaskActionsViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final accessible = MediaQuery.accessibleNavigationOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) model.setAccessibleNavigation(accessible);
      });
      final localizations = TaskLocalizations.of(context);
      final message = model.failure != null
          ? localizations.failure(model.failure!)
          : model.messageKey == null
          ? null
          : localizations.text(model.messageKey!);
      if (message == null) return const SizedBox.shrink();
      return UndoFeedbackBanner(
        message: message,
        undoLabel: localizations.text('undo'),
        remainingSeconds: model.canUndo ? model.remainingSeconds : null,
        onUndo: model.canUndo && !model.isUndoPending
            ? () => model.undoLatest(sequence: model.undoSequence)
            : null,
        onFocusChange: model.setFocused,
      );
    },
  );
}

class UndoFeedbackBanner extends StatelessWidget {
  const UndoFeedbackBanner({
    super.key,
    required this.message,
    required this.undoLabel,
    this.remainingSeconds,
    this.onUndo,
    this.onFocusChange,
    this.undoFocus,
  });

  final String message, undoLabel;
  final int? remainingSeconds;
  final VoidCallback? onUndo;
  final ValueChanged<bool>? onFocusChange;
  final FocusNode? undoFocus;

  @override
  Widget build(BuildContext context) {
    final copy = Text(
      message,
      style: const TextStyle(color: Color(0xffeff1ed)),
    );
    final recovery = <Widget>[
      if (remainingSeconds != null) ...[
        Text(
          '${remainingSeconds}s',
          style: const TextStyle(color: Color(0xffc1c9c1)),
        ),
        TextButton(
          focusNode: undoFocus,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xffa2d1b5),
            disabledForegroundColor: const Color(0xffc1c9c1),
            minimumSize: const Size(48, 48),
          ),
          onPressed: onUndo,
          child: Text(undoLabel),
        ),
      ],
    ];
    return Focus(
      onFocusChange: onFocusChange,
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: const Color(0xff2e312f),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 360 &&
                    MediaQuery.textScalerOf(context).scale(14) > 20) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      copy,
                      if (recovery.isNotEmpty)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: recovery,
                        ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: copy),
                    ...recovery,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
