import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/ui/core/theme/activity_palette.dart';

/// The calm color behind a result in words.
Color goalResultColor(ActivityPalette palette, GoalResult? result) =>
    switch (result) {
      GoalResult.met || GoalResult.exceeded => palette.selectedBadge,
      GoalResult.notMet => palette.mediumBadge,
      _ => palette.neutralBadge,
    };

/// A pill-shaped badge of a goal; its words carry the meaning.
class GoalPill extends StatelessWidget {
  const GoalPill(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color ?? ActivityPalette.of(context).neutralBadge,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(label, style: Theme.of(context).textTheme.labelMedium),
  );
}

/// The progress bar, read aloud as [label].
class GoalBar extends StatelessWidget {
  const GoalBar({super.key, required this.percent, required this.label});

  final double percent;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Semantics(
      container: true,
      image: true,
      label: label,
      child: ExcludeSemantics(
        child: LinearProgressIndicator(
          value: math.min(percent / 100, 1),
          minHeight: 8,
          borderRadius: BorderRadius.circular(99),
          color: palette.primary,
          backgroundColor: palette.surfaceStrong,
        ),
      ),
    );
  }
}
