import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_detail_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_goal_entry.dart';
import 'package:app/ui/indicators/widgets/indicator_panel_status.dart';
import 'package:app/ui/indicators/widgets/indicator_text.dart';
import 'package:app/ui/tracking/tracking_strings.dart';

const _side = 20.0;

/// What is behind an indicator's number: the whole of a compact window, a dialog
/// on a wide one.
class IndicatorDetailView extends StatelessWidget {
  const IndicatorDetailView({
    super.key,
    required this.model,
    required this.onOpenTask,
    required this.onOpenGoal,
  });

  final IndicatorDetailViewModel model;

  /// Opens a task, with the occurrence of the row when it has one.
  final void Function(String taskId, IndicatorOccurrenceRow? occurrence)
  onOpenTask;
  final ValueChanged<GoalId> onOpenGoal;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final content = ListenableBuilder(
      listenable: model,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titleBar(context),
          Flexible(child: _scroll(context)),
        ],
      ),
    );
    if (!isWideWindow(context)) {
      return Dialog.fullscreen(
        backgroundColor: palette.canvas,
        child: SafeArea(child: content),
      );
    }
    return Dialog(
      backgroundColor: palette.canvas,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: content,
      ),
    );
  }

  Widget _titleBar(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final reading = model.reading;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return Padding(
      padding: const EdgeInsets.fromLTRB(_side, 12, 8, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              // Level with the close button.
              padding: const EdgeInsets.only(top: 8),
              child: reading == null
                  ? const SizedBox.shrink()
                  // Large text on a narrow window would break a long word.
                  : MediaQuery.withClampedTextScaling(
                      maxScaleFactor: narrow ? 1.5 : double.infinity,
                      child: Semantics(
                        header: true,
                        child: Text(
                          strings.title(reading),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: ActivityPalette.of(context).primary,
                              ),
                        ),
                      ),
                    ),
            ),
          ),
          IconButton(
            tooltip: TrackingStrings.of(context).text('close'),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _scroll(BuildContext context) {
    final reading = model.reading;
    final rows = model.gone ? const <IndicatorRow>[] : reading?.rows ?? [];
    return CustomScrollView(
      shrinkWrap: true,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
          sliver: SliverToBoxAdapter(child: _header(context)),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 16),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) =>
                _row(context, reading!, rows[index]),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final reading = model.reading;
    if (model.gone) return Text(strings.indicatorGone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (model.unavailable)
          IndicatorUnavailable(hasValues: reading != null, onRetry: model.retry)
        else if (reading == null)
          const IndicatorLoading(),
        if (reading != null) ..._summary(context, strings, reading),
      ],
    );
  }

  List<Widget> _summary(
    BuildContext context,
    IndicatorStrings strings,
    IndicatorReading reading,
  ) {
    final format = IndicatorText(reading, strings, showFieldUnit: false);
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final caption = theme.bodySmall?.copyWith(color: palette.subtleText);
    return [
      Text(format.announcedPeriod, style: caption),
      if (format.value case final value?)
        Text(
          value,
          style: theme.displaySmall?.copyWith(color: palette.primary),
        ),
      if (format.detail case final detail?) Text(detail, style: caption),
      if (format.status case final status?) Text(status),
      if (reading.indicator.measure == IndicatorMeasure.activeDays)
        Text(strings.sharedDays, style: caption),
      // An empty open or overdue reading already says so in its detail.
      if (reading.rows.isEmpty && format.status == null && !format.outstanding)
        Text(strings.nothingRecorded),
    ];
  }

  Widget _row(
    BuildContext context,
    IndicatorReading reading,
    IndicatorRow row,
  ) {
    final strings = IndicatorStrings.of(context);
    String day(LocalDate date) =>
        strings.material.formatShortDate(strings.date(date));
    return switch (row) {
      IndicatorOccurrenceRow() => _RowButton(
        key: ValueKey((row.taskId, row.scheduledDate)),
        onTap: () => onOpenTask(row.taskId, row),
        child: _Line(
          title: row.title,
          trailing: '${day(row.date)} · ${strings.occurrenceState(row.state)}',
        ),
      ),
      IndicatorTaskRow() => _RowButton(
        key: ValueKey(row.taskId),
        onTap: () => onOpenTask(row.taskId, null),
        child: _Line(
          title: row.title,
          trailing: reading.indicator.measure == IndicatorMeasure.activeDays
              ? strings.dayCount(row.days.length)
              : strings.amount(reading, row.amount, withUnit: true),
          below: row.days.isEmpty ? null : row.days.map(day).join(' · '),
        ),
      ),
      IndicatorGoalRow() => _RowButton(
        key: ValueKey(row.standing.goal.id),
        onTap: () => onOpenGoal(row.standing.goal.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            IndicatorGoalEntry(row.standing),
            if (!row.counted) Text(strings.notCountedYet),
          ],
        ),
      ),
    };
  }
}

class _RowButton extends StatelessWidget {
  const _RowButton({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 1),
      MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: _side,
                  vertical: 12,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.title, required this.trailing, this.below});

  final String title, trailing;
  final String? below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(
      color: ActivityPalette.of(context).subtleText,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(title, style: theme.bodyMedium),
            Text(trailing, style: caption),
          ],
        ),
        if (below case final below?) Text(below, style: caption),
      ],
    );
  }
}
