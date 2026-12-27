import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task_result.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/dashboard/home_localizations.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';
import 'package:app/ui/tasks/task_localizations.dart';

/// Adds a task for today from its title alone (REQ-DSK-011).
class DesktopQuickAdd extends StatefulWidget {
  const DesktopQuickAdd({
    super.key,
    required this.onSubmit,
    this.enabled = true,
    this.draft = '',
    this.onDraft,
  });

  /// What was typed before this field existed, and each change to it.
  final String draft;
  final ValueChanged<String>? onDraft;
  final Future<QuickAddResult?> Function(String title) onSubmit;
  final bool enabled;

  @override
  State<DesktopQuickAdd> createState() => _DesktopQuickAddState();
}

class _DesktopQuickAddState extends State<DesktopQuickAdd> {
  late final _text = TextEditingController(text: widget.draft);
  final _focus = FocusNode();
  QuickAddResult? _result;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(String title) async {
    final result = await widget.onSubmit(title);
    if (!mounted || result == null) return;
    setState(() => _result = result);
    // Keeps what was typed while the task was being saved.
    if (result.failure == null && _text.text == title) _text.clear();
  }

  String? _message(BuildContext context) {
    final home = HomeLocalizations.of(context);
    final failure = _result?.failure;
    if (failure != null) {
      return failure.code == TaskFailureCode.validation
          ? home.text('quickAddTooLong')
          : TaskLocalizations.of(context).failure(failure);
    }
    return _result?.hidden == true ? home.text('quickAddHidden') : null;
  }

  @override
  Widget build(BuildContext context) {
    final home = HomeLocalizations.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final message = _message(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _focus.hasFocus ? palette.primary : palette.outline,
              width: _focus.hasFocus ? 2 : 1,
            ),
          ),
          child: Row(
            spacing: 12,
            children: [
              Icon(Icons.add, size: 18, color: palette.primary),
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  textInputAction: TextInputAction.done,
                  // Replaces the default, which leaves the field.
                  onEditingComplete: () {},
                  onSubmitted: _submit,
                  style: theme.bodyMedium,
                  onChanged: (text) {
                    widget.onDraft?.call(text);
                    if (_result != null) setState(() => _result = null);
                  },
                  decoration: InputDecoration(
                    hintText: home.text('quickAdd'),
                    hintStyle: theme.bodyMedium?.copyWith(
                      color: palette.subtleText,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                  ),
                ),
              ),
              Text(
                home.text('enterToSave'),
                style: theme.labelMedium?.copyWith(color: palette.subtleText),
              ),
            ],
          ),
        ),
        if (message != null)
          Semantics(
            liveRegion: true,
            child: Text(message, style: theme.bodySmall),
          ),
      ],
    );
  }
}
