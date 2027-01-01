import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

class IndicatorBar extends StatelessWidget {
  const IndicatorBar(this.fraction, {super.key, this.sizeScale = 1});

  final double fraction, sizeScale;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return LinearProgressIndicator(
      value: fraction.clamp(0, 1),
      color: palette.soloIndicator,
      backgroundColor: palette.surfaceStrong,
      minHeight: 8 * sizeScale,
      borderRadius: BorderRadius.circular(8),
      trackGap: 0,
      stopIndicatorRadius: 0,
    );
  }
}
