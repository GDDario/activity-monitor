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
    this.helps = const {},
    this.headings = const {},
  });
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  /// A line explaining each entry of the open menu.
  final Map<T, String> helps;

  /// A title of the open menu, above the entry that starts a group.
  final Map<T, String> headings;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: DropdownButtonFormField<T>(
      // On wide windows the closed menu is as tall as the other fields; only
      // its open entries keep their room.
      selectedItemBuilder:
          isWideWindow(context) || helps.isNotEmpty || headings.isNotEmpty
          ? (context) => [
              for (final MapEntry(key: option, value: text)
                  in options.entries) ...[
                if (headings.containsKey(option)) const SizedBox.shrink(),
                Text(text),
              ],
            ]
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
        for (final MapEntry(key: option, value: text) in options.entries) ...[
          if (headings[option] case final heading?)
            DropdownMenuItem(
              enabled: false,
              child: Semantics(
                header: true,
                child: Text(
                  heading,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
          DropdownMenuItem(
            value: option,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: isWideWindow(context) ? 10 : ActivitySpace.sm,
              ),
              child: helps[option] == null
                  ? Text(text)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(text),
                        Text(
                          helps[option]!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ],
      onChanged: onChanged == null ? null : (next) => onChanged!(next as T),
    ),
  );
}
