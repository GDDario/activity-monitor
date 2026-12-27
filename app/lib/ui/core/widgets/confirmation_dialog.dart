import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

/// Asks a question with two named choices and answers whether [action] was
/// chosen. On wide windows the dialog is narrow and [action] stands out; on
/// compact ones it does so only when [filled].
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String cancel,
  required String action,
  String? body,
  bool filled = true,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        final wide = isWideWindow(context);
        final palette = ActivityPalette.of(context);
        final theme = Theme.of(context).textTheme;
        void answer(bool value) => Navigator.pop(context, value);
        return AlertDialog(
          constraints: wide ? const BoxConstraints(maxWidth: 420) : null,
          backgroundColor: wide ? palette.surface : null,
          shape: wide
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
              : null,
          // Large text can make even a short question taller than the window.
          scrollable: true,
          titleTextStyle: wide
              ? theme.headlineMedium?.copyWith(color: palette.primary)
              : null,
          contentTextStyle: wide
              ? theme.bodyMedium?.copyWith(color: palette.mutedInk)
              : null,
          title: Text(title),
          content: body == null ? null : Text(body),
          actions: [
            TextButton(onPressed: () => answer(false), child: Text(cancel)),
            if (wide || filled)
              FilledButton(onPressed: () => answer(true), child: Text(action))
            else
              TextButton(onPressed: () => answer(true), child: Text(action)),
          ],
        );
      },
    ) ??
    false;
