import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/widgets/indicator_bar.dart';
import 'package:app/ui/indicators/widgets/indicator_chart.dart';
import 'package:app/ui/indicators/widgets/indicator_goal_entry.dart';
import 'package:app/ui/indicators/widgets/indicator_text.dart';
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
    this.onOpen,
    this.onOpenEntry,
    this.openFocus,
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

  /// Opens what is behind the number. Only the panel screen gives it.
  final VoidCallback? onOpen;

  /// Opens one entry of a ranking.
  final ValueChanged<IndicatorEntry>? onOpenEntry;
  final FocusNode? openFocus;

  bool get _opens =>
      onOpen != null && reading.status != IndicatorStatus.sourceMissing;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final title = this.title ?? strings.title(reading);
    final format = IndicatorText(reading, strings, showFieldUnit: preview);
    final tile = LayoutBuilder(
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
                    (actions == null ? null : _TileMenu(actions!, menuFocus))
                case final tileMenu?)
              Positioned(
                top: 4,
                right: 4,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: tileMenu,
                ),
              ),
            if (leading case final leading?)
              Positioned(top: 4, left: 4, child: leading),
          ],
        );
      },
    );
    if (_opens) {
      // Tab takes the tile, then its menu, then what is inside it.
      return FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: FocusTraversalOrder(
          order: const NumericFocusOrder(0),
          child: _TileTarget(
            label: format.summary(title),
            hint: strings.opens(reading.indicator.measure),
            focusNode: openFocus,
            onOpen: onOpen!,
            child: FocusTraversalOrder(
              order: const NumericFocusOrder(2),
              child: tile,
            ),
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: format.summary(title),
      image: reading.view == IndicatorView.progress && format.fraction != null,
      child: Card(semanticContainer: false, child: tile),
    );
  }

  List<Widget> _state(IndicatorStrings strings, IndicatorText format) => [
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
    IndicatorText format, {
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
    final view = format.isLevel && reading.view == IndicatorView.progress
        ? IndicatorView.number
        : reading.view;
    return switch (view) {
      IndicatorView.number => [ExcludeSemantics(child: figure)],
      IndicatorView.overTime => [
        ExcludeSemantics(child: figure),
        if (expandChart) Expanded(child: chart) else chart,
      ],
      IndicatorView.ranking when reading.entries.isNotEmpty => [
        _Ranking(reading, spacingScale: presentationScale, onOpen: onOpenEntry),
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

/// The card of a tile that opens its details: one button, around the controls
/// that stay their own.
class _TileTarget extends StatefulWidget {
  const _TileTarget({
    required this.label,
    required this.hint,
    required this.onOpen,
    required this.child,
    this.focusNode,
  });

  final String label, hint;
  final VoidCallback onOpen;
  final Widget child;
  final FocusNode? focusNode;

  @override
  State<_TileTarget> createState() => _TileTargetState();
}

class _TileTargetState extends State<_TileTarget> {
  FocusNode? _own;
  bool _hovered = false;

  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    focusNode: _focus,
    includeFocusSemantics: false,
    mouseCursor: SystemMouseCursors.click,
    onShowHoverHighlight: (value) => setState(() => _hovered = value),
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) => widget.onOpen(),
      ),
    },
    child: ListenableBuilder(
      listenable: _focus,
      builder: (context, _) {
        final palette = ActivityPalette.of(context);
        final focused =
            _focus.hasPrimaryFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          button: true,
          focusable: true,
          focused: _focus.hasPrimaryFocus,
          label: widget.label,
          hint: widget.hint,
          onTap: widget.onOpen,
          child: Card(
            semanticContainer: false,
            clipBehavior: Clip.antiAlias,
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpen,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  color: _hovered
                      ? palette.primary.withValues(alpha: .04)
                      : null,
                  border: focused
                      ? Border.all(color: palette.primary, width: 2)
                      : _hovered
                      ? Border.all(color: palette.primary)
                      : null,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: widget.child,
              ),
            ),
          ),
        );
      },
    ),
  );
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
        : IndicatorText(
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

  final IndicatorText format;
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
        if (format.expected case final expected?)
          Text(expected, style: caption),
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

  final IndicatorText format;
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
          IndicatorBar(fraction, sizeScale: sizeScale),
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

class _Ranking extends StatelessWidget {
  const _Ranking(this.reading, {required this.spacingScale, this.onOpen});
  final IndicatorReading reading;
  final double spacingScale;

  /// Makes each entry a button of its own.
  final ValueChanged<IndicatorEntry>? onOpen;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final maximum = reading.entries
        .map((entry) => entry.value!.abs())
        .reduce(math.max);
    String spoken(IndicatorEntry entry) =>
        '${strings.rankingName(entry)}: '
        '${strings.amount(reading, entry.value!, withUnit: true)}';
    final rows = [
      for (final entry in reading.entries)
        _RankingRow(
          name: strings.rankingName(entry),
          amount: strings.amount(reading, entry.value!),
          fraction: maximum > 0 ? entry.value!.abs() / maximum : 0,
          spacingScale: spacingScale,
        ),
    ];
    final spacing = spacingScale == 1 ? 10.0 : 17 * spacingScale;
    if (onOpen case final open?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, entry) in reading.entries.indexed)
            MergeSemantics(
              child: Semantics(
                button: true,
                label: spoken(entry),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => open(entry),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: spacing / 2),
                      child: ExcludeSemantics(child: rows[index]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Semantics(
      container: true,
      image: true,
      label: reading.entries.map(spoken).join('; '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing,
          children: rows,
        ),
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.name,
    required this.amount,
    required this.fraction,
    required this.spacingScale,
  });

  final String name, amount;
  final double fraction, spacingScale;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4 * spacingScale,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            Text(
              name,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
            _OneLine(
              amount,
              style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        IndicatorBar(fraction, sizeScale: spacingScale),
      ],
    );
  }
}

class _GoalsList extends StatelessWidget {
  const _GoalsList(this.reading);
  final IndicatorReading reading;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    final goals = [for (final entry in reading.entries) ?entry.goal];
    return Semantics(
      container: true,
      image: true,
      label: [for (final standing in goals) strings.goalSummary(standing)]
          .join('; '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            for (final standing in goals) ...[
              const Divider(height: 1),
              IndicatorGoalEntry(standing),
            ],
          ],
        ),
      ),
    );
  }
}
