import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/notifications/views/notification_panel.dart';

/// The main create action of a destination.
class PrimaryAction {
  const PrimaryAction({
    required this.label,
    required this.onPressed,
    this.icon = Icons.add,
    this.showsShortcut = false,
  });

  final String label;

  /// Creating is unavailable while this is `null`.
  final VoidCallback? onPressed;
  final IconData icon;

  /// Whether the button names the keyboard shortcut that runs it.
  final bool showsShortcut;
}

/// The one header row of a wide destination.
class DesktopHeader extends StatelessWidget {
  const DesktopHeader({
    super.key,
    required this.title,
    this.phrase,
    this.actions = const [],
    this.primaryAction,
    this.leading,
  });

  /// The way back of a page, before the title.
  final Widget? leading;
  final String title;
  final String? phrase;

  /// Controls shown before the notifications button.
  final List<Widget> actions;
  final PrimaryAction? primaryAction;

  Widget _titles(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          // Already large, and capped like an app bar title so that the
          // header leaves room for the content.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.34,
            // A long title is cut after two lines; the pointer and assistive
            // technology still get all of it.
            child: Tooltip(
              message: title,
              excludeFromSemantics: true,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.headlineLarge?.copyWith(color: palette.primary),
              ),
            ),
          ),
        ),
        if (phrase case final phrase?)
          Text(
            phrase,
            style: theme.bodyMedium?.copyWith(color: palette.subtleText),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(leading == null ? 32 : 20, 20, 32, 20),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      // The controls move under the title when they do not fit beside it.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ActivitySpace.md,
        runSpacing: 12,
        children: [
          if (leading case final leading?)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: ActivitySpace.sm,
              children: [
                leading,
                Flexible(child: _titles(context)),
              ],
            )
          else
            _titles(context),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: ActivitySpace.md,
            runSpacing: ActivitySpace.sm,
            children: [
              ...actions,
              _NotificationBell(
                tooltip: pt ? 'Abrir notificações' : 'Open notifications',
              ),
              if (primaryAction case final action?)
                _PrimaryButton(action: action),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens the notifications and takes the focus back when they close.
class _NotificationBell extends StatefulWidget {
  const _NotificationBell({required this.tooltip});

  final String tooltip;

  @override
  State<_NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<_NotificationBell> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    focusNode: _focus,
    tooltip: widget.tooltip,
    onPressed: () async {
      await showNotifications(context);
      if (mounted) _focus.requestFocus();
    },
    icon: const Icon(Icons.notifications_none_outlined),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.action});

  final PrimaryAction action;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return FilledButton(
      onPressed: action.onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: ActivitySpace.sm,
        children: [
          Icon(action.icon, size: 20),
          Flexible(child: Text(action.label)),
          if (action.showsShortcut)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: ActivitySpace.sm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: palette.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                defaultTargetPlatform == TargetPlatform.macOS
                    ? '⌘ N'
                    : 'Ctrl N',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: palette.onPrimary),
              ),
            ),
        ],
      ),
    );
  }
}
