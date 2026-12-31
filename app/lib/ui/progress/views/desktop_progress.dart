import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/view_models/goal_detail_view_model.dart';
import 'package:app/ui/progress/view_models/progress_view_model.dart';
import 'package:app/ui/progress/views/goal_detail_view.dart';
import 'package:app/ui/progress/views/goal_editor_sheet.dart';
import 'package:app/ui/progress/widgets/goal_row.dart';
import 'package:app/ui/tracking/views/open_tracking.dart';

/// Which goal the wide list shows beside it (REQ-DSK-009). Not saved.
class GoalSelection {
  GoalId? id;
  List<GoalId> _order = const [];
  Set<GoalId>? _known;

  /// Keeps the selection valid for the [listed] goals, in their order, of
  /// [all] saved ones. A newly created goal takes the selection, and one that
  /// left the list passes it to the next one.
  void follow(List<GoalId> listed, Set<GoalId> all) {
    final known = _known;
    final created = known == null
        ? null
        : listed.where((goal) => !known.contains(goal)).lastOrNull;
    if (created != null) {
      id = created;
    } else if (!listed.contains(id)) {
      final at = _order.indexWhere((goal) => goal == id);
      final neighbors = at < 0
          ? const <GoalId>[]
          : [..._order.skip(at + 1), ..._order.take(at).toList().reversed];
      id = neighbors.where(listed.contains).firstOrNull ?? listed.firstOrNull;
    }
    _order = listed;
    _known = all;
  }
}

/// Progress on wide windows: the goals by cadence with the selected one beside
/// them (REQ-DSK-014).
class DesktopProgress extends StatelessWidget {
  const DesktopProgress({
    super.key,
    required this.model,
    required this.selection,
    required this.notices,
    required this.onSelect,
    this.onOpenGoal,
  });

  final ProgressViewModel model;
  final GoalSelection selection;

  /// Loading, unavailable and empty states, above the goals.
  final List<Widget> notices;
  final ValueChanged<GoalId> onSelect;

  /// Opens the details of a goal where there is no room for the pane.
  final ValueChanged<GoalId>? onOpenGoal;

  @override
  Widget build(BuildContext context) {
    final groups = model.groups;
    if (groups != null) {
      final current = [
        for (final group in groups)
          for (final standing in group.goals) standing.goal.id,
      ];
      final archived = [for (final goal in model.archived) goal.id];
      selection.follow(
        [...current, if (model.showArchived) ...archived],
        {...current, ...archived},
      );
    }
    final selected = selection.id;
    return SplitView(
      widths: SplitWidths.progress,
      list: (context, hasRoom) => ListView(
        key: const PageStorageKey('goals-list'),
        primary: false,
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
        children: _list(context, hasRoom),
      ),
      details: selected == null
          ? null
          : _GoalPane(key: ValueKey(selected), id: selected),
    );
  }

  List<Widget> _list(BuildContext context, bool hasRoom) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final muted = theme.bodySmall?.copyWith(color: palette.subtleText);
    final open = onOpenGoal;
    VoidCallback? tap(GoalId id) => !hasRoom && open == null
        ? null
        : () {
            onSelect(id);
            if (!hasRoom) open!(id);
          };
    bool? chosen(GoalId id) => hasRoom ? id == selection.id : null;
    String total(GoalTotal t) =>
        '${strings.total(t.measure, t.unit)}: '
        '${strings.amount(t.measure, t.unit, t.actual, t.target)}';
    final archived = model.archived;
    return [
      for (final notice in notices)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: notice),
      for (final group in model.groups ?? const <GoalGroup>[])
        Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: palette.border)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        strings.cadence(group.cadence),
                        style: theme.headlineSmall?.copyWith(
                          color: palette.primary,
                        ),
                      ),
                    ),
                    for (final t in group.totals)
                      Text(
                        t.overlaps
                            ? '${total(t)}. ${strings.overlap}'
                            : total(t),
                        style: muted,
                      ),
                  ],
                ),
              ),
              for (final (:goal, :progress) in group.goals)
                GoalRow(
                  key: ValueKey('goal-${goal.id.value}'),
                  goal: goal,
                  progress: progress,
                  selected: chosen(goal.id),
                  onTap: tap(goal.id),
                ),
            ],
          ),
        ),
      if (archived.isNotEmpty) ...[
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: model.toggleArchived,
            child: Text(
              model.showArchived
                  ? strings.hideArchived
                  : strings.showArchived(archived.length),
            ),
          ),
        ),
        if (model.showArchived)
          for (final goal in archived)
            GoalRow(
              key: ValueKey('goal-${goal.id.value}'),
              goal: goal,
              selected: chosen(goal.id),
              onTap: tap(goal.id),
            ),
      ],
    ];
  }
}

/// Owns the detail ViewModel of one selection.
class _GoalPane extends ConsumerStatefulWidget {
  const _GoalPane({super.key, required this.id});
  final GoalId id;

  @override
  ConsumerState<_GoalPane> createState() => _GoalPaneState();
}

class _GoalPaneState extends ConsumerState<_GoalPane> {
  GoalDetailViewModel? _model;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_create());
  }

  Future<void> _create() async {
    try {
      final model = (await ref.read(goalDetailFactoryProvider.future))(
        widget.id,
      );
      if (!mounted) return model.dispose();
      setState(() => _model = model);
      unawaited(model.load());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    ref.invalidate(goalRepositoryProvider);
    setState(() => _failed = false);
    unawaited(_create());
  }

  @override
  void dispose() {
    _model?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final model = _model;
    return Semantics(
      key: const ValueKey('goal-pane'),
      container: true,
      explicitChildNodes: true,
      label: strings.detailsTitle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
        child: model != null
            ? ListenableBuilder(
                listenable: model,
                builder: (context, _) => GoalDetailContent(
                  model: model,
                  pane: true,
                  onEdit: () => openGoalEditor(context, ref, goalId: widget.id),
                  onOpenTask: (id) => openTaskTracking(context, ref, id.value),
                ),
              )
            : _failed
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(strings.unavailable),
                  TextButton(onPressed: _retry, child: Text(strings.retry)),
                ],
              )
            : LoadingRegion(
                loading: true,
                label: strings.loading,
                placeholder: const LoadingCard(),
                child: const SizedBox.shrink(),
              ),
      ),
    );
  }
}
