import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:app/ui/core/widgets/intermittent_motion.dart';

/// The angle of each moving part, in degrees.
typedef PlantPose = ({
  double stem,
  double low,
  double left,
  double right,
  double top,
});

/// A breeze for 4 s, rest for 3 s, a gust that bends the plant before it
/// springs back for 4 s, rest for 3 s.
PlantPose plantPose(Duration at) {
  final ms = at.inMicroseconds / 1000;
  double part(double from, double to) =>
      clampDouble((ms - from) / (to - from), 0, 1);
  double ease(double t) => t * t * (3 - 2 * t);
  double breeze(double degrees, double late) {
    final t = part(late, 3550 + late);
    return degrees * math.sin(math.pi * t) * math.sin(math.pi * 4 * t);
  }

  // Bends with the wind, holds briefly, then swings back like a spring; `late`
  // makes the leaves trail the stem.
  double gust(double degrees, double late, double flutter) {
    const k = 1.7, w = 5;
    final t = clampDouble((ms - 7000 - late) / 1000, 0, 3.65);
    final back = math.max(0.0, t - 1.6);
    final bend = t < 1.2
        ? ease(t / 1.2)
        : math.exp(-k * back) *
              (math.cos(w * back) + (k / w) * math.sin(w * back));
    final fade = 1 - ease(math.max(0.0, (t - 2.85) / 0.8));
    final shiver =
        flutter *
        math.sin(t * 15 + late) *
        math.sin(math.pi * math.min(1.0, t / 2.4));
    return (degrees * bend + shiver) * fade;
  }

  return (
    stem: breeze(3, 0) + gust(5, 0, 0),
    low: breeze(11, 100) + gust(7, 90, .8),
    left: breeze(9, 150) + gust(6, 170, 1),
    right: breeze(-9, 300) + gust(8, 230, 1.2),
    top: breeze(8, 450) + gust(9, 330, 1),
  );
}

/// The plant of the welcome panel, moved by the wind now and then.
class WelcomePlant extends StatelessWidget {
  const WelcomePlant({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 360 / 300,
      child: IntermittentMotion(
        cycle: const Duration(seconds: 14),
        // One second before the breeze.
        startsAt: const Duration(seconds: 13),
        bursts: const [
          (from: Duration.zero, to: Duration(milliseconds: 4100)),
          (from: Duration(seconds: 7), to: Duration(milliseconds: 11100)),
        ],
        builder: (context, at) => RepaintBoundary(
          child: CustomPaint(painter: _PlantPainter(at, color)),
        ),
      ),
    ),
  );
}

class _PlantPainter extends CustomPainter {
  _PlantPainter(this.at, this.color) : super(repaint: at);

  final ValueListenable<Duration> at;
  final Color color;

  static final _stem = Path()
    ..moveTo(180, 280)
    ..lineTo(180, 120);
  static final _left = Path()
    ..moveTo(180, 190)
    ..relativeCubicTo(-60, 0, -104, -32, -108, -92)
    ..relativeCubicTo(56, 0, 100, 30, 108, 92)
    ..close();
  static final _right = Path()
    ..moveTo(180, 160)
    ..relativeCubicTo(4, -62, 44, -98, 108, -104)
    ..relativeCubicTo(2, 62, -40, 104, -108, 104)
    ..close();
  static final _low = Path()
    ..moveTo(180, 240)
    ..relativeCubicTo(-34, -2, -58, -18, -66, -48)
    ..relativeCubicTo(34, -2, 60, 16, 66, 48)
    ..close();
  static final _top = Path()
    ..moveTo(180, 120)
    ..relativeCubicTo(-16, -30, -14, -62, 6, -92)
    ..relativeCubicTo(22, 28, 20, 62, -6, 92)
    ..close();
  static final _ground = Path()
    ..moveTo(110, 280)
    ..lineTo(250, 280);

  @override
  void paint(Canvas canvas, Size size) {
    final pose = plantPose(at.value);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void turned(double degrees, double x, double y, VoidCallback draw) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(degrees * math.pi / 180)
        ..translate(-x, -y);
      draw();
      canvas.restore();
    }

    canvas.scale(size.width / 360);
    // The stem carries the leaves.
    turned(pose.stem, 180, 280, () {
      canvas.drawPath(_stem, paint);
      for (final (leaf, degrees, y) in [
        (_left, pose.left, 190.0),
        (_right, pose.right, 160.0),
        (_low, pose.low, 240.0),
        (_top, pose.top, 120.0),
      ]) {
        turned(degrees, 180, y, () => canvas.drawPath(leaf, paint));
      }
    });
    canvas.drawPath(_ground, paint);
  }

  @override
  bool shouldRepaint(_PlantPainter old) => old.color != color || old.at != at;
}
