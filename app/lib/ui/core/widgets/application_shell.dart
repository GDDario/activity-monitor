import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/desktop_header.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/focus/widgets/focus_banner.dart';

export 'package:app/ui/core/widgets/desktop_header.dart' show PrimaryAction;

enum AppDestination {
  today('/', 'Today', Icons.wb_sunny_outlined),
  people('/people', 'People', Icons.group_outlined),
  calendar('/calendar', 'Calendar', Icons.calendar_month_outlined),
  progress('/progress', 'Progress', Icons.insights_outlined),
  indicators('/indicators', 'Indicators', Icons.dashboard_outlined),
  profile('/profile', 'Profile', Icons.person_outline),
  // Compact windows open these two from the drawer, as dialogs.
  taskTypes('/task-types', 'Task types', Icons.tune),
  finishedTasks('/finished-tasks', 'Finished tasks', Icons.flag_outlined);

  const AppDestination(this.path, this.label, this.icon);

  /// The destinations of the compact drawer and bottom bar, in order.
  static const compact = [
    today,
    people,
    calendar,
    progress,
    indicators,
    profile,
  ];
  static const bottom = [today, calendar, progress];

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
      AppDestination.indicators => 'Indicadores',
      AppDestination.profile => 'Perfil',
      AppDestination.taskTypes => 'Tipos de tarefa',
      AppDestination.finishedTasks => 'Tarefas finalizadas',
    };
  }
}

class ApplicationShell extends ConsumerStatefulWidget {
  const ApplicationShell({
    super.key,
    required this.destination,
    required this.child,
    this.floatingActionButton,
    this.title,
    this.phrase,
    this.headerActions = const [],
    this.primaryAction,
    this.fillsBody = false,
    this.leading,
    this.leave,
  });

  final AppDestination destination;
  final Widget child;

  /// Compact windows only.
  final Widget? floatingActionButton;

  /// The wide header; the title defaults to the destination's name.
  final String? title, phrase;
  final List<Widget> headerActions;
  final PrimaryAction? primaryAction;

  /// Whether the wide body takes the whole area under the header instead of a
  /// centered readable column.
  final bool fillsBody;

  /// The way back of a page pushed over a destination; wide windows only.
  final Widget? leading;

  /// Set on such a page: removes it before the sidebar goes anywhere.
  final VoidCallback? leave;

  @override
  ConsumerState<ApplicationShell> createState() => _ApplicationShellState();
}

class _ApplicationShellState extends ConsumerState<ApplicationShell> {
  // The tools use the shell's context, which outlives the drawer.
  List<SidebarEntry> _tools(BuildContext context) {
    final l = TrackingStrings.of(context);
    return [
      (
        label: l.text('types'),
        icon: Icons.tune,
        selected: false,
        onTap: () => openTypeManager(context, ref),
      ),
      (
        label: l.text('finished'),
        icon: Icons.flag_outlined,
        selected: false,
        onTap: () => openFinishedTasks(context, ref),
      ),
    ];
  }

  SidebarEntry _entry(BuildContext context, AppDestination item) => (
    label: item.localizedLabel(context),
    icon: item.icon,
    selected: item == widget.destination,
    onTap: () {
      widget.leave?.call();
      context.go(item.path);
    },
  );

  void _createNew() {
    // A pushed page is not a destination, so it has nothing to create.
    if (widget.leave == null && (ModalRoute.of(context)?.isCurrent ?? true)) {
      widget.primaryAction?.onPressed?.call();
    }
  }

  // One tree for both layouts, where only what surrounds the body comes and
  // goes: the body keeps its state while the window crosses the threshold.
  // Moving it with a GlobalKey instead breaks its semantics under a dialog.
  @override
  Widget build(BuildContext context) {
    final wide = isWideWindow(context);
    final macOS = defaultTargetPlatform == TargetPlatform.macOS;
    return CallbackShortcuts(
      bindings: {
        if (wide)
          SingleActivator(
            LogicalKeyboardKey.keyN,
            control: !macOS,
            meta: macOS,
            includeRepeats: false,
          ): _createNew,
      },
      // A scope, so that leaving a text field keeps the focus inside the shell
      // and the shortcut alive.
      child: FocusScope(
        autofocus: true,
        child: FocusTraversalGroup(
          // Wide: the sidebar, then the header, then the body.
          policy: wide
              ? OrderedTraversalPolicy()
              : ReadingOrderTraversalPolicy(),
          child: Scaffold(
            drawer: wide
                ? null
                : _NavigationDrawer(
                    destination: widget.destination,
                    tools: _tools(context),
                  ),
            floatingActionButton: wide ? null : widget.floatingActionButton,
            bottomNavigationBar: wide
                ? null
                : _BottomNavigation(destination: widget.destination),
            body: SafeArea(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide) _region(1, _sidebar(context)),
                  Expanded(
                    key: const ValueKey('content'),
                    child: LayoutBuilder(
                      builder: (context, constraints) => Column(
                        children: [
                          if (wide)
                            _region(2, _header(context, constraints.maxHeight))
                          else
                            const FocusBanner(),
                          Expanded(
                            key: const ValueKey('body'),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: wide && widget.fillsBody
                                    ? const BoxConstraints.expand()
                                    : const BoxConstraints(maxWidth: 1120),
                                child: widget.child,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Keeps the focus inside [child] until all of it was visited.
  Widget _region(double order, Widget child) => FocusTraversalOrder(
    order: NumericFocusOrder(order),
    child: FocusTraversalGroup(child: child),
  );

  Widget _sidebar(BuildContext context) => DesktopSidebar(
    destinations: [
      for (final item in [
        AppDestination.today,
        AppDestination.calendar,
        AppDestination.progress,
        AppDestination.indicators,
        AppDestination.people,
      ])
        _entry(context, item),
    ],
    tools: [
      _entry(context, AppDestination.taskTypes),
      _entry(context, AppDestination.finishedTasks),
    ],
    profile: _entry(context, AppDestination.profile),
  );

  // Scrolls only where enlarged text would otherwise leave no room for the
  // body.
  Widget _header(BuildContext context, double height) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: max(0, height - 80)),
    child: SingleChildScrollView(
      primary: false,
      child: DesktopHeader(
        title: widget.title ?? widget.destination.localizedLabel(context),
        phrase: widget.phrase,
        actions: widget.headerActions,
        primaryAction: widget.primaryAction,
        leading: widget.leading,
      ),
    ),
  );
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
          for (final item in AppDestination.bottom)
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
  const _NavigationDrawer({required this.destination, required this.tools});

  final AppDestination destination;
  final List<SidebarEntry> tools;

  @override
  Widget build(BuildContext context) {
    return NavigationDrawer(
      selectedIndex: AppDestination.compact.contains(destination)
          ? AppDestination.compact.indexOf(destination)
          : null,
      onDestinationSelected: (index) {
        Scaffold.of(context).closeDrawer();
        if (AppDestination.compact[index] != destination) {
          context.go(AppDestination.compact[index].path);
        }
      },
      children: [
        const _DrawerIdentity(),
        for (final item in AppDestination.compact)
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
        for (final tool in tools)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              shape: const StadiumBorder(),
              leading: Icon(tool.icon),
              title: Text(
                tool.label,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              onTap: () {
                Scaffold.of(context).closeDrawer();
                tool.onTap();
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
