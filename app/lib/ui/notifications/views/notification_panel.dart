import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/app/dependencies/notification_dependencies.dart';
import 'package:app/domain/models/task_reminder.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/notifications/notification_localizations.dart';
import 'package:app/ui/notifications/view_models/notification_view_model.dart';

/// Opens the notifications: a bottom sheet, or on wide windows a popover under
/// [context], which is then the button that opens it.
Future<void> showNotifications(BuildContext context) => isWideWindow(context)
    ? _showPopover(context)
    : showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 600),
        builder: (c) => const _NotificationLoader(),
      );

const _popoverWidth = 400.0;

Future<void> _showPopover(BuildContext context) {
  final button = context.findRenderObject()! as RenderBox;
  final anchor =
      button.localToGlobal(
        Offset.zero,
        ancestor: Navigator.of(
          context,
          rootNavigator: true,
        ).overlay!.context.findRenderObject(),
      ) &
      button.size;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    pageBuilder: (context, _, _) {
      final window = MediaQuery.sizeOf(context);
      final palette = ActivityPalette.of(context);
      const double margin = ActivitySpace.md;
      final left = (anchor.right - _popoverWidth).clamp(
        margin,
        max<double>(margin, window.width - _popoverWidth - margin),
      );
      // A tall header leaves the popover enough room by overlapping it.
      final top = min<double>(
        anchor.bottom + 8,
        max(margin, window.height - 320),
      );
      return Padding(
        padding: EdgeInsets.only(left: left, top: top, bottom: margin),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: _popoverWidth,
            child: Material(
              color: palette.surface,
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: palette.border),
              ),
              child: Theme(
                data: wideDialogTheme(Theme.of(context)),
                child: const _NotificationLoader(),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _NotificationLoader extends ConsumerWidget {
  const _NotificationLoader();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = NotificationLocalizations.of(context);
    final state = ref.watch(notificationViewModelProvider);
    return LoadingRegion(
      loading: state.isLoading && !state.hasValue,
      label: l.text('loading'),
      placeholder: Padding(
        padding: const EdgeInsets.all(32),
        child: LoadingStatus(text: l.text('loading')),
      ),
      child: state.when(
        data: (m) => NotificationPanel(model: m),
        loading: () => const SizedBox.shrink(),
        error: (_, _) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.text('unavailable')),
              TextButton(
                onPressed: () => ref.invalidate(notificationViewModelProvider),
                child: Text(l.text('retry')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationPanel extends StatelessWidget {
  const NotificationPanel({super.key, required this.model});
  final NotificationViewModel model;
  @override
  Widget build(BuildContext context) {
    final l = NotificationLocalizations.of(context), theme = Theme.of(context);
    final popover = isWideWindow(context);
    final stacked =
        MediaQuery.sizeOf(context).width < 500 &&
        MediaQuery.textScalerOf(context).scale(14) > 20;
    final close = IconButton(
      tooltip: l.text('close'),
      onPressed: () => Navigator.of(context).maybePop(),
      icon: const Icon(Icons.close),
    );
    final heading = Text(
      l.text('title'),
      style: stacked
          ? theme.textTheme.headlineSmall
          : theme.textTheme.headlineMedium,
    );
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final s = model.snapshot;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: SingleChildScrollView(
            padding: popover
                ? const EdgeInsets.fromLTRB(28, 16, 28, 24)
                : EdgeInsets.fromLTRB(
                    24,
                    8,
                    24,
                    24 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stacked) ...[
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: close,
                  ),
                  heading,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: heading),
                      close,
                    ],
                  ),
                Text(l.text('intro')),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.text('enable')),
                  subtitle: Text(l.text('enabledHelp')),
                  value: s?.enabled ?? false,
                  onChanged:
                      model.busy ||
                          s == null ||
                          s.availability == ReminderAvailability.unsupported
                      ? null
                      : model.enable,
                ),
                const SizedBox(height: 16),
                LoadingRegion(
                  loading: model.busy || s == null,
                  label: l.text('loading'),
                  placeholder: LoadingStatus(text: l.text('loading')),
                  child: const SizedBox.shrink(),
                ),
                if (s != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(l.status(s.availability)),
                  ),
                  if (s.availability == ReminderAvailability.ready) ...[
                    const SizedBox(height: 8),
                    Text(l.text(s.precise ? 'precise' : 'approximate')),
                    if (!s.precise)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: model.busy
                              ? null
                              : () => model.refresh(timing: true),
                          child: Text(l.text('timing')),
                        ),
                      ),
                    const SizedBox(height: 24),
                    Text(
                      l.text('upcoming'),
                      style: popover
                          ? theme.textTheme.labelLarge
                          : theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (s.queued.isEmpty) Text(l.text('empty')),
                    for (final r in s.queued)
                      if (popover)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: ActivityPalette.of(context).border,
                              ),
                            ),
                          ),
                          child: _Reminder(r),
                        )
                      else
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: _Reminder(r),
                          ),
                        ),
                  ],
                  if (s.enabled &&
                      s.availability == ReminderAvailability.denied)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton(
                        onPressed: model.busy
                            ? null
                            : () => model.refresh(request: true),
                        child: Text(l.text('permission')),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                Text(l.text('horizon'), style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: model.busy ? null : () => model.refresh(),
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    l.text(
                      s?.availability == ReminderAvailability.unavailable
                          ? 'retry'
                          : 'refresh',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Reminder extends StatelessWidget {
  const _Reminder(this.reminder);
  final TaskReminder reminder;
  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final at = reminder.fireAt.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(reminder.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '${localizations.formatFullDate(at)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(at))}',
        ),
      ],
    );
  }
}
