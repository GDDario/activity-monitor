import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the application's fonts, for checks that depend on the width of text.
Future<void> loadAppFonts() async {
  for (final family in ['Manrope', 'Newsreader']) {
    final bytes = File('assets/fonts/$family.ttf').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}
