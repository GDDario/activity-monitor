import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';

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
    final span = reading.span;
    if (reading.parts.isEmpty) return const SizedBox.shrink();
    final rate = reading.indicator.measure == IndicatorMeasure.completionRate;
    bool later(int index) =>
        span.parts[index].start.compareTo(span.elapsed.end) > 0;
    // A later part is upcoming unless something was already done for it.
    final values = [
      for (final (index, value) in reading.parts.indexed)
        later(index) && value == 0 ? null : value,
    ];
    final details = [
      for (final (index, part) in span.parts.indexed)
        '${strings.partLabel(part, span.period)}: '
            '${strings.partDetail(reading, index, values[index], later: later(index))}',
    ];
    final style = Theme.of(context).textTheme.labelMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    final textHeight = scaler.scale(style.fontSize!) * (style.height ?? 1);
    final palette = ActivityPalette.of(context);

    return Semantics(
      container: true,
      image: true,
      label: details.join('; '),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final step = width / values.length;
            final gap = span.period == IndicatorPeriod.month ? 2 : 8;
            final size = (step - gap).clamp(0.0, 36 * presentationScale);
            final current = span.parts.indexWhere(
              (part) => part.contains(span.elapsed.end),
            );
            final recorded = values.nonNulls;
            // A rate is always read against 100%.
            final high = rate ? 1.0 : recorded.fold(0.0, math.max);
            final low = recorded.fold(0.0, math.min);
            final range = high - low;
            final maxValue = recorded.reduce(math.max);
            final largest = maxValue == 0 ? -1 : values.indexOf(maxValue);
            final labels = {
              for (final index in [largest, current])
                if (index >= 0 && values[index] != null)
                  index: strings.amount(reading, values[index]!),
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
            final plot =
                plotHeight ??
                (constraints.hasBoundedHeight && presentationScale > 1
                    ? math.max(
                        0.0,
                        constraints.maxHeight - labelSpace - textHeight - 4,
                      )
                    : (width < 360 ? 112 : 128) * presentationScale);
            final pixels = range == 0 ? 0.0 : plot / range;
            final zero = labelSpace + (range == 0 ? plot : high * pixels);
            final height = zero - low * pixels;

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
                          for (final (index, value) in values.indexed)
                            Expanded(
                              child: Tooltip(
                                message: details[index],
                                excludeFromSemantics: true,
                                child: ColoredBox(
                                  color: Colors.transparent,
                                  child: Stack(
                                    children: [
                                      if (value != null)
                                        Positioned(
                                          top: value >= 0
                                              ? zero -
                                                    math.max(2, value * pixels)
                                              : zero,
                                          left: (step - size) / 2,
                                          width: size,
                                          height: math.max(
                                            2,
                                            value.abs() * pixels,
                                          ),
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: value == 0
                                                  ? palette.outline
                                                  : palette.soloIndicator,
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                    top: Radius.circular(4),
                                                  ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      for (final MapEntry(key: index, value: label)
                          in labels.entries)
                        Positioned(
                          left: labelBounds[index]!.left,
                          width: labelBounds[index]!.width,
                          top:
                              zero -
                              math.max(0.0, values[index]!) * pixels -
                              textHeight -
                              4 -
                              (index == current && labelsMayOverlap
                                  ? textHeight
                                  : 0),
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
                _Axis(reading: reading, step: step, textHeight: textHeight),
              ],
            );
          },
        ),
      ),
    );
  }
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
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final labelWidth = math.min(math.min(width, maxWidth), painter.width);
  painter.dispose();
  final left = ((index + .5) * step - labelWidth / 2).clamp(
    0.0,
    width - labelWidth,
  );
  return (left: left, width: labelWidth, right: left + labelWidth);
}

class _Axis extends StatelessWidget {
  const _Axis({
    required this.reading,
    required this.step,
    required this.textHeight,
  });

  final IndicatorReading reading;
  final double step, textHeight;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final span = reading.span;
    final width = step * span.parts.length;
    final style = Theme.of(context).textTheme.labelMedium!.copyWith(
      color: ActivityPalette.of(context).subtleText,
      fontWeight: FontWeight.w400,
    );
    final labels = <int, String>{};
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
      if (word != null) labels[index] = word;
    }
    final maxLabelWidth = switch (span.period) {
      IndicatorPeriod.month => math.min(width, 4 * step),
      IndicatorPeriod.quarter => math.min(width, 4 * step),
      IndicatorPeriod.year => math.min(
        width,
        labels.length == 4 ? 3 * step : step,
      ),
      _ => step,
    };
    final bounds = {
      for (final MapEntry(:key, :value) in labels.entries)
        key: _labelBounds(
          context,
          value,
          style,
          key,
          step,
          width,
          maxWidth: maxLabelWidth,
        ),
    };
    return SizedBox(
      height: textHeight,
      child: Stack(
        children: [
          for (final MapEntry(:key, :value) in labels.entries)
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
