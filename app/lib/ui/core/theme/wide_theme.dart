import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/tasks/widgets/undo_bar.dart';

/// Adapts the theme to wide windows, above every route so that dialogs and
/// popovers follow. Compact windows keep the theme as it is.
class WideTheme extends StatelessWidget {
  const WideTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The same widget for both, which keeps the routes when resizing.
    return Theme(
      data: isWideWindow(context) ? _wide(context, theme) : theme,
      child: child,
    );
  }

  ThemeData _wide(BuildContext context, ThemeData theme) {
    // A message is a bar as wide as Undo's, centered beside the sidebar and
    // above where Undo shows.
    final content = MediaQuery.widthOf(context) - DesktopSidebar.width;
    final side = max(16.0, (content - UndoBarOverlay.maxWidth) / 2);
    return theme.copyWith(
      // Linux, macOS and Windows would shrink the controls (REQ-DSK-028).
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: EdgeInsets.fromLTRB(
          DesktopSidebar.width + side,
          0,
          side,
          UndoBarOverlay.inset(context),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
