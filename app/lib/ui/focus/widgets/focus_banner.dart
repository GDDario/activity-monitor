import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/views/open_focus.dart';

/// Shared controls for the one persisted focus session.
class FocusBanner extends ConsumerWidget {
  const FocusBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(focusViewModelProvider);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final session = model.session, title = model.title;
        if (session == null || title == null) return const SizedBox.shrink();
        final l = FocusStrings.of(context),
            palette = ActivityPalette.of(context);
        final ink = palette.onContainerAction;
        return Material(
          color: palette.primaryContainer,
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: l.openSession,
                  child: InkWell(
                    onTap: () => openFocus(context, ref),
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
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(color: ink),
                          ),
                          Text(
                            [
                              FocusStrings.clock(model.remaining),
                              l.label(session.phase),
                              l.status(session),
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l.action(session),
                icon: Icon(
                  session.isRunning
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill,
                  color: ink,
                  size: 32,
                ),
                onPressed: () async {
                  await model.toggle();
                  if (context.mounted && model.failure != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l.failure(model.failure!))),
                    );
                  }
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
        );
      },
    );
  }
}
