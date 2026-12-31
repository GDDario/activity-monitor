import 'package:flutter/material.dart';
import 'package:app/ui/focus/widgets/focus_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';

enum AppDestination {
  today('/', 'Today', Icons.wb_sunny_outlined),
  people('/people', 'People', Icons.group_outlined),
  calendar('/calendar', 'Calendar', Icons.calendar_month_outlined),
  progress('/progress', 'Progress', Icons.insights_outlined),
  profile('/profile', 'Profile', Icons.person_outline);

  const AppDestination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;

  String localizedLabel(BuildContext context) {
    if (Localizations.localeOf(context).languageCode != 'pt') return label;
    return switch (this) {
      AppDestination.today => 'Hoje',
      AppDestination.people => 'Pessoas',
      AppDestination.calendar => 'Calendário',
      AppDestination.progress => 'Progresso',
      AppDestination.profile => 'Perfil',
    };
  }
}

class ApplicationShell extends ConsumerWidget {
  const ApplicationShell({
    super.key,
    required this.destination,
    required this.child,
    this.floatingActionButton,
  });

  static const _wideLayoutBreakpoint = 840.0;

  final AppDestination destination;
  final Widget child;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= _wideLayoutBreakpoint;
        return Scaffold(
          // The tools use the shell's context, which outlives the drawer.
          drawer: _NavigationDrawer(
            destination: destination,
            onTaskTypes: () => openTypeManager(context, ref),
            onFinishedTasks: () => openFinishedTasks(context, ref),
          ),
          floatingActionButton: floatingActionButton,
          body: SafeArea(
            child: Row(
              children: [
                if (isWide) _SideNavigation(destination: destination),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Column(
                        children: [
                          const FocusBanner(),
                          Expanded(child: child),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: isWide
              ? null
              : _BottomNavigation(destination: destination),
        );
      },
    );
  }
}

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return BottomAppBar(
      color: palette.surface,
      elevation: 0,
      height: 60 + MediaQuery.textScalerOf(context).scale(20),
      padding: const EdgeInsets.symmetric(horizontal: ActivitySpace.xs),
      child: Row(
        children: [
          for (final item in [
            AppDestination.today,
            AppDestination.calendar,
            AppDestination.progress,
          ])
            Expanded(
              child: Semantics(
                selected: destination == item,
                child: TextButton(
                  onPressed: () => context.go(item.path),
                  style: TextButton.styleFrom(
                    textStyle: Theme.of(context).textTheme.labelMedium,
                    foregroundColor: destination == item
                        ? palette.primary
                        : palette.mutedInk,
                    padding: const EdgeInsets.all(ActivitySpace.xs),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: ActivitySpace.lg,
                          vertical: ActivitySpace.xs,
                        ),
                        decoration: BoxDecoration(
                          color: destination == item
                              ? palette.selectedBadge
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(item.icon),
                      ),
                      // Shrinks rather than breaking a word on narrow
                      // windows with enlarged text.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(item.localizedLabel(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavigationDrawer extends StatelessWidget {
  const _NavigationDrawer({
    required this.destination,
    required this.onTaskTypes,
    required this.onFinishedTasks,
  });

  final AppDestination destination;
  final VoidCallback onTaskTypes, onFinishedTasks;

  @override
  Widget build(BuildContext context) {
    return NavigationDrawer(
      selectedIndex: destination.index,
      onDestinationSelected: (index) {
        Scaffold.of(context).closeDrawer();
        if (AppDestination.values[index] != destination) {
          _navigateTo(context, index);
        }
      },
      children: [
        const _DrawerIdentity(),
        for (final item in AppDestination.values)
          NavigationDrawerDestination(
            icon: Icon(item.icon),
            // The destination row does not constrain its label itself.
            label: Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(item.localizedLabel(context)),
              ),
            ),
          ),
        const Divider(indent: 28, endIndent: 28, height: 24),
        for (final (label, icon, open) in [
          (TrackingStrings.of(context).text('types'), Icons.tune, onTaskTypes),
          (
            TrackingStrings.of(context).text('finished'),
            Icons.flag_outlined,
            onFinishedTasks,
          ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              shape: const StadiumBorder(),
              leading: Icon(icon),
              title: Text(label, style: Theme.of(context).textTheme.labelLarge),
              onTap: () {
                Scaffold.of(context).closeDrawer();
                open();
              },
            ),
          ),
      ],
    );
  }
}

class _DrawerIdentity extends ConsumerWidget {
  const _DrawerIdentity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(profileSessionProvider);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final profile = session.state.profile;
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 20, 16),
          child: Row(
            children: [
              ExcludeSemantics(
                child: ProfileImage(
                  name: profile?.name.value ?? '',
                  image: profile?.avatar,
                  radius: 24,
                ),
              ),
              const SizedBox(width: ActivitySpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (profile != null)
                      Text(
                        profile.name.value,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: ActivityPalette.of(context).primary,
                        ),
                      ),
                    Text('Activity Monitor', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SideNavigation extends StatelessWidget {
  const _SideNavigation({required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      selectedIndex: destination.index,
      labelType: NavigationRailLabelType.all,
      scrollable: true,
      onDestinationSelected: (index) => _navigateTo(context, index),
      leading: Padding(
        padding: const EdgeInsets.all(ActivitySpace.md),
        child: CircleAvatar(
          backgroundColor: ActivityPalette.of(context).primarySoft,
          child: Icon(
            Icons.spa_outlined,
            color: ActivityPalette.of(context).primary,
          ),
        ),
      ),
      destinations: [
        for (final destination in AppDestination.values)
          NavigationRailDestination(
            icon: Icon(destination.icon),
            label: Text(destination.localizedLabel(context)),
          ),
      ],
    );
  }
}

void _navigateTo(BuildContext context, int index) {
  context.go(AppDestination.values[index].path);
}
