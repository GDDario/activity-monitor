import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/ui/core/widgets/loaders.dart';

void main() {
  testWidgets(
    'fast results skip feedback and repeated loads share the minimum interval',
    (tester) async {
      Future<void> show(bool busy) => tester.pumpWidget(
        MaterialApp(
          home: LoadingRegion(
            loading: busy,
            label: 'Loading',
            placeholder: const QuietThread(),
            child: const Text('Ready'),
          ),
        ),
      );
      await show(true);
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.byType(QuietThread), findsNothing);
      await show(false);
      expect(find.text('Ready'), findsOneWidget);
      await show(true);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      await show(false);
      await tester.pump(const Duration(milliseconds: 200));
      await show(true);
      await tester.pump(const Duration(milliseconds: 299));
      await show(false);
      expect(find.byType(QuietThread), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Ready'), findsOneWidget);
    },
  );
  testWidgets('reduced motion leaves no repeating animation', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Column(
            children: [
              RhythmRing(),
              LoadingRows(),
              QuietThread(),
              LoadingCard(),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
  testWidgets(
    'work before a surface opens shows inline status only when slow',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Text('Screen');
            },
          ),
        ),
      );
      final fast = Completer<int>();
      final fastResult = whileLoading(context, 'Opening', () => fast.future);
      await tester.pump(const Duration(milliseconds: 299));
      fast.complete(1);
      expect(await fastResult, 1);
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byType(LoadingStatus), findsNothing);

      final slow = Completer<int>();
      var done = false;
      unawaited(
        whileLoading(
          context,
          'Opening',
          () => slow.future,
        ).then((_) => done = true),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LoadingStatus), findsOneWidget);
      expect(find.bySemanticsLabel('Opening'), findsOneWidget);
      slow.complete(2);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(LoadingStatus), findsOneWidget);
      expect(done, isFalse);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byType(LoadingStatus), findsNothing);
      expect(done, isTrue);
    },
  );
}
