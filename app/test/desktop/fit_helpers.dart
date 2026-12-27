import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One combination of window, language, theme and text size.
typedef FitConfig = ({Size size, bool pt, bool dark, double scale});

const wideSizes = [Size(840, 600), Size(1280, 720), Size(1920, 1080)];

/// Both languages at both text sizes, each in both themes.
const fitLooks = [
  (pt: false, dark: false, scale: 1.0),
  (pt: false, dark: true, scale: 2.0),
  (pt: true, dark: false, scale: 1.0),
  (pt: true, dark: true, scale: 2.0),
];

/// The name of the case of [screen] in [c].
String fitName(String screen, FitConfig c) =>
    '$screen fits ${c.size.width.toInt()}x${c.size.height.toInt()} '
    '${c.pt ? 'pt-BR' : 'en'} ${c.dark ? 'dark' : 'light'} at '
    'text ${c.scale}';

/// The label in the language of [c].
String inLanguage(FitConfig c, String en, String pt) => c.pt ? pt : en;

/// Scrolls to each target and checks that the pointer gets to it.
Future<void> reach(WidgetTester tester, List<Finder> targets) async {
  expect(tester.takeException(), isNull);
  for (final target in targets) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget, reason: '$target');
  }
  expect(tester.takeException(), isNull);
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder buttonLabelled(String label) => find.ancestor(
  of: find.text(label),
  matching: find.bySubtype<ButtonStyleButton>(),
);
