import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_dimensions.dart';

/// A dropdown whose entries wrap at any text size. It cannot be changed while
/// [onChanged] is `null`.
class GoalSelect<T> extends StatelessWidget {
  const GoalSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: DropdownButtonFormField<T>(
      // On wide windows the closed menu is as tall as the other fields; only
      // its open entries keep their room.
      selectedItemBuilder: isWideWindow(context)
          ? (context) => [for (final text in options.values) Text(text)]
          : null,
      key: ValueKey(value),
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      // A dense dropdown keeps one line, clipping larger or wrapped text.
      isDense: false,
      itemHeight: null,
      // A hint takes a touch target's height even while a value is shown.
      hint: isWideWindow(context) && options.containsKey(value)
          ? null
          : Text(label),
      items: [
        for (final MapEntry(key: option, value: text) in options.entries)
          DropdownMenuItem(
            value: option,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: isWideWindow(context) ? 10 : ActivitySpace.sm,
              ),
              child: Text(text),
            ),
          ),
      ],
      onChanged: onChanged == null ? null : (next) => onChanged!(next as T),
    ),
  );
}
