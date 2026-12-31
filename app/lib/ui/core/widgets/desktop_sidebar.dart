import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/living_mark.dart';
import 'package:app/ui/focus/widgets/focus_banner.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';

/// One entry of the sidebar.
typedef SidebarEntry = ({
  String label,
  IconData icon,
  bool selected,
  VoidCallback onTap,
});

/// The permanent navigation of wide windows.
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.destinations,
    required this.tools,
    required this.profile,
  });

  static const width = 232.0;

  final List<SidebarEntry> destinations, tools;
  final SidebarEntry profile;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        border: Border(right: BorderSide(color: palette.border)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          // Scrolls when the window is too short for every entry.
          builder: (context, constraints) => SingleChildScrollView(
            primary: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 24, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: ActivitySpace.xs,
                      children: [
                        const _Mark(),
                        for (final entry in destinations) _Entry(entry),
                        const Divider(indent: 12, endIndent: 12, height: 17),
                        for (final entry in tools) _Entry(entry),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: ActivitySpace.sm,
                      children: [
                        const SizedBox(),
                        const FocusSidebarCard(),
                        _ProfileEntry(profile),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Row(
        spacing: 10,
        children: [
          LivingMark(
            color: palette.dark ? palette.primary : palette.primaryContainer,
          ),
          Expanded(
            child: Text(
              'Activity Monitor',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: palette.primary),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row whose active state shows in its weight as well as its color.
class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.leading, required this.label});

  final SidebarEntry entry;
  final Widget leading, label;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final radius = BorderRadius.circular(10);
    // Large text takes the room around it, so that a long word stays whole.
    final tight = MediaQuery.textScalerOf(context).scale(14) > 21;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: entry.selected,
        child: Material(
          color: entry.selected ? palette.selectedBadge : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: entry.onTap,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tight ? 6 : 12,
                  vertical: ActivitySpace.xs,
                ),
                child: Row(
                  spacing: tight ? 8 : 12,
                  children: [
                    ExcludeSemantics(child: leading),
                    Expanded(child: label),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Text _label(BuildContext context, SidebarEntry entry) {
  final palette = ActivityPalette.of(context);
  return Text(
    entry.label,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: entry.selected ? palette.primary : palette.mutedInk,
      fontWeight: entry.selected ? FontWeight.w700 : FontWeight.w600,
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry(this.entry);

  final SidebarEntry entry;

  @override
  Widget build(BuildContext context) => _Row(
    entry: entry,
    leading: Icon(
      entry.icon,
      size: 20,
      color: entry.selected
          ? ActivityPalette.of(context).primary
          : ActivityPalette.of(context).mutedInk,
    ),
    label: _label(context, entry),
  );
}

/// Profile, with the saved name and picture.
class _ProfileEntry extends ConsumerWidget {
  const _ProfileEntry(this.entry);

  final SidebarEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(profileSessionProvider);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final profile = session.state.profile;
        return _Row(
          entry: entry,
          leading: ProfileImage(
            name: profile?.name.value ?? '',
            image: profile?.avatar,
            radius: 16,
          ),
          label: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(context, entry),
              if (profile != null)
                Text(
                  profile.name.value,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        );
      },
    );
  }
}
