import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

/// A small label over a serif value.
class SummaryFact extends StatelessWidget {
  const SummaryFact({
    super.key,
    required this.name,
    required this.value,
    this.underlined = false,
  });
  final String name, value;

  /// Marks a value that leads somewhere.
  final bool underlined;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: theme.labelMedium?.copyWith(color: palette.subtleText),
        ),
        Text(
          value,
          style: theme.headlineSmall?.copyWith(
            decoration: underlined ? TextDecoration.underline : null,
            decorationColor: palette.completionInk,
          ),
        ),
      ],
    );
  }
}
