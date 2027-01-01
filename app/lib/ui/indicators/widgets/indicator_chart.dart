import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';

/// One bar per part of a period, or per period of one goal.
class IndicatorChart extends StatelessWidget {
  const IndicatorChart({
    super.key,
    required this.reading,
    this.plotHeight,
    this.presentationScale = 1,
  });

  final IndicatorReading reading;
  final double? plotHeight;
  final double presentationScale;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final _Series series;
    if (reading.periods.isNotEmpty) {
      series = _goalSeries(strings, reading);
    } else if (reading.parts.isNotEmpty) {
      series = _partSeries(strings, reading);
    } else {
      return const SizedBox.shrink();
    }
    return Semantics(
      container: true,
      image: true,
      label: series.details.join('; '),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => _Plot(
            series: series,
            constraints: constraints,
            plotHeight: plotHeight,
            presentationScale: presentationScale,
          ),
        ),
      ),
    );
  }
}

/// What a chart draws, with one entry a bar in each list.
class _Series {
  const _Series({
    required this.values,
    required this.details,
    required this.label,
    required this.axis,
    required this.gap,
    required this.current,
    this.targets = const [],
    this.breaks = const {},
    this.breakWord = '',
    this.openWord,
    this.targetWord,
    this.ceiling,
    this.clearsNeighbors = false,
  });

  final List<double?> values, targets;
  final List<String> details;

  /// A value as written above its bar.
  final String Function(double) label;
  final _AxisLabels Function(BuildContext, double step, double textHeight) axis;
  final double gap;

  /// The bar of now, or -1.
  final int current;
  final Set<int> breaks;
  final String breakWord;

  /// Names the current bar under it, while its period is open.
  final String? openWord;

  /// What the target lines are, when there are any.
  final String? targetWord;

  /// The top of a fixed scale.
  final double? ceiling;

  /// Whether a figure also stays above the bars beside its own, as figures of
  /// one goal are often wider than a bar's place.
  final bool clearsNeighbors;

  double? target(int index) => targets.isEmpty ? null : targets[index];

  /// The highest of the bar and the target at [index], never below zero.
  double top(int index) =>
      math.max(0, math.max(values[index] ?? 0, target(index) ?? 0));
}

typedef _AxisLabels = ({Map<int, String> words, double maxWidth});

_Series _partSeries(IndicatorStrings strings, IndicatorReading reading) {
  final span = reading.span;
  final rate = reading.indicator.measure == IndicatorMeasure.completionRate;
  bool later(int index) =>
      span.parts[index].start.compareTo(span.elapsed.end) > 0;
  // A later part is upcoming unless something was already done for it.
  final values = [
    for (final (index, value) in reading.parts.indexed)
      later(index) && value == 0 ? null : value,
  ];
  return _Series(
    values: values,
    details: [
      for (final (index, part) in span.parts.indexed)
        '${strings.partLabel(part, span.period)}: '
            '${strings.partDetail(reading, index, values[index], later: later(index))}',
    ],
    label: (value) => strings.amount(reading, value),
    axis: (context, step, textHeight) =>
        _partAxis(strings, reading, step, textHeight),
    gap: span.period == IndicatorPeriod.month ? 2 : 8,
    current: span.parts.indexWhere((part) => part.contains(span.elapsed.end)),
    // A rate is always read against 100%.
    ceiling: rate ? 1 : null,
  );
}

_Series _goalSeries(IndicatorStrings strings, IndicatorReading reading) {
  final goal = reading.goal!.goal;
  final measure = goal.measure;
  final periods = reading.periods;
  final open = reading.openPeriod;
  final breaks = {
    for (final (index, period) in periods.indexed)
      if (period.result == GoalResult.onBreak) index,
  };
  double? shown(int index, double? value) =>
      breaks.contains(index) ? null : value;
  final targets = [
    for (final (index, period) in periods.indexed) shown(index, period.target),
  ];
  return _Series(
    values: [
      for (final (index, period) in periods.indexed)
        shown(index, period.actual),
    ],
    targets: targets,
    details: [
      for (final period in periods)
        strings.goalPeriod(measure, period, open: identical(period, open)),
    ],
    label: (value) => strings.goalValue(
      measure,
      value,
      isLimit: measure.direction == GoalDirection.atMost,
    ),
    axis: (context, step, textHeight) =>
        _goalAxis(context, strings, goal.cadence, periods, step),
    gap: 8,
    current: periods.length - 1,
    breaks: breaks,
    breakWord: strings.progress.result(GoalResult.onBreak),
    openWord: open == null
        ? null
        : strings.progress.result(GoalResult.inProgress),
    targetWord: targets.nonNulls.isEmpty
        ? null
        : strings.targetLegend(measure.direction),
    ceiling: measure.kind == GoalMeasureKind.completionRate ? 100 : null,
    clearsNeighbors: true,
  );
}

TextStyle _axisStyle(BuildContext context) => Theme.of(context)
    .textTheme
    .labelMedium!
    .copyWith(
      color: ActivityPalette.of(context).subtleText,
      fontWeight: FontWeight.w400,
    );

_AxisLabels _partAxis(
  IndicatorStrings strings,
  IndicatorReading reading,
  double step,
  double textHeight,
) {
  final span = reading.span;
  final words = <int, String>{};
  for (final (index, part) in span.parts.indexed) {
    final date = strings.date(part.start);
    final word = switch (span.period) {
      IndicatorPeriod.day => null,
      IndicatorPeriod.week => strings.weekdayAxis(
        date,
        narrow: step < 3 * textHeight,
      ),
      IndicatorPeriod.month =>
        (date.day - 1) % 7 == 0 ? strings.number(date.day) : null,
      IndicatorPeriod.quarter =>
        index % 4 == 0 ? strings.material.formatShortMonthDay(date) : null,
      IndicatorPeriod.year =>
        index % (step < 3 * textHeight ? 3 : 1) == 0
            ? strings.monthAxis(date)
            : null,
    };
    if (word != null) words[index] = word;
  }
  final width = step * span.parts.length;
  return (
    words: words,
    maxWidth: switch (span.period) {
      IndicatorPeriod.month ||
      IndicatorPeriod.quarter => math.min(width, 4 * step),
      IndicatorPeriod.year => math.min(
        width,
        words.length == 4 ? 3 * step : step,
      ),
      _ => step,
    },
  );
}

/// As many period names as fit apart, counted back from the latest.
_AxisLabels _goalAxis(
  BuildContext context,
  IndicatorStrings strings,
  GoalCadence cadence,
  List<GoalPeriodResult> periods,
  double step,
) {
  final words = [
    for (final period in periods)
      strings.periodAxis(cadence, strings.date(period.start)),
  ];
  final style = _axisStyle(context);
  final widest = words
      .map((word) => _textWidth(context, word, style))
      .reduce(math.max);
  // The last name is also shifted to stay inside the chart.
  final shift = math.max(0.0, (widest - step) / 2);
  final every = math.max(1, ((widest + shift + 4) / step).ceil());
  return (
    words: {
      for (final (index, word) in words.indexed)
        if ((words.length - 1 - index) % every == 0) index: word,
    },
    maxWidth: every * step,
  );
}

class _Plot extends StatelessWidget {
  const _Plot({
    required this.series,
    required this.constraints,
    required this.plotHeight,
    required this.presentationScale,
  });

  final _Series series;
  final BoxConstraints constraints;
  final double? plotHeight;
  final double presentationScale;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    final textHeight = scaler.scale(style.fontSize!) * (style.height ?? 1);
    final palette = ActivityPalette.of(context);
    final values = series.values;
    final current = series.current;
    final width = constraints.maxWidth;
    final step = width / values.length;
    final size = (step - series.gap).clamp(0.0, 36 * presentationScale);
    final recorded = values.nonNulls;
    final scaled = [...recorded, ...series.targets.nonNulls];
    final high = series.ceiling ?? scaled.fold<double>(0, math.max);
    final low = recorded.fold<double>(0, math.min);
    final range = high - low;
    final largest = recorded.isEmpty || recorded.reduce(math.max) == 0
        ? -1
        : values.indexOf(recorded.reduce(math.max));
    final labels = {
      for (final index in [largest, current])
        if (index >= 0 && values[index] != null)
          index: series.label(values[index]!),
    };
    final labelBounds = {
      for (final MapEntry(:key, :value) in labels.entries)
        key: _labelBounds(context, value, style, key, step, width),
    };
    final labelsMayOverlap =
        labels.containsKey(current) &&
        largest >= 0 &&
        current != largest &&
        labelBounds[current]!.left < labelBounds[largest]!.right + 4 &&
        labelBounds[largest]!.left < labelBounds[current]!.right + 4;
    final labelSpace = (labelsMayOverlap ? 2 : 1) * textHeight + 10;
    // The axis and what is said under it.
    final rows =
        1 +
        (series.openWord == null ? 0 : 1) +
        (series.targetWord == null ? 0 : 1);
    final plot =
        plotHeight ??
        (constraints.hasBoundedHeight && presentationScale > 1
            ? math.max(
                0.0,
                constraints.maxHeight - labelSpace - rows * (textHeight + 4),
              )
            : (width < 360 ? 112 : 128) * presentationScale);
    final pixels = range == 0 ? 0.0 : plot / range;
    final zero = labelSpace + (range == 0 ? plot : high * pixels);
    final height = zero - low * pixels;
    double labelTop(int index) {
      final bounds = labelBounds[index]!;
      var highest = series.top(index);
      if (series.clearsNeighbors) {
        for (var i = 0; i < values.length; i++) {
          if (i * step < bounds.right && (i + 1) * step > bounds.left) {
            highest = math.max(highest, series.top(i));
          }
        }
      }
      return zero - highest * pixels - textHeight - 4;
    }

    final tops = {for (final index in labels.keys) index: labelTop(index)};
    if (labelsMayOverlap) {
      // Neighbors can leave the other figure at the same height.
      final below = series.clearsNeighbors
          ? math.min(tops[current]!, tops[largest]!)
          : tops[current]!;
      tops[current] = below - textHeight;
    }

    return Column(
      spacing: 4,
      children: [
        SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned(
                top: zero - 1,
                left: 0,
                right: 0,
                child: ColoredBox(
                  color: palette.outline,
                  child: const SizedBox(height: 1),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final index in Iterable<int>.generate(values.length))
                    Expanded(
                      child: _Slot(
                        series: series,
                        index: index,
                        step: step,
                        size: size,
                        zero: zero,
                        pixels: pixels,
                        plotTop: labelSpace,
                        plot: plot,
                      ),
                    ),
                ],
              ),
              for (final MapEntry(key: index, value: label) in labels.entries)
                Positioned(
                  left: labelBounds[index]!.left,
                  width: labelBounds[index]!.width,
                  top: tops[index],
                  child: IgnorePointer(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: style, maxLines: 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _Axis(
          labels: series.axis(context, step, textHeight),
          step: step,
          width: width,
          textHeight: textHeight,
        ),
        if (series.openWord case final word?)
          _Axis(
            labels: (words: {current: word}, maxWidth: width),
            step: step,
            width: width,
            textHeight: textHeight,
          ),
        if (series.targetWord case final word?)
          _TargetLegend(word, height: textHeight),
      ],
    );
  }
}

/// The place of one bar, with its target across it.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.series,
    required this.index,
    required this.step,
    required this.size,
    required this.zero,
    required this.pixels,
    required this.plotTop,
    required this.plot,
  });

  final _Series series;
  final int index;
  final double step, size, zero, pixels, plotTop, plot;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final value = series.values[index];
    // Wider than the bar, so that its ends show on both sides.
    final line = math.max(0.0, math.min(step - 2, size + 8));
    return Tooltip(
      message: series.details[index],
      excludeFromSemantics: true,
      child: ColoredBox(
        color: Colors.transparent,
        child: Stack(
          children: [
            if (value != null)
              Positioned(
                top: value >= 0 ? zero - math.max(2, value * pixels) : zero,
                left: (step - size) / 2,
                width: size,
                height: math.max(2, value.abs() * pixels),
                child: DecoratedBox(
                  key: ValueKey(('bar', index)),
                  decoration: BoxDecoration(
                    color: value == 0 ? palette.outline : palette.soloIndicator,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ),
              ),
            if (series.target(index) case final target?)
              Positioned(
                top: zero - target * pixels - 1,
                left: (step - line) / 2,
                width: line,
                height: 2,
                child: ColoredBox(
                  key: ValueKey(('target', index)),
                  color: palette.ink,
                ),
              ),
            if (series.breaks.contains(index))
              Positioned(
                top: plotTop,
                left: 0,
                right: 0,
                height: plot,
                // Upright, as a bar's place is too narrow for the word.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Text(series.breakWord, style: _axisStyle(context)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TargetLegend extends StatelessWidget {
  const _TargetLegend(this.word, {required this.height});

  final String word;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 8,
      children: [
        ColoredBox(
          color: ActivityPalette.of(context).ink,
          child: const SizedBox(width: 16, height: 2),
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(word, style: _axisStyle(context)),
          ),
        ),
      ],
    ),
  );
}

double _textWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// A label centered on the bar at [index], shifted only as far as its text
/// needs to stay inside [width].
({double left, double width, double right}) _labelBounds(
  BuildContext context,
  String label,
  TextStyle style,
  int index,
  double step,
  double width, {
  double maxWidth = double.infinity,
}) {
  final labelWidth = math.min(
    math.min(width, maxWidth),
    _textWidth(context, label, style),
  );
  final left = ((index + .5) * step - labelWidth / 2).clamp(
    0.0,
    width - labelWidth,
  );
  return (left: left, width: labelWidth, right: left + labelWidth);
}

class _Axis extends StatelessWidget {
  const _Axis({
    required this.labels,
    required this.step,
    required this.width,
    required this.textHeight,
  });

  final _AxisLabels labels;
  final double step, width, textHeight;

  @override
  Widget build(BuildContext context) {
    final style = _axisStyle(context);
    final bounds = {
      for (final MapEntry(:key, :value) in labels.words.entries)
        key: _labelBounds(
          context,
          value,
          style,
          key,
          step,
          width,
          maxWidth: labels.maxWidth,
        ),
    };
    return SizedBox(
      height: textHeight,
      child: Stack(
        children: [
          for (final MapEntry(:key, :value) in labels.words.entries)
            Positioned(
              left: bounds[key]!.left,
              width: bounds[key]!.width,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: style),
              ),
            ),
        ],
      ),
    );
  }
}
