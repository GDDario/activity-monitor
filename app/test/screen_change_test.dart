import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/theme/wide_theme.dart';

/// Draws the frames that a change needs, without letting time pass.
Future<void> _pumpWithoutTime(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

void _expectOnly(WidgetTester tester, String shown, String gone) {
  expect(find.text(gone), findsNothing);
  expect(tester.getTopLeft(find.byKey(ValueKey(shown))), Offset.zero);
  expect(
    ModalRoute.of(tester.element(find.text(shown)))!.animation!.isCompleted,
    isTrue,
  );
  expect(tester.hasRunningAnimations, isFalse);
}

Widget _screen(String name) => Scaffold(
  key: ValueKey(name),
  body: Center(child: Text(name)),
);

void main() {
  for (final (size, width) in [('compact', 390.0), ('wide', 1200.0)]) {
    for (final dark in [false, true]) {
      testWidgets('screens change at once, $size dark=$dark (REQ-NAV-011)', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => _screen('first')),
            GoRoute(path: '/second', builder: (_, _) => _screen('second')),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
            builder: (_, child) => WideTheme(child: child!),
            routerConfig: router,
          ),
        );
        await tester.pumpAndSettle();

        router.go('/second');
        await _pumpWithoutTime(tester);
        _expectOnly(tester, 'second', 'first');

        final navigator = Navigator.of(tester.element(find.text('second')));
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => _screen('page')),
        );
        await _pumpWithoutTime(tester);
        _expectOnly(tester, 'page', 'second');

        navigator.pop();
        await _pumpWithoutTime(tester);
        _expectOnly(tester, 'second', 'page');
      }, variant: TargetPlatformVariant.all());
    }
  }
}
