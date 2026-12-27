import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/widgets/split_view.dart';

const _list = ValueKey('list'), _details = ValueKey('details');

Future<List<bool>> _pump(
  WidgetTester tester, {
  required double width,
  double scale = 1,
  bool dark = false,
  Widget? details = const SizedBox(key: _details, height: 2000),
}) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final reported = <bool>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 600),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: SplitView(
            widths: SplitWidths.standard,
            list: (context, hasRoom) {
              reported.add(hasRoom);
              return const SizedBox.expand(key: _list);
            },
            details: details,
          ),
        ),
      ),
    ),
  );
  return reported;
}

void main() {
  test('the screens use the planned widths', () {
    expect(
      [
        for (final w in [
          SplitWidths.standard,
          SplitWidths.calendar,
          SplitWidths.progress,
          SplitWidths.taskTypes,
        ])
          (w.details, w.minList),
      ],
      [(336, 520), (300, 700), (400, 520), (420, 520)],
    );
  });

  testWidgets('a window is wide from 840 pixels', (tester) async {
    for (final (width, wide) in [(839.0, false), (840.0, true)]) {
      late bool result;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: Size(width, 600)),
          child: Builder(
            builder: (context) {
              result = isWideWindow(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(result, wide);
    }
  });

  testWidgets('shows the pane beside the list when both fit', (tester) async {
    final reported = await _pump(tester, width: 856);
    expect(reported.last, isTrue);
    expect(tester.getSize(find.byKey(_list)).width, 520);
    expect(
      tester.getTopLeft(find.byKey(_details)).dx,
      greaterThanOrEqualTo(520),
    );
    expect(tester.getTopRight(find.byKey(_details)).dx, 856);
  });

  testWidgets('shows the list only and reports it without room', (
    tester,
  ) async {
    final reported = await _pump(tester, width: 855);
    expect(reported.last, isFalse);
    expect(find.byKey(_details), findsNothing);
    expect(tester.getSize(find.byKey(_list)).width, 855);
  });

  testWidgets('doubled text needs doubled widths', (tester) async {
    expect((await _pump(tester, width: 1711, scale: 2)).last, isFalse);
    expect(find.byKey(_details), findsNothing);
    expect((await _pump(tester, width: 1712, scale: 2)).last, isTrue);
    expect(tester.getSize(find.byKey(_list)).width, 1040);
  });

  testWidgets('smaller text does not narrow the thresholds', (tester) async {
    expect((await _pump(tester, width: 855, scale: .5)).last, isFalse);
  });

  testWidgets('without details the list takes the width', (tester) async {
    final reported = await _pump(tester, width: 1000, details: null);
    expect(reported.last, isTrue);
    expect(tester.getSize(find.byKey(_list)).width, 1000);
  });

  for (final dark in [false, true]) {
    testWidgets('the pane scrolls on its own on the canvas dark=$dark', (
      tester,
    ) async {
      await _pump(tester, width: 1000, dark: dark);
      final top = tester.getTopLeft(find.byKey(_details)).dy;
      await tester.dragFrom(const Offset(900, 500), const Offset(0, -300));
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(_details)).dy, lessThan(top));
      expect(tester.getTopLeft(find.byKey(_list)).dy, 0);
      final palette = ActivityPalette(dark: dark);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: find.byKey(_details),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, palette.canvas);
      expect((decoration.border! as Border).left.color, palette.border);
    });
  }
}
