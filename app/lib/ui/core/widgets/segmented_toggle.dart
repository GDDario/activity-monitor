import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

/// A segmented control: a single choice among a few.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.name,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.expanded = false,
    this.tall = false,
    this.itemKey,
  });

  /// A key for each choice.
  final Key Function(T)? itemKey;

  /// Prefixes the keys of its parts.
  final String name;

  /// At least two, in the order shown.
  final List<T> values;
  final T selected;
  final String Function(T) label;

  /// The choices are unavailable while this is `null`.
  final ValueChanged<T>? onChanged;

  /// Takes the whole width instead of that of its labels.
  final bool expanded;

  /// The rail takes the control's whole height, so that labels may wrap.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.labelLarge!;
    // A point smaller where long labels share the width.
    final labelStyle = tall ? base.copyWith(fontSize: 13) : base;
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(labelStyle.fontSize!) *
        (labelStyle.height ?? 1);
    return Stack(
      key: ValueKey('$name-toggle'),
      alignment: Alignment.center,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: tall ? 0 : null,
          bottom: tall ? 0 : null,
          child: SizedBox(
            height: tall ? null : labelHeight + 12,
            child: DecoratedBox(
              key: ValueKey('$name-rail'),
              decoration: ShapeDecoration(
                color: ActivityPalette.of(context).surfaceStrong,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: ActivityPalette.of(context).outline
                        .withValues(alpha: .3),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: AnimatedAlign(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeInOutCubic,
                  alignment: AlignmentDirectional(
                    2 * values.indexOf(selected) / (values.length - 1) - 1,
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / values.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      key: ValueKey('$name-indicator'),
                      decoration: ShapeDecoration(
                        color: ActivityPalette.of(context).surface,
                        shape: const StadiumBorder(),
                        shadows: [
                          BoxShadow(
                            color: ActivityPalette.of(context).ink
                                .withValues(alpha: .12),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SegmentedButton<T>(
          segments: [
            for (final value in values)
              ButtonSegment(
                value: value,
                label: Padding(
                  key: itemKey?.call(value),
                  // Wrapping labels keep more of their segment's width.
                  padding: EdgeInsets.symmetric(
                    horizontal: tall ? 0 : 12,
                    vertical: 4,
                  ),
                  child: Text(label(value), textAlign: TextAlign.center),
                ),
              ),
          ],
          selected: {selected},
          expandedInsets: expanded ? EdgeInsets.zero : null,
          showSelectedIcon: false,
          style: ButtonStyle(
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const WidgetStatePropertyAll(EdgeInsets.all(2)),
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            splashFactory: NoSplash.splashFactory,
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? ActivityPalette.of(context).primary
                  : ActivityPalette.of(context).mutedInk,
            ),
            side: const WidgetStatePropertyAll(BorderSide.none),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            textStyle: WidgetStateProperty.resolveWith(
              (states) => labelStyle.copyWith(
                decoration: states.contains(WidgetState.focused)
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
          onSelectionChanged: onChanged == null
              ? null
              : (selection) => onChanged!(selection.single),
        ),
      ],
    );
  }
}
