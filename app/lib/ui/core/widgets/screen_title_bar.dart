import 'package:material_ui/material_ui.dart';

import 'package:go_router/go_router.dart';
import 'package:app/ui/notifications/views/notification_panel.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/widgets/application_shell.dart';

class ScreenTitleBar extends StatelessWidget {
  const ScreenTitleBar({
    super.key,
    required this.title,
    required this.phrase,
    this.titleStyle,
    this.action,
  });

  final String title;
  final String phrase;
  final TextStyle? titleStyle;

  /// A destination action beside the shortcuts.
  final Widget? action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _layout(context, constraints.maxWidth),
  );

  // Stacks on the width actually available, so the title is never squeezed
  // between the controls.
  Widget _layout(BuildContext context, double width) {
    final textTheme = Theme.of(context).textTheme;
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    final stacked =
        width < 300 ||
        width < 568 && MediaQuery.textScalerOf(context).scale(14) > 20;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          phrase,
          style: textTheme.labelMedium?.copyWith(
            color: ActivityPalette.of(context).mutedInk,
          ),
        ),
        Text(
          title,
          style: (titleStyle ?? textTheme.headlineMedium)?.copyWith(
            color: ActivityPalette.of(context).primary,
          ),
        ),
      ],
    );
    final controls = <Widget>[
      if (Scaffold.maybeOf(context)?.hasDrawer ?? false)
        IconButton(
          tooltip: pt ? 'Abrir menu' : 'Open menu',
          onPressed: () => Scaffold.of(context).openDrawer(),
          icon: const Icon(Icons.menu),
        ),
      if (!stacked) const SizedBox(width: ActivitySpace.xs),
      if (!stacked) Expanded(child: heading),
      if (stacked) const Spacer(),
      ?action,
      IconButton(
        tooltip: pt ? 'Abrir notificações' : 'Open notifications',
        onPressed: () => showNotifications(context),
        icon: const Icon(Icons.notifications_none_outlined),
      ),
      ProfileAvatar(onTap: () => context.go(AppDestination.profile.path)),
    ];
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: controls),
              const SizedBox(height: ActivitySpace.sm),
              heading,
            ],
          )
        : Row(children: controls);
  }
}
