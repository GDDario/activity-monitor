import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/widgets/indicator_chart.dart';
import 'package:app/ui/progress/widgets/goal_badges.dart';

class IndicatorTileActions {
  const IndicatorTileActions({this.onEdit, this.onRemove});

  final VoidCallback? onEdit, onRemove;
}

class IndicatorTile extends StatelessWidget {
  const IndicatorTile({
    super.key,
    required this.reading,
    this.actions,
    this.onOpenProgress,
    this.preview = false,
    this.title,
    this.footer,
    this.menu,
    this.menuFocus,
    this.leading,
    this.presentationScale = 1,
  });

  final IndicatorReading reading;

  /// Only the panel screen supplies edit controls.
  final IndicatorTileActions? actions;
  final VoidCallback? onOpenProgress;
  final bool preview;
  final String? title;
  final Widget? footer;
  final Widget? menu;
  final FocusNode? menuFocus;
  final Widget? leading;
  final double presentationScale;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final title = this.title ?? strings.title(reading);
    final format = _TileText(reading, strings, showFieldUnit: preview);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: format.summary(title),
      image: reading.view == IndicatorView.progress && format.fraction != null,
      child: Card(
        semanticContainer: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final inset = (width < 150 ? 12 : 20) * presentationScale;
            final narrow = width < 230;
            final expandChart =
                presentationScale > 1 && constraints.hasBoundedHeight;
            final body = Padding(
              padding: EdgeInsets.all(inset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8 * presentationScale,
                children: [
                  ExcludeSemantics(
                    child: Padding(
                      // A narrow title goes below the corner controls.
                      padding: EdgeInsets.only(
                        left: leading == null || narrow ? 0 : 44 - inset,
                        top: leading != null && narrow ? 44 - inset : 0,
                        right: actions == null && menu == null
                            ? 0
                            : (width < 200 ? 36 : 30),
                      ),
                      child: _TileTitle(title: title, pill: format.pill),
                    ),
                  ),
                  if (reading.status != IndicatorStatus.ready)
                    ..._state(strings, format)
                  else
                    ..._content(format, width: width, expandChart: expandChart),
                  if (reading.fieldRemoved) ...[
                    ExcludeSemantics(child: Text(strings.fieldRemoved)),
                    if (actions != null) _sourceActions(strings),
                  ],
                ],
              ),
            );
            return Stack(
              children: [
                if (footer case final footer?)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      body,
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                        child: footer,
                      ),
                    ],
                  )
                else
                  body,
                if (menu ??
                        (actions == null
                            ? null
                            : _TileMenu(actions!, menuFocus))
                    case final tileMenu?)
                  Positioned(top: 4, right: 4, child: tileMenu),
                if (leading case final leading?)
                  Positioned(top: 4, left: 4, child: leading),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _state(IndicatorStrings strings, _TileText format) => [
    ExcludeSemantics(child: Text(format.status!)),
    if (reading.view == IndicatorView.list && reading.entries.isNotEmpty)
      _GoalsList(reading),
    if (reading.status == IndicatorStatus.sourceMissing && actions != null)
      _sourceActions(strings),
    if (reading.status == IndicatorStatus.noGoals && onOpenProgress != null)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onOpenProgress,
          child: Text(strings.openProgress),
        ),
      ),
  ];

  Widget _sourceActions(IndicatorStrings strings) => Wrap(
    spacing: 4,
    children: [
      TextButton(onPressed: actions!.onEdit, child: Text(strings.edit)),
      TextButton(onPressed: actions!.onRemove, child: Text(strings.remove)),
    ],
  );

  List<Widget> _content(
    _TileText format, {
    required double width,
    required bool expandChart,
  }) {
    final figure = _Figure(
      format,
      compact: width < 240,
      spacingScale: presentationScale,
    );
    final chart = Padding(
      padding: EdgeInsets.only(
        top: presentationScale > 1 && width >= 450 ? 16 * presentationScale : 0,
      ),
      child: IndicatorChart(
        reading: reading,
        plotHeight: preview ? 56 : null,
        presentationScale: presentationScale,
      ),
    );
    // A level has nothing a ring or bar could fill.
    return switch (format.isLevel ? IndicatorView.number : reading.view) {
      IndicatorView.number => [ExcludeSemantics(child: figure)],
      IndicatorView.overTime => [
        ExcludeSemantics(child: figure),
        if (expandChart) Expanded(child: chart) else chart,
      ],
      IndicatorView.ranking when reading.entries.isNotEmpty => [
        _Ranking(reading, spacingScale: presentationScale),
      ],
      IndicatorView.ranking => [
        ExcludeSemantics(child: figure),
        if (!format.outstanding)
          ExcludeSemantics(child: Text(format.strings.nothingRecorded)),
      ],
      IndicatorView.progress => [
        ExcludeSemantics(
          child: _Progress(
            format: format,
            figure: figure,
            // A closed ring would read as something achieved.
            ring:
                width >= 240 * presentationScale &&
                !(format.goal?.progress.current?.isLimit ?? false),
            sizeScale: presentationScale,
          ),
        ),
      ],
      IndicatorView.list => [
        ExcludeSemantics(child: figure),
        if (format.outstanding) _TasksList(reading) else _GoalsList(reading),
      ],
    };
  }
}

class IndicatorDragFeedback extends StatelessWidget {
  const IndicatorDragFeedback({
    super.key,
    required this.title,
    required this.reading,
    required this.width,
  });

  final String title;
  final IndicatorReading? reading;
  final double width;

  @override
  Widget build(BuildContext context) {
    final format = reading == null
        ? null
        : _TileText(
            reading!,
            IndicatorStrings.of(context),
            showFieldUnit: false,
          );
    return SizedBox(
      width: width,
      child: Card(
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.labelLarge),
              if (format?.value case final value?)
                Text(value, style: Theme.of(context).textTheme.headlineMedium),
              if (format?.status case final status?) Text(status),
            ],
          ),
        ),
      ),
    );
  }
}

class _TileText {
  const _TileText(this.reading, this.strings, {required this.showFieldUnit});

  final IndicatorReading reading;
  final IndicatorStrings strings;
  final bool showFieldUnit;

  GoalStanding? get goal => reading.goal;
  bool get isLevel => goal?.goal.measure.kind == GoalMeasureKind.level;
  IndicatorMeasure get measure => reading.indicator.measure;
  IndicatorPeriod get period => reading.span.period;
  bool get outstanding =>
      measure == IndicatorMeasure.openTasks ||
      measure == IndicatorMeasure.overdueTasks;

  /// Open tasks run to the end of a period, so an own period is still named.
  String get outstandingPeriod =>
      measure == IndicatorMeasure.openTasks && reading.indicator.period != null
      ? '${strings.now} · ${strings.currentPeriod(period)}'
      : strings.now;

  String? get pill {
    if (outstanding) return outstandingPeriod;
    if (measure == IndicatorMeasure.goalsReached) return strings.eachOwnPeriod;
    if (reading.indicator.period != null &&
        (reading.view != IndicatorView.overTime ||
            reading.indicator.name != null)) {
      return reading.span.isPast
          ? strings.period(period)
          : strings.currentPeriod(period);
    }
    return null;
  }

  String get announcedPeriod {
    if (outstanding) return outstandingPeriod;
    if (measure == IndicatorMeasure.goalsReached) return strings.eachOwnPeriod;
    if (goal case final goal?) {
      if (goal.progress.current case final current?) {
        final end = current.end;
        return end == null
            ? strings.progress.period(current.start, null)
            : strings.dateRange(LocalDateRange(current.start, end));
      }
      return strings.progress.cadence(goal.goal.cadence);
    }
    return reading.span.isPast
        ? strings.dateRange(reading.span.range)
        : strings.currentPeriod(period);
  }

  String? get status => switch (reading.status) {
    IndicatorStatus.ready => null,
    IndicatorStatus.nothingPlanned => strings.nothingPlanned,
    IndicatorStatus.noGoals =>
      reading.entries.isNotEmpty
          ? strings.noCountedGoals
          : reading.span.isPast
          ? strings.noGoalsPast
          : strings.noGoals,
    IndicatorStatus.sourceMissing => strings.missing(reading),
  };

  String? get value {
    if (status != null) return null;
    if (goal case final goal?) {
      // A limit or level has no percentage to lead with.
      if (reading.view == IndicatorView.number ||
          isLevel ||
          (goal.progress.current?.isLimit ?? false)) {
        return strings.goalActual(goal);
      }
      final percent = goal.progress.current?.percent;
      return percent != null ? strings.progress.percent(percent) : null;
    }
    final value = reading.value;
    if (value == null) return null;
    if (measure == IndicatorMeasure.goalsReached && reading.whole != null) {
      return strings.outOf(value, reading.whole!);
    }
    final isPages =
        reading.indicator.fieldTypeId == builtinBookTypeId &&
        reading.indicator.fieldId == builtinBookCurrentPageFieldId;
    return strings.amount(reading, value, withUnit: showFieldUnit || !isPages);
  }

  String? get detail {
    if (status != null) return null;
    if (outstanding && reading.value == 0) {
      return measure == IndicatorMeasure.openTasks
          ? strings.nothingOpen
          : strings.nothingLate;
    }
    if (goal case final goal?) return strings.goalAmount(goal);
    if (measure == IndicatorMeasure.completionRate &&
        reading.whole != null &&
        reading.value != null) {
      final whole = reading.whole!;
      return strings.rateCounts(reading.value!, whole);
    }
    return null;
  }

  String? get comparison {
    if (status != null ||
        reading.view != IndicatorView.number &&
            reading.view != IndicatorView.overTime ||
        measure == IndicatorMeasure.goalsReached ||
        measure == IndicatorMeasure.goal ||
        outstanding) {
      return null;
    }
    final previous = reading.previous;
    if (previous != null) {
      final value = strings.amount(reading, previous);
      return reading.span.isClosedPast
          ? strings.wholeComparison(value, period)
          : strings.comparison(value, period);
    }
    return measure == IndicatorMeasure.completionRate
        ? (reading.span.isClosedPast
              ? strings.wholeComparison(strings.nonePlanned, period)
              : strings.noComparison(period))
        : null;
  }

  double? get fraction {
    if (status != null) return null;
    if (goal case final goal?) {
      final filled = goal.progress.current?.barPercent;
      return filled == null ? null : filled / 100;
    }
    if (measure == IndicatorMeasure.completionRate) return reading.value;
    final whole = reading.whole;
    final value = reading.value;
    return whole != null && whole > 0 && value != null ? value / whole : null;
  }

  String? get goalStatus {
    final standing = goal;
    if (standing == null) return null;
    final status = strings.goalStatus(standing);
    return status.isEmpty ? null : status;
  }

  String summary(String title) => [
    title,
    ?value,
    announcedPeriod,
    ?goalStatus,
    ?status,
    ?detail,
    ?comparison,
    if (reading.view == IndicatorView.ranking &&
        reading.entries.isEmpty &&
        !outstanding)
      strings.nothingRecorded,
    if (reading.fieldRemoved) strings.fieldRemoved,
  ].join('. ');
}

class _TasksList extends StatelessWidget {
  const _TasksList(this.reading);
  final IndicatorReading reading;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final remaining = (reading.value ?? 0).toInt() - reading.entries.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final entry in reading.entries)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(entry.title ?? ''),
              if (entry.date case final date?)
                Text(strings.material.formatShortDate(strings.date(date))),
            ],
          ),
        if (remaining > 0) Text(strings.andMore(remaining)),
      ],
    );
  }
}

class _TileTitle extends StatelessWidget {
  const _TileTitle({required this.title, required this.pill});

  final String title;
  final String? pill;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      if (pill case final pill?) GoalPill(pill),
    ],
  );
}

enum _TileAction { edit, remove }

class _TileMenu extends StatelessWidget {
  const _TileMenu(this.actions, this.focusNode);

  final IndicatorTileActions actions;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    return Focus(
      focusNode: focusNode,
      skipTraversal: true,
      child: PopupMenuButton<_TileAction>(
        enabled: actions.onEdit != null || actions.onRemove != null,
        tooltip: strings.indicatorOptions,
        icon: const Icon(Icons.more_horiz, size: 18),
        onSelected: (action) => switch (action) {
          _TileAction.edit => actions.onEdit?.call(),
          _TileAction.remove => actions.onRemove?.call(),
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _TileAction.edit,
            enabled: actions.onEdit != null,
            child: Text(strings.editIndicator),
          ),
          PopupMenuItem(
            value: _TileAction.remove,
            enabled: actions.onRemove != null,
            child: Text(strings.removeIndicator),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(
    this.format, {
    required this.compact,
    required this.spacingScale,
  });

  final _TileText format;
  final bool compact;
  final double spacingScale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final caption = theme.bodySmall?.copyWith(color: palette.subtleText);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8 * spacingScale,
      children: [
        if (format.value case final value?)
          _OneLine(
            value,
            style: theme.displayLarge?.copyWith(
              color: palette.primary,
              fontSize: compact ? 36 : 42,
              height: 1.05,
            ),
          ),
        if (format.detail case final detail?) Text(detail, style: caption),
        if (format.comparison case final comparison?)
          Text(comparison, style: caption),
        if (format.goal != null) Text(format.announcedPeriod, style: caption),
        if (format.goalStatus case final status?)
          GoalPill(
            status,
            color: goalResultColor(
              palette,
              format.goal?.progress.current?.result,
            ),
          ),
      ],
    );
  }
}

/// A figure is read at once: it shrinks rather than break across lines.
class _OneLine extends StatelessWidget {
  const _OneLine(this.figure, {this.style});

  final String figure;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(figure, style: style, maxLines: 1),
  );
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.format,
    required this.figure,
    required this.ring,
    required this.sizeScale,
  });

  final _TileText format;
  final Widget figure;
  final bool ring;
  final double sizeScale;

  @override
  Widget build(BuildContext context) {
    final fraction = format.fraction;
    if (fraction == null) return figure;
    if (!ring) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          figure,
          _Bar(fraction, sizeScale: sizeScale),
        ],
      );
    }
    final palette = ActivityPalette.of(context);
    return Row(
      spacing: 12 * sizeScale,
      children: [
        Expanded(child: figure),
        SizedBox.square(
          dimension: 68 * sizeScale,
          child: CircularProgressIndicator(
            value: fraction.clamp(0, 1),
            color: palette.soloIndicator,
            backgroundColor: palette.surfaceStrong,
            strokeWidth: 8 * sizeScale,
            strokeAlign: CircularProgressIndicator.strokeAlignInside,
            strokeCap: StrokeCap.round,
            trackGap: 0,
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.fraction, {this.sizeScale = 1});

  final double fraction, sizeScale;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return LinearProgressIndicator(
      value: fraction.clamp(0, 1),
      color: palette.soloIndicator,
      backgroundColor: palette.surfaceStrong,
      minHeight: 8 * sizeScale,
      borderRadius: BorderRadius.circular(8),
      trackGap: 0,
      stopIndicatorRadius: 0,
    );
  }
}

class _Ranking extends StatelessWidget {
  const _Ranking(this.reading, {required this.spacingScale});
  final IndicatorReading reading;
  final double spacingScale;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final text = Theme.of(context).textTheme;
    final rows = [
      for (final entry in reading.entries)
        (
          name: strings.rankingName(entry),
          amount: strings.amount(reading, entry.value!),
          spokenAmount: strings.amount(reading, entry.value!, withUnit: true),
          value: entry.value!,
        ),
    ];
    final maximum = rows.map((row) => row.value.abs()).reduce(math.max);
    return Semantics(
      container: true,
      image: true,
      label: rows.map((row) => '${row.name}: ${row.spokenAmount}').join('; '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacingScale == 1 ? 10 : 17 * spacingScale,
          children: [
            for (final row in rows)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4 * spacingScale,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(
                        row.name,
                        style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      _OneLine(
                        row.amount,
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  _Bar(
                    maximum > 0 ? row.value.abs() / maximum : 0,
                    sizeScale: spacingScale,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _GoalsList extends StatelessWidget {
  const _GoalsList(this.reading);
  final IndicatorReading reading;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final rows = [
      for (final entry in reading.entries)
        if (entry.goal case final standing?)
          (
            title: standing.goal.title.value,
            status: strings.goalStatus(standing),
            amount: strings.goalAmount(standing),
            percent: standing.progress.current?.percent,
            filled: standing.progress.current?.barPercent,
            result: standing.progress.current?.result,
          ),
    ];
    final palette = ActivityPalette.of(context);
    final caption = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: palette.subtleText);
    return Semantics(
      container: true,
      image: true,
      label: [
        for (final row in rows)
          [
            row.title,
            if (row.status.isNotEmpty) row.status,
            row.amount,
            if (row.percent case final percent?)
              strings.progress.percent(percent),
          ].join(', '),
      ].join('; '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            for (final row in rows) ...[
              const Divider(height: 1),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        row.title,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (row.status.isNotEmpty)
                        GoalPill(
                          row.status,
                          color: goalResultColor(palette, row.result),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      Text(row.amount, style: caption),
                      if (row.percent case final percent?)
                        Text(
                          strings.progress.percent(percent),
                          style: caption?.copyWith(fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ],
              ),
              if (row.filled case final filled?) _Bar(filled / 100),
            ],
          ],
        ),
      ),
    );
  }
}
