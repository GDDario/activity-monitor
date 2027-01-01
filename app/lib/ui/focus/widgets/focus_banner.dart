import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';
import 'package:app/ui/focus/views/open_focus.dart';

/// Builds [card] while a focus session exists.
class _WithSession extends ConsumerWidget {
  const _WithSession(this.card);

  final Widget Function(
    BuildContext context,
    FocusViewModel model,
    FocusSession session,
    String title,
    VoidCallback open,
  )
  card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(focusViewModelProvider);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final session = model.session, title = model.title;
        if (session == null || title == null) {
          return const SizedBox.shrink();
        }
        return card(context, model, session, title, () => openFocus(context));
      },
    );
  }
}

/// REQ-DSK-005: the sidebar's way back into the current session.
class FocusSidebarCard extends StatelessWidget {
  const FocusSidebarCard({super.key});

  @override
  Widget build(BuildContext context) => _WithSession((
    context,
    model,
    session,
    title,
    open,
  ) {
    final l = FocusStrings.of(context), theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final ink = palette.onContainerAction;
    return Material(
      color: palette.primaryContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text(
                            l.phaseAt(session.phase, session.interval),
                            style: theme.labelMedium?.copyWith(color: ink),
                          ),
                          Text(
                            FocusStrings.clock(model.remaining),
                            style: theme.headlineMedium?.copyWith(color: ink),
                          ),
                        ],
                      ),
                      Tooltip(
                        message: title,
                        excludeFromSemantics: true,
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.bodySmall?.copyWith(color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _ToggleButton(model: model, session: session),
          ),
        ],
      ),
    );
  });
}

/// Starts, pauses or resumes the session without leaving the screen.
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({required this.model, required this.session});

  final FocusViewModel model;
  final FocusSession session;

  @override
  Widget build(BuildContext context) {
    final l = FocusStrings.of(context);
    return IconButton(
      tooltip: l.action(session),
      icon: Icon(
        session.isRunning ? Icons.pause_circle_filled : Icons.play_circle_fill,
        color: ActivityPalette.of(context).onContainerAction,
        size: 32,
      ),
      onPressed: () async {
        await model.toggle();
        if (context.mounted && model.failure != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.failure(model.failure!))));
        }
      },
    );
  }
}

/// REQ-FOC-007: the current session above every destination on compact windows.
class FocusBanner extends StatelessWidget {
  const FocusBanner({super.key});

  @override
  Widget build(BuildContext context) =>
      _WithSession((context, model, session, title, open) {
        final l = FocusStrings.of(context), theme = Theme.of(context).textTheme;
        final palette = ActivityPalette.of(context);
        final ink = palette.onContainerAction;
        return Material(
          color: palette.dark ? palette.primaryContainer : palette.primary,
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: l.openSession,
                  child: InkWell(
                    onTap: open,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.titleSmall?.copyWith(color: ink),
                          ),
                          Text(
                            [
                              FocusStrings.clock(model.remaining),
                              l.label(session.phase),
                              l.status(session),
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.labelMedium?.copyWith(color: ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _ToggleButton(model: model, session: session),
              const SizedBox(width: 8),
            ],
          ),
        );
      });
}
