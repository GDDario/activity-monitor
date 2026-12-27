import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/widgets/confirmation_dialog.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/tracking/tracking_strings.dart';

Future<bool> confirmTrackingDiscard(BuildContext context, bool dirty) async {
  if (!dirty) return true;
  final l = TrackingStrings.of(context);
  return confirm(
    context,
    title: l.tr('Discard unsaved changes?', 'Descartar alterações não salvas?'),
    body: isWideWindow(context)
        ? l.tr(
            'Your unsaved changes will be lost.',
            'Suas alterações não salvas serão perdidas.',
          )
        : null,
    cancel: l.tr('Keep editing', 'Continuar editando'),
    action: l.tr('Discard', 'Descartar'),
    filled: false,
  );
}

class TrackingSurface extends StatelessWidget {
  const TrackingSurface({
    super.key,
    required this.title,
    required this.child,
    required this.onClose,
    this.footer,
    this.kicker,
    this.subtitle,
    this.busy = false,
    this.dirty = false,
    this.maxWidth,
    this.fillsBody = false,
  });
  final String title;
  final Widget child;
  final VoidCallback onClose;
  final Widget? footer;
  final String? kicker, subtitle;
  final bool busy, dirty;

  /// Of an editor on wide windows, which is then only as tall as its content.
  final double? maxWidth;

  /// Whether [child] of a wide editor lays out and scrolls itself.
  final bool fillsBody;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final editor = maxWidth != null && isWideWindow(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context);
    final strings = TrackingStrings.of(context);
    return PopScope(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) onClose();
      },
      child: Dialog(
        backgroundColor: editor ? palette.surface : palette.canvas,
        clipBehavior: editor ? Clip.antiAlias : null,
        shape: editor
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
            : null,
        insetPadding: editor
            ? editorDialogInset
            : EdgeInsets.symmetric(
                horizontal: wide ? 32 : 0,
                vertical: wide ? 24 : 0,
              ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: editor ? maxWidth! : 720,
            maxHeight: MediaQuery.sizeOf(context).height - (wide ? 48 : 0),
          ),
          child: SafeArea(
            child: Theme(
              data: editor ? wideDialogTheme(theme) : theme,
              child: Column(
                mainAxisSize: editor ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Padding(
                    padding: editor
                        ? const EdgeInsets.fromLTRB(28, 20, 16, 4)
                        : const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (kicker != null)
                                Text(
                                  kicker!,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    letterSpacing: .8,
                                  ),
                                ),
                              // Large text on a narrow window would break
                              // a long word of the title.
                              MediaQuery.withClampedTextScaling(
                                maxScaleFactor: narrow ? 1.7 : double.infinity,
                                child: Text(
                                  title,
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(color: palette.primary),
                                ),
                              ),
                              if (subtitle != null)
                                Text(
                                  subtitle!,
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: strings.text('close'),
                          onPressed: busy ? null : onClose,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  if (editor)
                    const SizedBox.shrink()
                  else
                    const Divider(height: 1),
                  Flexible(
                    fit: editor ? FlexFit.loose : FlexFit.tight,
                    // Tab finishes the form before it goes to the footer.
                    child: FocusTraversalGroup(
                      child: AbsorbPointer(
                        absorbing: busy,
                        child: editor && fillsBody
                            ? child
                            : SingleChildScrollView(
                                padding: editor
                                    ? const EdgeInsets.fromLTRB(28, 16, 28, 24)
                                    : const EdgeInsets.all(20),
                                child: child,
                              ),
                      ),
                    ),
                  ),
                  if (editor)
                    EditorDialogActions(
                      cancelLabel: strings.text('cancel'),
                      onCancel: busy ? null : onClose,
                      action: footer,
                    )
                  else if (footer != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        border: Border(top: BorderSide(color: palette.border)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: SizedBox(width: double.infinity, child: footer!),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
