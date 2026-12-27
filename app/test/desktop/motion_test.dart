import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/core/widgets/intermittent_motion.dart';
import 'package:app/ui/core/widgets/living_mark.dart';
import 'package:app/ui/profile/widgets/welcome_plant.dart';

Duration _ms(int value) => Duration(milliseconds: value);

List<double> _plant(int ms) {
  final p = plantPose(_ms(ms));
  return [p.stem, p.low, p.left, p.right, p.top];
}

List<double> _mark(int ms) {
  final p = markPose(_ms(ms));
  return [p.first, p.second, p.third];
}

Matcher _near(List<double> values) => pairwiseCompare<double, double>(
  values,
  (expected, actual) => (expected - actual).abs() < 0.006,
  'within 0.006 degrees of',
);

Matcher _between(int from, int to) => predicate<Duration>(
  (d) => d > _ms(from) && d < _ms(to),
  'in $from..$to ms',
);

const _still = [0.0, 0.0, 0.0, 0.0, 0.0];

/// Disposal matters: the framework fails a test that leaves a timer behind.
Widget _host(Widget child, {bool reduced = false, bool ticking = true}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(
          enabled: ticking,
          child: Center(child: SizedBox(width: 360, child: child)),
        ),
      ),
    );

void main() {
  group('plant pose', () {
    test('matches the approved drawing through both movements', () {
      expect(_plant(500), _near([1.26, 3.77, 2.59, -1.03, 0.06]));
      expect(_plant(2300), _near([2.57, 10.21, 8.26, -6.31, 2.09]));
      expect(_plant(7600), _near([2.5, 2.59, 2.02, 1.85, 1.46]));
      expect(_plant(9100), _near([-1.28, -0.28, 0.39, 3.11, 5.44]));
      expect(_plant(10300), _near([-0.04, 0.04, 0.17, 0.42, 0.84]));
    });

    test('rests for about 3 s after each movement', () {
      for (final rest in [(4000, 7000), (10980, 14000)]) {
        for (var ms = rest.$1; ms <= rest.$2; ms += 10) {
          expect(_plant(ms % 14000), _near(_still), reason: 'at $ms ms');
        }
      }
    });

    test('has no jump anywhere, including where movements meet rests', () {
      var before = _plant(0);
      for (var ms = 4; ms <= 14000; ms += 4) {
        final after = _plant(ms % 14000);
        for (var part = 0; part < after.length; part++) {
          expect(
            (after[part] - before[part]).abs(),
            lessThan(0.6),
            reason: 'part $part at $ms ms',
          );
        }
        before = after;
      }
    });
  });

  group('mark pose', () {
    test('sways the leaves through the approved keyframes', () {
      // 8, 18 and 27 percent of the 14 s cycle.
      expect(_mark(1120)[0], closeTo(-9, 0.001));
      expect(_mark(1120)[1], closeTo(9, 0.001));
      expect(_mark(2520)[0], closeTo(5.4, 0.001));
      expect(_mark(3780)[1], closeTo(2.25, 0.001));
    });

    test('the third leaf follows 0.2 s later', () {
      expect(_mark(200)[2], closeTo(0, 0.001));
      expect(_mark(1320)[2], closeTo(6, 0.001));
    });

    test('rests for the remainder of the cycle without jumping', () {
      for (var ms = 5240; ms <= 14000; ms += 10) {
        expect(_mark(ms % 14000), _near([0, 0, 0]), reason: 'at $ms ms');
      }
      var before = _mark(0);
      for (var ms = 4; ms <= 14000; ms += 4) {
        final after = _mark(ms % 14000);
        for (var leaf = 0; leaf < 3; leaf++) {
          expect((after[leaf] - before[leaf]).abs(), lessThan(0.2));
        }
        before = after;
      }
    });
  });

  group('intermittent motion', () {
    late ValueListenable<Duration> at;
    Widget motion({bool reduced = false, bool ticking = true}) => _host(
      IntermittentMotion(
        cycle: _ms(10000),
        startsAt: _ms(9000),
        bursts: [
          (from: _ms(0), to: _ms(2000)),
          (from: _ms(5000), to: _ms(6000)),
        ],
        builder: (_, value) {
          at = value;
          return const SizedBox();
        },
      ),
      reduced: reduced,
      ticking: ticking,
    );

    /// Lets [ms] pass the way an idle application does, then draws a frame.
    Future<void> wait(WidgetTester tester, int ms) async {
      for (var passed = 0; passed < ms; passed += 100) {
        await tester.pump(_ms(100));
      }
    }

    testWidgets('moves in each burst and requests no frames between them', (
      tester,
    ) async {
      await tester.pumpWidget(motion());
      expect(tester.binding.hasScheduledFrame, isFalse);
      await wait(tester, 1500);
      expect(tester.binding.hasScheduledFrame, isTrue);
      expect(at.value, _between(0, 2000));
      await wait(tester, 2000);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await wait(tester, 3000);
      expect(at.value, _between(5000, 6000));
      await wait(tester, 1000);
      expect(tester.binding.hasScheduledFrame, isFalse);
      // The cycle starts over.
      await wait(tester, 4000);
      expect(at.value, _between(0, 2000));
      expect(tester.binding.hasScheduledFrame, isTrue);
    });

    testWidgets('stays still with reduced motion, also when asked midway', (
      tester,
    ) async {
      await tester.pumpWidget(motion(reduced: true));
      await wait(tester, 12000);
      expect(at.value, _ms(9000));
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(motion());
      await wait(tester, 1500);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(motion(reduced: true));
      await tester.pump();
      expect(at.value, _ms(9000));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('stops while tickers are off or the application is hidden', (
      tester,
    ) async {
      await tester.pumpWidget(motion());
      await wait(tester, 1500);
      await tester.pumpWidget(motion(ticking: false));
      await tester.pump();
      expect(at.value, _ms(9000));
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(motion());
      await wait(tester, 1500);
      expect(tester.binding.hasScheduledFrame, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      expect(at.value, _ms(9000));
      await wait(tester, 12000);
      expect(at.value, _ms(9000));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await wait(tester, 1500);
      expect(at.value, isNot(_ms(9000)));
    });
  });

  for (final (name, drawing) in [
    ('mark', const LivingMark(color: Colors.green) as Widget),
    ('plant', const WelcomePlant(color: Colors.green)),
  ]) {
    testWidgets('the $name moves after a pause and is not announced', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(drawing));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(
        find.descendant(
          of: find.byWidget(drawing),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      expect(await tester.pumpAndSettle(), 1);
      for (var i = 0; i < 25; i++) {
        await tester.pump(_ms(100));
      }
      expect(tester.binding.hasScheduledFrame, isTrue);
      // Removed while moving: nothing may stay pending.
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('the $name is still with reduced motion', (tester) async {
      await tester.pumpWidget(_host(drawing, reduced: true));
      for (var i = 0; i < 160; i++) {
        await tester.pump(_ms(100));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });
  }
}
