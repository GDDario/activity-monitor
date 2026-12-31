import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

/// A list with the details of its selected item beside it, when both fit. The
/// focus goes through the whole list, then through the details.
class SplitView extends StatelessWidget {
  const SplitView({
    super.key,
    required this.widths,
    required this.list,
    this.details,
  });

  final SplitWidths widths;

  /// Without room for the pane, selecting an item must open its details as on
  /// compact windows.
  final Widget Function(BuildContext context, bool hasRoom) list;

  /// Scrolled by the pane, so it must not scroll itself. No pane is shown
  /// without it.
  final Widget? details;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
      final hasRoom =
          constraints.maxWidth >= (widths.details + widths.minList) * scale;
      final palette = ActivityPalette.of(context);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: FocusTraversalGroup(child: list(context, hasRoom))),
          if (hasRoom && details != null)
            SizedBox(
              width: widths.details * scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.canvas,
                  border: Border(left: BorderSide(color: palette.border)),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: FocusTraversalGroup(
                    child: SingleChildScrollView(
                      primary: false,
                      child: details,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
