import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

/// Names and their values, one pair per line.
class NamedValues extends StatelessWidget {
  const NamedValues({super.key, required this.values, this.nameWidth = 96});
  final List<(String, String)> values;

  /// At normal text size.
  final double nameWidth;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: ActivityPalette.of(context).subtleText);
    final width = MediaQuery.textScalerOf(context).scale(nameWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final (name, value) in values)
          MergeSemantics(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final label = Text(name, style: muted);
                final content = Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                );
                // Enlarged text stacks the value under its name.
                if (width > constraints.maxWidth / 2.5) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [label, content],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    SizedBox(width: width, child: label),
                    Expanded(child: content),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
