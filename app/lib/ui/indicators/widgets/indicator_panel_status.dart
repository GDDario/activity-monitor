import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/indicators/indicator_strings.dart';

class IndicatorLoading extends StatelessWidget {
  const IndicatorLoading({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: CircularProgressIndicator(
      semanticsLabel: IndicatorStrings.of(context).loading,
    ),
  );
}

class IndicatorUnavailable extends StatelessWidget {
  const IndicatorUnavailable({
    super.key,
    required this.hasValues,
    required this.onRetry,
  });

  final bool hasValues;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ActivityPalette.of(context).surfaceStrong,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(strings.unavailable(hasValues: hasValues)),
            ),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(strings.retry),
            ),
          ],
        ),
      ),
    );
  }
}
