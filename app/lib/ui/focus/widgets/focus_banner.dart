import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/views/open_focus.dart';

/// REQ-FOC-007: Today's way back into the current session.
class FocusBanner extends ConsumerWidget {
  const FocusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(focusViewModelProvider);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final session = model.session, aggregate = model.aggregate;
        if (session == null || aggregate == null) {
          return const SizedBox.shrink();
        }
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
              onTap: () => openFocus(context, ref),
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
                            '${aggregate.task.title.value} · ${l.openSession}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ink,
                            ),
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
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: palette.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
