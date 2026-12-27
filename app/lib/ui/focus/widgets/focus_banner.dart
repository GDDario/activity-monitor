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
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        l.inFocusAt(session.interval),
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
    );
  });
}

/// REQ-FOC-007: Today's way back into the current session on compact windows.
class FocusBanner extends StatelessWidget {
  const FocusBanner({super.key});

  @override
  Widget build(BuildContext context) => _WithSession((
    context,
    model,
    session,
    title,
    open,
  ) {
    final l = FocusStrings.of(context), theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final ink = palette.onContainerAction;
    final background = palette.dark
        ? palette.primaryContainer
        : palette.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${l.inFocus} · ${l.interval(session.interval).toUpperCase()}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: ink,
                        ),
                      ),
                      Text(
                        FocusStrings.clock(model.remaining),
                        style: theme.textTheme.displayLarge?.copyWith(
                          fontSize: 38,
                          height: 1.2,
                          color: ink,
                        ),
                      ),
                      Text(
                        '$title · ${l.openSession}',
                        style: theme.textTheme.bodySmall?.copyWith(color: ink),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: palette.dark
                      ? palette.surface
                      : palette.primarySoft,
                  child: Icon(Icons.play_arrow_rounded, color: palette.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  });
}
