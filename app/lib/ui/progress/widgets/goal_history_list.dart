import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';

/// The closed periods of a recurring goal, newest first, each with its result
/// in words (REQ-GOL-042, REQ-GOL-048). Only the latest are listed until the
/// earlier ones are asked for.
class GoalHistoryList extends StatefulWidget {
  const GoalHistoryList({
    super.key,
    required this.goal,
    required this.periods,
    this.asTable = false,
  });

  /// A small table of period, recorded amount and result, for the wide pane.
  final bool asTable;

  final Goal goal;

  /// Oldest first, as the calculation gives them.
  final List<GoalPeriodResult> periods;

  /// How many periods are listed at first.
  static const recent = 12;

  @override
  State<GoalHistoryList> createState() => _GoalHistoryListState();
}

class _GoalHistoryListState extends State<GoalHistoryList> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final newest = widget.periods.reversed.toList();
    if (newest.isEmpty) return Text(strings.noHistory);
    final shown = _all ? newest : newest.take(GoalHistoryList.recent).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ActivitySpace.sm,
      children: [
        if (widget.asTable)
          _Table(goal: widget.goal, periods: shown)
        else
          for (final period in shown) _Row(goal: widget.goal, period: period),
        if (newest.length > GoalHistoryList.recent)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _all = !_all),
              icon: Icon(_all ? Icons.expand_less : Icons.expand_more),
              label: Text(_all ? strings.showRecent : strings.showEarlier),
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.goal, required this.period});
  final Goal goal;
  final GoalPeriodResult period;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final result = period.result;
    final label = result == null
        ? (period.actual == null ? strings.noReading : strings.noTargetSet)
        : strings.result(result);
    final amount = result == GoalResult.onBreak
        ? null
        : strings.amount(
            goal.measure.kind,
            goal.measure.unit,
            period.actual,
            period.target,
          );
    final percent = period.percent;
    final dates = strings.period(period.start, period.end);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(ActivitySpace.sm),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: ActivitySpace.sm,
          runSpacing: ActivitySpace.xs,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dates, style: theme.textTheme.labelLarge),
                if (amount != null)
                  Text(
                    percent == null
                        ? amount
                        : '$amount · ${strings.percent(percent)}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            GoalPill(label, color: goalResultColor(palette, result)),
          ],
        ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.goal, required this.periods});
  final Goal goal;
  final List<GoalPeriodResult> periods;

  @override
  Widget build(BuildContext context) {
    final strings = ProgressStrings.of(context);
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    BoxDecoration line() => BoxDecoration(
      border: Border(bottom: BorderSide(color: palette.border)),
    );
    TableRow row(List<String> cells, TextStyle? style) => TableRow(
      decoration: line(),
      children: [
        for (final cell in cells)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Text(cell, style: style),
          ),
      ],
    );
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(34),
        1: FlexColumnWidth(34),
        2: FlexColumnWidth(32),
      },
      children: [
        row([
          strings.periodColumn,
          strings.recordedColumn,
          strings.resultColumn,
        ], theme.textTheme.labelMedium?.copyWith(color: palette.subtleText)),
        for (final period in periods)
          row([
            strings.period(period.start, period.end),
            if (period.result == GoalResult.onBreak)
              ''
            else
              [
                strings.amount(
                  goal.measure.kind,
                  goal.measure.unit,
                  period.actual,
                  period.target,
                ),
                if (period.percent case final percent?)
                  strings.percent(percent),
              ].join(' · '),
            switch (period.result) {
              null =>
                period.actual == null ? strings.noReading : strings.noTargetSet,
              final result => strings.result(result),
            },
          ], theme.textTheme.bodySmall),
      ],
    );
  }
}
