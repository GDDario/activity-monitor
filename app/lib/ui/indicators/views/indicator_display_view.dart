import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';
import 'package:app/ui/indicators/widgets/indicator_grid.dart';
import 'package:app/ui/indicators/widgets/indicator_panel_status.dart';
import 'package:app/ui/indicators/widgets/indicator_tile.dart';

class IndicatorDisplayView extends StatefulWidget {
  const IndicatorDisplayView({
    super.key,
    required this.model,
    required this.panelId,
  });

  final IndicatorsViewModel model;
  final String panelId;

  @override
  State<IndicatorDisplayView> createState() => _IndicatorDisplayViewState();
}

class _IndicatorDisplayViewState extends State<IndicatorDisplayView> {
  @override
  void initState() {
    super.initState();
    widget.model.addListener(_closeIfPanelChanged);
  }

  @override
  void dispose() {
    widget.model.removeListener(_closeIfPanelChanged);
    super.dispose();
  }

  void _closeIfPanelChanged() {
    if (widget.model.selectedPanel?.id == widget.panelId) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = route.navigator!;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final window = data.size;
    final compact = !isWideWindow(context);
    final scale = math
        .min(window.width / 1220, window.height / 690)
        .clamp(1.08, 1.55);
    final horizontal = compact ? 16.0 : 36 * scale;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Scaffold(
        backgroundColor: ActivityPalette.of(context).canvas,
        body: MediaQuery(
          data: data.copyWith(
            textScaler: _DisplayTextScaler(data.textScaler, scale),
          ),
          child: SafeArea(
            minimum: EdgeInsets.fromLTRB(
              horizontal,
              compact ? 12 : 24 * scale,
              horizontal,
              compact ? 16 : 31 * scale,
            ),
            child: ListenableBuilder(
              listenable: widget.model,
              builder: (context, _) {
                final panel = widget.model.selectedPanel;
                if (panel == null || panel.id != widget.panelId) {
                  return const SizedBox.shrink();
                }
                return _panel(context, panel, compact: compact, scale: scale);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(
    BuildContext context,
    IndicatorPanel panel, {
    required bool compact,
    required double scale,
  }) {
    final model = widget.model;
    final readings = model.readings;
    final strings = IndicatorStrings.of(context);
    final width =
        MediaQuery.sizeOf(context).width -
        (compact
            ? 32 + 56
            : 72 * scale + 72 + MediaQuery.sizeOf(context).width / 4);
    final title = _DisplayTitle(panel.name, compact: compact);
    // A name of more than two lines scrolls with the tiles, whole, and leaves
    // the Close button in place.
    final pinned = title.fitsTwoLines(context, width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DisplayHeader(
          title: pinned ? title : null,
          model: model,
          compact: compact,
        ),
        SizedBox(height: compact ? 12 : 16 * scale),
        Expanded(
          child: CustomScrollView(
            primary: true,
            slivers: [
              if (!pinned)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: title,
                  ),
                ),
              if (model.unavailable)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: IndicatorUnavailable(
                      hasValues: readings?.isNotEmpty ?? false,
                      onRetry: model.load,
                    ),
                  ),
                ),
              if (panel.indicators.isEmpty)
                SliverToBoxAdapter(child: Text(strings.emptyTitle))
              else if (readings != null && readings.isNotEmpty)
                IndicatorGrid.filling(
                  compact: compact,
                  spacingScale: scale,
                  tiles: [
                    for (final reading in readings)
                      (
                        wide: reading.indicator.wide,
                        child: IndicatorTile(
                          key: ValueKey(reading.indicator.id),
                          reading: reading,
                          presentationScale: scale,
                        ),
                      ),
                  ],
                )
              else if (!model.unavailable)
                const SliverToBoxAdapter(child: IndicatorLoading()),
            ],
          ),
        ),
      ],
    );
  }
}

class _DisplayTitle extends StatelessWidget {
  const _DisplayTitle(this.name, {required this.compact});

  final String name;
  final bool compact;

  TextStyle? _style(BuildContext context) => Theme.of(context)
      .textTheme
      .headlineLarge
      ?.copyWith(
        color: ActivityPalette.of(context).primary,
        fontSize: compact ? 28 : 36,
      );

  bool fitsTwoLines(BuildContext context, double width) {
    final painter = TextPainter(
      text: TextSpan(text: name, style: _style(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 2,
    )..layout(maxWidth: math.max(0, width));
    final fits = !painter.didExceedMaxLines;
    painter.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(name, style: _style(context)));
}

class _DisplayHeader extends StatelessWidget {
  const _DisplayHeader({
    required this.title,
    required this.model,
    required this.compact,
  });

  /// Null when it scrolls with the tiles instead.
  final Widget? title;
  final IndicatorsViewModel model;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(color: palette.subtleText);
    final metadata = Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        if (model.viewedSpan case final span? when !span.isPast)
          Text(
            strings.period(span.period),
            style: theme.bodyMedium?.copyWith(color: palette.subtleText),
          ),
        if (model.viewedSpan case final span? when !span.isPast)
          Text(
            strings.dateRange(span.range),
            style: theme.bodyMedium?.copyWith(color: palette.subtleText),
          ),
        Text(switch (model.viewedSpan) {
          final span? when span.isPast =>
            '${strings.period(span.period)} · ${strings.dateRange(span.range)}',
          _ => strings.displayDate(model.calculatedAt ?? model.currentTime),
        }, style: theme.bodyMedium?.copyWith(color: palette.subtleText)),
        if (model.calculatedAt case final updated? when compact)
          _updated(context, updated, caption),
      ],
    );
    return Row(
      crossAxisAlignment: compact
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      spacing: compact ? 8 : 24,
      children: [
        Expanded(
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [?title, metadata],
                )
              : Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 4,
                  children: [?title, metadata],
                ),
        ),
        if (model.calculatedAt case final updated? when !compact)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width / 4,
            ),
            child: _updated(context, updated, caption),
          ),
        IconButton(
          autofocus: true,
          tooltip: strings.material.closeButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 24),
        ),
      ],
    );
  }

  Widget _updated(BuildContext context, DateTime updated, TextStyle? style) =>
      Text(
        IndicatorStrings.of(context).updatedAt(
          updated,
          use24HourClock: MediaQuery.alwaysUse24HourFormatOf(context),
        ),
        style: style,
      );
}

class _DisplayTextScaler extends TextScaler {
  const _DisplayTextScaler(this.system, this.scaleFactor);

  final TextScaler system;
  final double scaleFactor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * scaleFactor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _DisplayTextScaler &&
      other.system == system &&
      other.scaleFactor == scaleFactor;

  @override
  int get hashCode => Object.hash(system, scaleFactor);
}
