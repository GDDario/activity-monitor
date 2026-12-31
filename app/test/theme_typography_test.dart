import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/theme/activity_theme.dart';

double _width(String family, FontWeight weight) {
  final painter = TextPainter(
    text: TextSpan(
      text: 'Rhythm of the day',
      style: TextStyle(fontFamily: family, fontWeight: weight, fontSize: 40),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  testWidgets('bundled editorial and interface fonts drive the theme', (
    tester,
  ) async {
    for (final theme in [ActivityTheme.light(), ActivityTheme.dark()]) {
      final text = theme.textTheme;
      expect(text.titleMedium!.fontFamily, 'Manrope');
      for (final style in [
        text.displayLarge,
        text.headlineLarge,
        text.headlineMedium,
        text.headlineSmall,
      ]) {
        expect(style!.fontFamily, 'Newsreader');
        // Unset weights fall back to the files' extra-light default.
        expect(style.fontWeight, isNotNull);
      }
      for (final style in [text.bodyMedium, text.labelLarge]) {
        expect(style!.fontFamily, 'Manrope');
        expect(style.fontWeight, isNotNull);
      }
    }
    await tester.runAsync(() async {
      for (final family in ['Newsreader', 'Manrope']) {
        final loader = FontLoader(family)
          ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
        await loader.load();
        await rootBundle.loadString('assets/fonts/OFL-$family.txt');
      }
    });
    for (final family in ['Newsreader', 'Manrope']) {
      expect(
        _width(family, FontWeight.w700),
        greaterThan(_width(family, FontWeight.w400)),
        reason: '$family weights must render distinctly',
      );
    }
  });
}
