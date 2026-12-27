import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:app/ui/core/widgets/intermittent_motion.dart';

const _cycle = Duration(seconds: 14);
const _thirdLeafDelay = Duration(milliseconds: 200);

/// Each sway's keyframes: the share of the cycle and of the leaf's full angle.
const _keyframes = [(0.0, 0.0), (.08, 1.0), (.18, -.6), (.27, .25), (.36, 0.0)];

/// The angle of each leaf, in degrees, at a position of the cycle.
({double first, double second, double third}) markPose(Duration at) => (
  first: _sway(at, -9),
  second: _sway(at, 9),
  third: _sway(at - _thirdLeafDelay, 6),
);

double _sway(Duration at, double degrees) {
  final share = at.inMicroseconds / _cycle.inMicroseconds;
  for (var i = 1; i < _keyframes.length; i++) {
    final (from, start) = _keyframes[i - 1];
    final (to, end) = _keyframes[i];
    if (share >= from && share < to) {
      final t = Curves.easeInOut.transform((share - from) / (to - from));
      return degrees * (start + (end - start) * t);
    }
  }
  return 0;
}

/// The application mark, whose leaves stir now and then.
class LivingMark extends StatelessWidget {
  const LivingMark({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IntermittentMotion(
      cycle: _cycle,
      // Two seconds before the first sway.
      startsAt: const Duration(seconds: 12),
      // 36% of the cycle, plus the third leaf's delay.
      bursts: const [(from: Duration.zero, to: Duration(milliseconds: 5240))],
      builder: (context, at) => RepaintBoundary(
        child: CustomPaint(
          size: const Size.square(24),
          painter: _MarkPainter(at, color),
        ),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.at, this.color) : super(repaint: at);

  final ValueListenable<Duration> at;
  final Color color;

  static final _first = Path()
    ..moveTo(12, 20)
    ..relativeCubicTo(-5, 0, -9, -3, -9, -8)
    ..relativeCubicTo(4, 0, 7, 2, 9, 5);
  static final _second = Path()
    ..moveTo(12, 17)
    ..relativeCubicTo(2, -3, 5, -5, 9, -5)
    ..relativeCubicTo(0, 5, -4, 8, -9, 8);
  static final _third = Path()
    ..moveTo(8, 11)
    ..relativeCubicTo(0, -3, 2, -6, 4, -8)
    ..relativeCubicTo(2, 2, 4, 5, 4, 8);

  @override
  void paint(Canvas canvas, Size size) {
    final pose = markPose(at.value);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.scale(size.shortestSide / 24);
    for (final (leaf, degrees, pivot) in [
      (_first, pose.first, const Offset(12, 19)),
      (_second, pose.second, const Offset(12, 19)),
      (_third, pose.third, const Offset(12, 17)),
    ]) {
      canvas
        ..save()
        ..translate(pivot.dx, pivot.dy)
        ..rotate(degrees * math.pi / 180)
        ..translate(-pivot.dx, -pivot.dy)
        ..drawPath(leaf, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || old.at != at;
}
