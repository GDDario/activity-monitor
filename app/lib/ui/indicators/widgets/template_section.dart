import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/panel_template.dart';
import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/widgets/indicator_editor_frame.dart';

/// The templates of one group under its heading.
class TemplateSection extends StatelessWidget {
  const TemplateSection({super.key, required this.group, required this.child});

  final TemplateGroup group;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: IndicatorEditorLabel(
        IndicatorStrings.of(context).templateGroup(group),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          heading,
          // Cards sharing a row also share its height.
          if (constraints.hasBoundedHeight) Expanded(child: child) else child,
        ],
      ),
    );
  }
}
