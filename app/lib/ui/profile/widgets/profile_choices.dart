import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/widgets/segmented_toggle.dart';

/// One preference of the profile as a segmented control, on wide windows.
class ProfileChoice<T> extends StatelessWidget {
  const ProfileChoice({
    super.key,
    required this.name,
    required this.title,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  /// Prefixes the keys of the control's parts.
  final String name;

  /// Names the group to assistive technology.
  final String title;
  final List<T> values;
  final T selected;
  final String Function(T) label;

  /// The choices are unavailable while this is `null`.
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: title,
    child: SegmentedToggle(
      name: name,
      values: values,
      selected: selected,
      label: label,
      expanded: true,
      tall: true,
      onChanged: onSelected,
    ),
  );
}
