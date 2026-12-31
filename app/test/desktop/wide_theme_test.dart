import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/widgets/desktop_header.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/dashboard/widgets/desktop_task_pane.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';

import 'first_run_app.dart';
import 'today_app.dart';
import 'wide_app.dart';

// Where the application runs with this layout, Flutter shrinks its controls.
const _linux = TargetPlatformVariant({TargetPlatform.linux});

/// Checks the height of the buttons within [scope] (REQ-DSK-028).
void _expectTargets(WidgetTester tester, Finder scope) {
  Iterable<Size> sizes(Type type) => tester
      .elementList(find.descendant(of: scope, matching: find.byType(type)))
      .map(
        (element) =>
            (find
                        .descendant(
                          of: find.byElementPredicate((e) => e == element),
                          matching: find.byType(Material),
                        )
                        .evaluate()
                        .first
                        .renderObject!
                    as RenderBox)
                .size,
      );
  for (final type in [FilledButton, OutlinedButton]) {
    for (final size in sizes(type)) {
      expect(size.height, greaterThanOrEqualTo(44), reason: '$type');
    }
  }
  for (final size in sizes(IconButton)) {
    expect(size.shortestSide, greaterThanOrEqualTo(48));
  }
}

Finder get _window => find.byType(MaterialApp);

void main() {
  testWidgets('wide buttons keep their size where the platform is compact', (
    tester,
  ) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester);
    expect(find.byType(OutlinedButton), findsWidgets);
    _expectTargets(tester, _window);

    // Popovers and dialogs too.
    await tester.tap(find.byTooltip('Open notifications'));
    // Its loading status keeps moving while no platform answers.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    _expectTargets(tester, _window);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New task'));
    await tester.pumpAndSettle();
    expect(find.text('Create task'), findsWidgets);
    _expectTargets(tester, _window);
    await app.close(tester);
  }, variant: _linux);

  testWidgets('the size of the buttons follows the window', (tester) async {
    final app = TodayApp()..add('First', minute: 660);
    await app.pump(tester, size: const Size(800, 600));
    VisualDensity density() =>
        Theme.of(tester.element(find.byType(Scaffold).first)).visualDensity;
    // Compact windows keep what the platform asks for.
    expect(density(), VisualDensity.compact);

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(density(), VisualDensity.standard);
    _expectTargets(tester, _window);

    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    expect(density(), VisualDensity.compact);
    await app.close(tester);
  }, variant: _linux);

  testWidgets('the first run keeps the size of its buttons', (tester) async {
    await pumpFirstRun(tester);
    expect(find.byType(FilledButton), findsWidgets);
    _expectTargets(tester, _window);
  }, variant: _linux);

  for (final size in [
    const Size(840, 600),
    const Size(1280, 720),
    const Size(1920, 1080),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('a message floats in the content area, clear of Undo, at '
          '${size.width.toInt()} and text $scale', (tester) async {
        final app = TodayApp()..add('First', minute: 660);
        await app.pump(tester, size: size, scale: scale);
        final done = find.byTooltip('Mark done: First');
        await tester.ensureVisible(done);
        await tester.pump();
        await tester.tap(done);
        await tester.pump();
        await tester.pump();
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
            .showSnackBar(const SnackBar(content: Text('Profile saved')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        final bar = tester.getRect(
          find
              .descendant(
                of: find.byType(SnackBar),
                matching: find.byType(Material),
              )
              .first,
        );
        final sidebar = tester.getRect(find.byType(DesktopSidebar));
        expect(bar.width, lessThanOrEqualTo(520));
        expect(bar.left, greaterThan(sidebar.right));
        expect(bar.right, lessThan(size.width));
        expect(bar.center.dx, closeTo((sidebar.right + size.width) / 2, 1));
        expect(find.text('Undo'), findsOneWidget);
        for (final other in [
          find.byType(TaskUndoBanner),
          find.byType(DesktopHeader),
        ]) {
          expect(
            bar.overlaps(tester.getRect(other)),
            isFalse,
            reason: '$other',
          );
        }
        // Undo can still be pressed.
        expect(find.text('Undo').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await app.close(tester);
      });
    }
  }

  testWidgets('a message on a compact window stays at its bottom', (
    tester,
  ) async {
    await WideApp().pump(tester, size: const Size(800, 600));
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
        .showSnackBar(const SnackBar(content: Text('Profile saved')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SnackBar)).width, 800);
    expect(find.byType(DesktopTaskPane), findsNothing);
  });
}
