import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_dimensions.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

/// The room between a wide editor dialog and the window's edges.
const editorDialogInset = EdgeInsets.symmetric(horizontal: 32, vertical: 24);

/// Width of the two-column editors.
const twoColumnDialogWidth = 860.0;

/// Whether [EditorColumns] fits a dialog of [twoColumnDialogWidth] in this
/// window at the current text size.
bool editorColumnsFit(BuildContext context) =>
    min(
      twoColumnDialogWidth,
      MediaQuery.sizeOf(context).width - editorDialogInset.horizontal,
    ) >=
    680 * max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

/// The theme inside a wide dialog: typed text at body size, in compact fields.
ThemeData wideDialogTheme(ThemeData theme) => theme.copyWith(
  textTheme: theme.textTheme.copyWith(bodyLarge: theme.textTheme.bodyMedium),
  inputDecorationTheme: theme.inputDecorationTheme.copyWith(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  ),
);

/// The body of a two-column editor: what it is on the left, and when it happens
/// or how it is measured on a muted right column. Both scroll together.
class EditorColumns extends StatelessWidget {
  const EditorColumns({
    super.key,
    required this.left,
    required this.right,
    this.rightWidth = 340,
  });

  final Widget left, right;
  final double rightWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    return Stack(
      children: [
        // The right column's color also reaches below its content.
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: rightWidth,
          child: ColoredBox(color: palette.surfaceMuted),
        ),
        SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                  child: left,
                ),
              ),
              SizedBox(
                width: rightWidth,
                child: Material(
                  color: palette.surfaceMuted,
                  child: Theme(
                    data: theme.copyWith(
                      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                        fillColor: palette.surface,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(ActivitySpace.lg),
                      child: right,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The footer of a wide editor: Cancel and the one main action, at the right.
class EditorDialogActions extends StatelessWidget {
  const EditorDialogActions({
    super.key,
    required this.cancelLabel,
    required this.onCancel,
    this.action,
  });

  final String cancelLabel;
  final VoidCallback? onCancel;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: ActivityPalette.of(context).border),
      ),
    ),
    child: Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: ActivitySpace.sm,
      runSpacing: ActivitySpace.sm,
      children: [
        TextButton(onPressed: onCancel, child: Text(cancelLabel)),
        ?action,
      ],
    ),
  );
}
