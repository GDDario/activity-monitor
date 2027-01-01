import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

class IndicatorEditorFrame extends StatefulWidget {
  const IndicatorEditorFrame({
    super.key,
    required this.title,
    required this.maxWidth,
    required this.isDirty,
    required this.busy,
    required this.action,
    required this.onSave,
    required this.child,
    this.subtitle,
    this.columns = false,
  });

  final String title, action;
  final String? subtitle;
  final double maxWidth;
  final bool Function() isDirty;
  final bool busy, columns;
  final VoidCallback? onSave;
  final Widget child;

  @override
  State<IndicatorEditorFrame> createState() => _IndicatorEditorFrameState();
}

class _IndicatorEditorFrameState extends State<IndicatorEditorFrame> {
  bool _confirming = false;

  Future<void> _close() async {
    if (widget.busy || _confirming) return;
    _confirming = true;
    final close = await confirmTrackingDiscard(context, widget.isDirty());
    _confirming = false;
    if (close && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
    // A scope keeps the focus, and so Escape, inside the dialog when the
    // focused control is removed or disabled.
    child: FocusScope(
      autofocus: true,
      child: TrackingSurface(
        maxWidth: widget.maxWidth,
        fillsBody: widget.columns,
        title: widget.title,
        subtitle: widget.subtitle,
        busy: widget.busy,
        dirty: widget.isDirty(),
        onClose: _close,
        footer: FilledButton(
          onPressed: widget.busy ? null : widget.onSave,
          child: Text(widget.action),
        ),
        child: widget.child,
      ),
    ),
  );
}

class IndicatorEditorLabel extends StatelessWidget {
  const IndicatorEditorLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: ActivityPalette.of(context).subtleText),
  );
}

class IndicatorEditorField extends StatelessWidget {
  const IndicatorEditorField({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [IndicatorEditorLabel(label), child],
  );
}

class IndicatorEditorNotice extends StatelessWidget {
  const IndicatorEditorNotice(
    this.message, {
    super.key,
    this.action,
    this.onAction,
  });

  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(message)),
      if (action case final label?)
        TextButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.refresh),
          label: Text(label),
        ),
    ],
  );
}

class IndicatorChoiceCard<T> extends StatelessWidget {
  const IndicatorChoiceCard({
    super.key,
    required this.value,
    required this.selected,
    required this.title,
    this.subtitle,
    this.sample,
  });

  final T value;
  final bool selected;
  final Widget title;
  final Widget? subtitle, sample;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    const radius = BorderRadius.all(Radius.circular(12));
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? palette.primary : palette.outline,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      color: selected
          ? Color.alphaBlend(
              palette.primary.withValues(alpha: .10),
              palette.surface,
            )
          : palette.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sample case final sample?)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: sample,
                ),
              ),
            ),
          RadioListTile<T>(
            value: value,
            title: title,
            subtitle: subtitle,
            dense: true,
            horizontalTitleGap: 4,
            minVerticalPadding: sample == null ? 13 : 6,
            shape: const RoundedRectangleBorder(borderRadius: radius),
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          ),
        ],
      ),
    );
  }
}

Widget indicatorNameField({
  Key? key,
  required IndicatorStrings strings,
  required String label,
  required TextEditingController controller,
  required ValueChanged<String> onChanged,
  required bool invalid,
  String? hint,
}) => IndicatorEditorField(
  key: key,
  label: label,
  child: Semantics(
    label: label,
    child: TextFormField(
      controller: controller,
      textCapitalization: TextCapitalization.sentences,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        // The automatic name is read whole, however long the source is.
        hintMaxLines: 8,
        errorText: invalid ? strings.nameError : null,
        errorMaxLines: 3,
      ),
    ),
  ),
);
